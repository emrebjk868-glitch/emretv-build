import 'tv_theme.dart';
part of 'main_tv.dart';

// "Izlemeye devam et" icin buyuk kartlar (kumanda ile odaklanir)
final Map<String, String> _tvBackdropCache = {};

/// Film/dizi icin genis arka plan gorseli (bulunamazsa bos)
Future<String> tvBackdrop(Xtream x, Item item) async {
  final c = _tvBackdropCache[item.key];
  if (c != null) return c;
  var back = '';
  var failed = false;
  final ok = item.kind == Kind.movie ||
      (item.kind == Kind.series && item.added != -1);
  if (ok) {
    try {
      final m = await x.info(item);
      back = RegExp(r'https?://[^,\]\s"]+')
              .firstMatch(m['backdrop_path'] ?? '')
              ?.group(0) ??
          '';
    } catch (_) {
      failed = true;
    }
    if (back.isEmpty && item.kind == Kind.movie) {
      try {
        final k = await Store.tmdbKey();
        if (k != null) back = await Tmdb(k).backdropByTitle(item.title);
      } catch (_) {
        failed = true;
      }
    }
  }
  back = back.isEmpty ? '' : hiRes(back, 'w780');
  if (back.isNotEmpty || !failed) _tvBackdropCache[item.key] = back;
  return back;
}

class _WideImg extends StatefulWidget {
  final Item item;
  final Xtream x;
  const _WideImg(this.item, this.x, {super.key});
  @override
  State<_WideImg> createState() => _WideImgState();
}

class _WideImgState extends State<_WideImg> {
  String? _url;

  @override
  void initState() {
    super.initState();
    final c = _tvBackdropCache[widget.item.key];
    if (c != null) {
      _url = c;
    } else {
      tvBackdrop(widget.x, widget.item).then((u) {
        if (mounted) setState(() => _url = u);
      });
    }
  }

  @override
  void didUpdateWidget(covariant _WideImg old) {
    super.didUpdateWidget(old);
    if (old.item.key != widget.item.key) {
      final k = widget.item.key;
      _url = _tvBackdropCache[k];
      if (_url == null) {
        tvBackdrop(widget.x, widget.item).then((u) {
          if (mounted && widget.item.key == k) setState(() => _url = u);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _url;
    if (u == null || u.isEmpty) return _img(context, widget.item, wide: true);
    return tvNet(u,
        fit: BoxFit.cover,
        cacheWidth: 780,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _img(context, widget.item, wide: true));
  }
}

// "Izlemeye devam et": buyuk kartlar; her kartin altinda kendi X (sil) dugmesi var
class TvWideRow extends StatefulWidget {
  final String title;
  final List<Item> items;
  final Xtream x;
  const TvWideRow(this.title, this.items, this.x, {super.key});
  @override
  State<TvWideRow> createState() => _TvWideRowState();
}

class _TvWideRowState extends State<TvWideRow> {
  final Map<String, FocusNode> _card = {}, _del = {};
  final Set<String> _hidden = {};
  bool _cleared = false;

  FocusNode _c(Item i) =>
      _card.putIfAbsent(i.key, () => FocusNode(debugLabel: 'wide-c-${i.key}'));
  FocusNode _d(Item i) =>
      _del.putIfAbsent(i.key, () => FocusNode(debugLabel: 'wide-d-${i.key}'));

  @override
  void didUpdateWidget(covariant TvWideRow old) {
    super.didUpdateWidget(old);
    final alive = widget.items.map((e) => e.key).toSet();
    final oldSig = old.items.map((e) => e.key).join('|');
    final newSig = widget.items.map((e) => e.key).join('|');
    if (oldSig != newSig) {
      _cleared = false;
      _hidden.removeWhere((k) => !alive.contains(k));
    }
    final hasStale = _card.keys.any((k) => !alive.contains(k)) ||
        _del.keys.any((k) => !alive.contains(k));
    if (!hasStale) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final now = widget.items.map((e) => e.key).toSet();
      for (final m in [_card, _del]) {
        for (final k in m.keys.where((k) => !now.contains(k)).toList()) {
          m.remove(k)?.dispose();
        }
      }
    });
  }

  @override
  void dispose() {
    for (final n in _card.values) {
      n.dispose();
    }
    for (final n in _del.values) {
      n.dispose();
    }
    super.dispose();
  }

  Future<void> _remove(Item item, List<Item> visible, int i) async {
    final nextKey = visible.length > 1
        ? visible[i + 1 < visible.length ? i + 1 : i - 1].key
        : null;
    setState(() => _hidden.add(item.key));
    await Store.removeRecent(item);
    Refresh.tick.value++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final n = nextKey == null ? null : _card[nextKey];
      if (mounted && n != null && n.parent != null) n.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cw = _s(context, 300);
    final ch = cw * 9 / 16;
    final items = _cleared
        ? const <Item>[]
        : widget.items.where((e) => !_hidden.contains(e.key)).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return TvRowNav(
        hasHead: true,
        builder: (c0, head) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                      padding: EdgeInsets.fromLTRB(
                          _s(context, 40), _s(context, 22), 0, 0),
                      child: Row(children: [
                        Container(width: 4, height: _s(context, 20), color: _mark),
                        const SizedBox(width: 10),
                        Text(widget.title,
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: _s(context, 22),
                                fontWeight: FontWeight.w700)),
                        const SizedBox(width: 18),
                        TvTile(
                            focusNode: head,
                            scale: 1.06,
                            onTap: () async {
                              setState(() => _cleared = true);
                              await Store.clearRecent();
                              Refresh.tick.value++;
                            },
                            builder: (c, f) {
                              final p = TvTheme.p;
                              return Container(
                                  padding: EdgeInsets.symmetric(horizontal: _s(c, 14), vertical: _s(c, 5)),
                                  decoration: BoxDecoration(
                                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: f ? [_red, Color.lerp(_red, Colors.black, 0.32)!] : [p.hudA.withAlpha(0xD8), Color.lerp(p.hudB, p.accentDeep, 0.25)!.withAlpha(0xD0)]),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: f ? Colors.white.withAlpha(0xD0) : p.mark.withAlpha(0x70), width: f ? 1.6 : 1.1),
                                      boxShadow: f ? [BoxShadow(color: _red.withAlpha(0x88), blurRadius: 14, offset: const Offset(0, 3))] : null),
                                  child: Text('Tümünü sil', style: TextStyle(color: Colors.white, fontSize: _s(c, 14), fontWeight: FontWeight.w700)));
                            }),
                        const SizedBox(width: 14),
                        Text('Tek tek silmek için karta basıp aşağı git: ✕',
                            style: TextStyle(
                                color: Colors.white38,
                                fontSize: _s(context, 12))),
                      ])),
                  TvRowCatcher(
                      child: SizedBox(
                          height: ch + _s(context, 72),
                          child: ListView.builder(
                              cacheExtent: _s(context, 700),
                              scrollDirection: Axis.horizontal,
                              padding: EdgeInsets.symmetric(
                                  horizontal: _s(context, 40),
                                  vertical: _s(context, 14)),
                              itemCount: items.length,
                              itemBuilder: (c, i) {
                                final it = items[i];
                                final pr = Extras.progress(it);
                                final cardNode = _c(it);
                                final delNode = _d(it);
                                return Padding(
                                    padding: const EdgeInsets.only(right: 18),
                                    child: SizedBox(
                                        width: cw,
                                        child: Focus(
                                            canRequestFocus: false,
                                            skipTraversal: true,
                                            onKeyEvent: (n, e) {
                                              if (e is! KeyDownEvent) {
                                                return KeyEventResult.ignored;
                                              }
                                              if (e.logicalKey ==
                                                      LogicalKeyboardKey
                                                          .arrowDown &&
                                                  cardNode.hasPrimaryFocus &&
                                                  delNode.parent != null) {
                                                delNode.requestFocus();
                                                return KeyEventResult.handled;
                                              }
                                              if (e.logicalKey ==
                                                      LogicalKeyboardKey
                                                          .arrowUp &&
                                                  delNode.hasPrimaryFocus) {
                                                cardNode.requestFocus();
                                                return KeyEventResult.handled;
                                              }
                                              return KeyEventResult.ignored;
                                            },
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  TvTile(
                                                      focusNode: cardNode,
                                                      scale: 1.06,
                                                      onLong: () => _remove(it, items, i),
                                                      onTap: () async {
                                                        await openItem(
                                                            context, widget.x, it);
                                                        Refresh.tick.value++;
                                                      },
                                                      builder: (c2, f) =>
                                                          SizedBox(
                                                              height: ch,
                                                              child: ClipRRect(
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              12),
                                                                  child: Stack(
                                                                      fit: StackFit
                                                                          .expand,
                                                                      children: [
                                                                        _WideImg(it, widget.x, key: ValueKey(it.key)),
                                                                        const DecoratedBox(
                                                                            decoration: BoxDecoration(
                                                                                gradient: LinearGradient(
                                                                                    begin: Alignment.topCenter,
                                                                                    end: Alignment.bottomCenter,
                                                                                    colors: [
                                                                              Color(0x00000000),
                                                                              Color(0xCC000000)
                                                                            ]))),
                                                                        Center(
                                                                            child: Icon(
                                                                                Icons.play_circle_fill_rounded,
                                                                                size: _s(c2, 46),
                                                                                color: f ? _red : Colors.white54)),
                                                                        if (pr > 0)
                                                                          Positioned(
                                                                              left: 0,
                                                                              right: 0,
                                                                              bottom: 0,
                                                                              child: LinearProgressIndicator(
                                                                                  value: pr,
                                                                                  minHeight: 5,
                                                                                  color: _red,
                                                                                  backgroundColor: Colors.white24)),
                                                                      ])))),
                                                  const SizedBox(height: 6),
                                                  Row(children: [
                                                    Expanded(
                                                        child: Text(it.title,
                                                            maxLines: 1,
                                                            overflow: TextOverflow
                                                                .ellipsis,
                                                            style: TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                fontSize: _s(
                                                                    context,
                                                                    14)))),
                                                    const SizedBox(width: 8),
                                                    TvTile(
                                                        focusNode: delNode,
                                                        scale: 1.15,
                                                        onTap: () => _remove(it, items, i),
                                                        builder: (c3, f) =>
                                                            Container(
                                                                width: _s(c3, 28),
                                                                height:
                                                                    _s(c3, 28),
                                                                decoration: BoxDecoration(
                                                                    shape: BoxShape
                                                                        .circle,
                                                                    color: f
                                                                        ? _red
                                                                        : const Color(
                                                                            0x33FFFFFF)),
                                                                child: Icon(
                                                                    Icons
                                                                        .close_rounded,
                                                                    size: _s(
                                                                        c3, 18),
                                                                    color: Colors
                                                                        .white))),
                                                  ]),
                                                ]))));
                              }))),
                ]));
  }
}


// Satir yakalayici: asagi/yukari basinca satirin ilk kartina iner (satir atlamaz)
class TvRowCatcher extends StatelessWidget {
  final Widget child;
  const TvRowCatcher({required this.child, super.key});
  @override
  Widget build(BuildContext context) => child;
}


// Satir gezinme: yukari/asagi her zaman komsu satira iner, satir atlamaz
class TvRowNav extends StatefulWidget {
  final bool hasHead;
  final Widget Function(BuildContext, FocusNode?) builder;
  const TvRowNav({this.hasHead = false, required this.builder, super.key});
  @override
  State<TvRowNav> createState() => _TvRowNavState();
}

class _TvRowNavState extends State<TvRowNav> {
  static final List<_TvRowNavState> _all = [];
  final FocusNode node = FocusNode(
      canRequestFocus: false, skipTraversal: true, debugLabel: 'tvrownav');
  final FocusNode head = FocusNode(debugLabel: 'tvrowhead');
  FocusNode? last;

  @override
  void initState() {
    super.initState();
    _all.add(this);
  }

  @override
  void dispose() {
    _all.remove(this);
    node.dispose();
    head.dispose();
    super.dispose();
  }

  bool _ok(FocusNode? n) =>
      n != null && n.parent != null && (n.context?.mounted ?? false);

  FocusNode? _enter() {
    if (_ok(last) && last!.canRequestFocus) return last;
    final c = node.traversalDescendants
        .where((d) => d != head && d.canRequestFocus && !d.skipTraversal && _ok(d))
        .toList();
    if (c.isEmpty) return widget.hasHead && _ok(head) ? head : null;
    c.sort((a, b) => a.rect.left.compareTo(b.rect.left));
    return c.first;
  }

  FocusNode? _neighbor(int dir) {
    final l = _all
        .where((s) =>
            s.mounted &&
            s.node.context != null &&
            TickerMode.of(s.node.context!) &&
            s.node.traversalDescendants.isNotEmpty)
        .toList()
      ..sort((a, b) => a.node.rect.top.compareTo(b.node.rect.top));
    final i = l.indexOf(this);
    final j = i + dir;
    if (i < 0 || j < 0 || j >= l.length) return null;
    return l[j]._enter();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final k = e.logicalKey;
    final up = k == LogicalKeyboardKey.arrowUp;
    if (!up && k != LogicalKeyboardKey.arrowDown) return KeyEventResult.ignored;
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e is KeyRepeatEvent) return KeyEventResult.handled;
    final cur = FocusManager.instance.primaryFocus;
    final onHead = widget.hasHead && cur == head;
    if (!onHead && cur != null && cur.debugLabel != 'tvx') last = cur;
    FocusNode? t;
    if (up) {
      t = (!onHead && widget.hasHead) ? head : _neighbor(-1);
    } else {
      t = onHead ? _enter() : _neighbor(1);
    }
    if (t == null) return KeyEventResult.ignored;
    t.requestFocus();
    final c = t.context;
    if (c != null) {
      Scrollable.ensureVisible(c,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignmentPolicy: up
              ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
              : ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
      focusNode: node,
      onKeyEvent: _key,
      child: widget.builder(context, widget.hasHead ? head : null));
}
