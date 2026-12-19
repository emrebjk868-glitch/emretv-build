import 'tv_theme.dart';
part of 'main_tv.dart';

// "Izlemeye devam et" icin Netflix tarzi odaklaninca genisleyen kartlar
final Map<String, String> _tvBackdropCache = {};
final Map<String, String> _tvWideLogoCache = {};

void _tvCapMap(Map<String, String> m, int max) {
  while (m.length > max) {
    m.remove(m.keys.first);
  }
}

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
        var k = await Store.tmdbKey();
        if (k == null || k.trim().isEmpty) {
          const e = String.fromEnvironment('TMDB_KEY');
          k = e.isEmpty ? null : e;
        }
        if (k != null && k.trim().isNotEmpty) {
          back = await Tmdb(k.trim()).backdropByTitle(item.title);
        }
      } catch (_) {
        failed = true;
      }
    }
  }
  back = back.isEmpty ? '' : hiRes(back, 'w780');
  if (back.isNotEmpty || !failed) {
    _tvBackdropCache[item.key] = back;
    _tvCapMap(_tvBackdropCache, 120);
  }
  return back;
}

Future<String> _tvWideLogo(Item item) async {
  final c = _tvWideLogoCache[item.key];
  if (c != null) return c;
  var logo = '';
  try {
    var k = await Store.tmdbKey();
    if (k == null || k.trim().isEmpty) {
      const e = String.fromEnvironment('TMDB_KEY');
      k = e.isEmpty ? null : e;
    }
    if (k != null && k.trim().isNotEmpty) {
      final q = item.title
          .split(RegExp(r'\s*[-–]\s*S\d{1,2}\s*E\d{1,3}', caseSensitive: false))
          .first
          .replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (q.length > 1) {
        final u = await Tmdb(k.trim())
            .logoByTitle(q, item.kind == Kind.series)
            .timeout(const Duration(seconds: 5));
        logo = (u ?? '').trim();
      }
    }
  } catch (_) {}
  _tvWideLogoCache[item.key] = logo;
  _tvCapMap(_tvWideLogoCache, 120);
  return logo;
}

String _tvWideLeftText(Item it) {
  final pos = Store.position(it);
  final dur = Store.duration(it);
  if (dur > pos && pos > 0) {
    final leftMin = ((dur - pos) / 60).ceil();
    if (leftMin >= 60) {
      final h = leftMin ~/ 60;
      final m = leftMin % 60;
      return m > 0 ? '$h sa. $m dk. kaldı' : '$h sa. kaldı';
    }
    return '$leftMin dk. kaldı';
  }
  if (pos > 10) {
    final h = pos ~/ 3600;
    final m = (pos % 3600) ~/ 60;
    final sec = pos % 60;
    final mm = '$m'.padLeft(2, '0');
    final ss = '$sec'.padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }
  return '';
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

// "Izlemeye devam et": odaklaninca yatay genisleyen Netflix tarzi kartlar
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
  final ScrollController _listCtrl = ScrollController();
  bool _cleared = false;
  String? _focusedKey;
  bool _focusQueued = false;
  Timer? _logoTimer;

  FocusNode _c(Item i) => _card.putIfAbsent(i.key, () {
        final n = FocusNode(debugLabel: 'wide-c-${i.key}');
        n.addListener(_onAnyFocus);
        return n;
      });

  FocusNode _d(Item i) => _del.putIfAbsent(i.key, () {
        final n = FocusNode(debugLabel: 'wide-d-${i.key}');
        n.addListener(_onAnyFocus);
        return n;
      });

  void _onAnyFocus() {
    if (_focusQueued || !mounted) return;
    _focusQueued = true;
    Future.microtask(() {
      _focusQueued = false;
      if (!mounted) return;
      String? next;
      for (final e in _card.entries) {
        if (e.value.hasPrimaryFocus) {
          next = e.key;
          break;
        }
      }
      if (next == null) {
        for (final e in _del.entries) {
          if (e.value.hasPrimaryFocus) {
            next = e.key;
            break;
          }
        }
      }
      if (next != _focusedKey) {
        setState(() => _focusedKey = next);
        _logoTimer?.cancel();
        if (next != null) {
          final visible = _visibleItems();
          final idx = visible.indexWhere((it) => it.key == next);
          if (idx >= 0) {
            _ensureWideVisible(idx);
            final it = visible[idx];
            if (!_tvWideLogoCache.containsKey(it.key)) {
              _logoTimer = Timer(const Duration(milliseconds: 180), () {
                _tvWideLogo(it).then((_) {
                  if (mounted && _focusedKey == it.key) setState(() {});
                });
              });
            }
          }
        }
      }
    });
  }

  List<Item> _visibleItems() => _cleared
      ? const <Item>[]
      : widget.items.where((e) => !_hidden.contains(e.key)).toList();

  void _ensureWideVisible(int idx) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_listCtrl.hasClients) return;
      final vw = MediaQuery.of(context).size.width;
      final wSmall = _s(context, 152);
      final wBig = _s(context, 356);
      final gap = _s(context, 14);
      final pad = _s(context, 40);
      final left = idx * (wSmall + gap);
      final right = left + wBig + pad * 2;
      final cur = _listCtrl.offset;
      final maxOff = _listCtrl.position.maxScrollExtent;
      double? target;
      if (left < cur) {
        target = left;
      } else if (right > cur + vw) {
        target = right - vw;
      }
      if (target != null) {
        final clamped = target.clamp(0.0, maxOff);
        if ((clamped - cur).abs() > 2) {
          _listCtrl.animateTo(
            clamped,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        }
      }
    });
  }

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
      if (_focusedKey != null && !now.contains(_focusedKey)) {
        _focusedKey = null;
      }
      for (final m in [_card, _del]) {
        for (final k in m.keys.where((k) => !now.contains(k)).toList()) {
          final fn = m.remove(k);
          fn?.removeListener(_onAnyFocus);
          fn?.dispose();
        }
      }
    });
  }

  @override
  void dispose() {
    _logoTimer?.cancel();
    _listCtrl.dispose();
    for (final n in _card.values) {
      n.removeListener(_onAnyFocus);
      n.dispose();
    }
    for (final n in _del.values) {
      n.removeListener(_onAnyFocus);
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
    final p = TvTheme.p;
    final wSmall = _s(context, 152);
    final wBig = _s(context, 356);
    final ch = _s(context, 200);
    final gap = _s(context, 14);
    final pad = _s(context, 40);
    final items = _visibleItems();
    if (items.isEmpty) return const SizedBox.shrink();

    return TvRowNav(
      hasHead: true,
      builder: (c0, head) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(pad, _s(context, 22), pad, 0),
            child: Row(
              children: [
                Container(width: 4, height: _s(context, 20), color: _mark),
                const SizedBox(width: 10),
                Text(
                  widget.title,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: _s(context, 22),
                    fontWeight: FontWeight.w700,
                  ),
                ),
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
                    final th = TvTheme.p;
                    return Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: _s(c, 14),
                        vertical: _s(c, 5),
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: f
                              ? [th.btn, Color.lerp(th.btn, Colors.black, 0.14)!]
                              : [
                                  th.hudA.withAlpha(0xD8),
                                  Color.lerp(th.hudB, th.accentDeep, 0.25)!
                                      .withAlpha(0xD0),
                                ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: f ? th.btnRing : th.mark.withAlpha(0x70),
                          width: f ? 1.7 : 1.1,
                        ),
                        boxShadow: f
                            ? [
                                BoxShadow(
                                  color: th.accent.withAlpha(0x88),
                                  blurRadius: 14,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        'Tümünü sil',
                        style: TextStyle(
                          color: f ? th.onBtn : Colors.white,
                          fontSize: _s(c, 14),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 14),
                Text(
                  'Tek tek silmek için ↓ ve OK: ✕',
                  style: TextStyle(
                    color: Colors.white38,
                    fontSize: _s(context, 12),
                  ),
                ),
              ],
            ),
          ),
          TvRowCatcher(
            child: SizedBox(
              height: ch + _s(context, 78),
              child: ListView.builder(
                controller: _listCtrl,
                cacheExtent: _s(context, 800),
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(
                  horizontal: pad,
                  vertical: _s(context, 14),
                ),
                itemCount: items.length,
                itemBuilder: (c, i) {
                  final it = items[i];
                  final pos = Store.position(it);
                  final dur = Store.duration(it);
                  var pr = Extras.progress(it);
                  if (pr <= 0 && dur > 0 && pos > 0) {
                    pr = (pos / dur).clamp(0.0, 1.0);
                  }
                  final leftTxt = _tvWideLeftText(it);
                  final cardNode = _c(it);
                  final delNode = _d(it);
                  final isWide = _focusedKey == it.key;
                  final cw = isWide ? wBig : wSmall;
                  final logo = _tvWideLogoCache[it.key] ?? '';

                  return Padding(
                    padding: EdgeInsets.only(right: gap),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 210),
                      curve: Curves.easeOutCubic,
                      width: cw,
                      child: Focus(
                        canRequestFocus: false,
                        skipTraversal: true,
                        onKeyEvent: (n, e) {
                          if (e is! KeyDownEvent) {
                            return KeyEventResult.ignored;
                          }
                          if (e.logicalKey == LogicalKeyboardKey.arrowDown &&
                              cardNode.hasPrimaryFocus &&
                              delNode.parent != null) {
                            delNode.requestFocus();
                            return KeyEventResult.handled;
                          }
                          if (e.logicalKey == LogicalKeyboardKey.arrowUp &&
                              delNode.hasPrimaryFocus) {
                            cardNode.requestFocus();
                            return KeyEventResult.handled;
                          }
                          return KeyEventResult.ignored;
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TvTile(
                              bare: true,
                              focusNode: cardNode,
                              scale: 1.0,
                              onLong: () => _remove(it, items, i),
                              onTap: () async {
                                await openItem(context, widget.x, it);
                                Refresh.tick.value++;
                              },
                              builder: (c2, f) {
                                final active = isWide || f;
                                return RepaintBoundary(
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 190),
                                    curve: Curves.easeOutCubic,
                                    height: ch,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(13),
                                      border: Border.all(
                                        color: f
                                            ? p.ring
                                            : (active
                                                ? p.mark.withAlpha(0x99)
                                                : Colors.white.withAlpha(0x1E)),
                                        width: f ? 2.2 : 1.0,
                                      ),
                                      boxShadow: f
                                          ? [
                                              BoxShadow(
                                                color: p.accent.withAlpha(0x80),
                                                blurRadius: 18,
                                                offset: const Offset(0, 4),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(11),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          // Dar kartta dikey poster, geniş kartta keskin 16:9 backdrop
                                          if (it.icon.isNotEmpty)
                                            tvNet(
                                              it.icon,
                                              fit: BoxFit.cover,
                                              cacheWidth: 320,
                                              gaplessPlayback: true,
                                              errorBuilder: (_, __, ___) =>
                                                  _img(c2, it, wide: false),
                                            )
                                          else
                                            _img(c2, it, wide: false),
                                          if (active)
                                            TweenAnimationBuilder<double>(
                                              key: ValueKey('waf-${it.key}'),
                                              tween: Tween(begin: 0.0, end: 1.0),
                                              duration: const Duration(
                                                  milliseconds: 220),
                                              curve: Curves.easeOut,
                                              builder: (_, op, child) =>
                                                  Opacity(
                                                opacity: op,
                                                child: child,
                                              ),
                                              child: _WideImg(
                                                it,
                                                widget.x,
                                                key: ValueKey('wi-${it.key}'),
                                              ),
                                            ),
                                          // Odaklanmamış kartlarda hafif karartma (geniş kart öne çıksın)
                                          if (!active)
                                            const ColoredBox(
                                              color: Color(0x38000000),
                                            ),
                                          // Alt karartma gradyanı (logo & çubuk okunurluğu)
                                          DecoratedBox(
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                begin: Alignment.topCenter,
                                                end: Alignment.bottomCenter,
                                                stops: const [0.0, 0.45, 1.0],
                                                colors: [
                                                  const Color(0x00000000),
                                                  const Color(0x00000000),
                                                  active
                                                      ? const Color(0xD8000000)
                                                      : const Color(0xB8000000),
                                                ],
                                              ),
                                            ),
                                          ),
                                          // Genişleyen kartta sol-alt TMDB logo (veya şık başlık)
                                          if (active)
                                            Positioned(
                                              left: _s(c2, 14),
                                              bottom: _s(c2, 14),
                                              right: _s(c2, 58),
                                              child: logo.isNotEmpty
                                                  ? Align(
                                                      alignment:
                                                          Alignment.bottomLeft,
                                                      child: ConstrainedBox(
                                                        constraints:
                                                            BoxConstraints(
                                                          maxHeight:
                                                              _s(c2, 52),
                                                          maxWidth: wBig * 0.56,
                                                        ),
                                                        child: tvNet(
                                                          logo,
                                                          fit: BoxFit.contain,
                                                          cacheWidth: 360,
                                                          gaplessPlayback: true,
                                                          errorBuilder: (_, __,
                                                                  ___) =>
                                                              Text(
                                                            it.title,
                                                            maxLines: 2,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                              color:
                                                                  Colors.white,
                                                              fontSize:
                                                                  _s(c2, 16),
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              height: 1.15,
                                                              shadows: const [
                                                                Shadow(
                                                                  color: Color(
                                                                      0xDD000000),
                                                                  blurRadius: 8,
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    )
                                                  : Text(
                                                      it.title,
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: Colors.white,
                                                        fontSize: _s(c2, 16),
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        height: 1.15,
                                                        shadows: const [
                                                          Shadow(
                                                            color: Color(
                                                                0xDD000000),
                                                            blurRadius: 8,
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                            ),
                                          // Geniş kartta sağ-alt tema uyumlu oynat simgesi
                                          if (active)
                                            Positioned(
                                              right: _s(c2, 12),
                                              bottom: _s(c2, 14),
                                              child: Container(
                                                width: _s(c2, 34),
                                                height: _s(c2, 34),
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: f
                                                      ? p.btn
                                                      : Colors.black
                                                          .withAlpha(0x99),
                                                  border: Border.all(
                                                    color: f
                                                        ? p.btnRing
                                                        : Colors.white54,
                                                    width: 1.2,
                                                  ),
                                                ),
                                                child: Icon(
                                                  Icons.play_arrow_rounded,
                                                  size: _s(c2, 22),
                                                  color: f
                                                      ? p.onBtn
                                                      : Colors.white,
                                                ),
                                              ),
                                            ),
                                          // İlerleme çubuğu (tema rengi)
                                          if (pr > 0)
                                            Positioned(
                                              left: 0,
                                              right: 0,
                                              bottom: 0,
                                              child: LinearProgressIndicator(
                                                value: pr,
                                                minHeight: active ? 4.5 : 3.0,
                                                color: p.mark,
                                                backgroundColor: Colors.white24,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            SizedBox(height: _s(context, 7)),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    it.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: isWide
                                          ? Colors.white
                                          : Colors.white.withAlpha(0xA6),
                                      fontWeight: isWide
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      fontSize: _s(context, isWide ? 14 : 12.5),
                                    ),
                                  ),
                                ),
                                if (isWide && leftTxt.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    leftTxt,
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: p.soft,
                                      fontWeight: FontWeight.w600,
                                      fontSize: _s(context, 12),
                                    ),
                                  ),
                                ],
                                SizedBox(width: isWide ? 8 : 0),
                                AnimatedOpacity(
                                  opacity: isWide ? 1.0 : 0.0,
                                  duration: const Duration(milliseconds: 140),
                                  child: SizedBox(
                                    width: isWide ? _s(context, 26) : 1,
                                    height: _s(context, 26),
                                    child: ClipRect(
                                      child: TvTile(
                                        bare: true,
                                        focusNode: delNode,
                                        scale: 1.12,
                                        onTap: () => _remove(it, items, i),
                                        builder: (c3, f) => Container(
                                          width: _s(c3, 26),
                                          height: _s(c3, 26),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: f
                                                ? p.btn
                                                : const Color(0x33FFFFFF),
                                            border: f
                                                ? Border.all(
                                                    color: p.btnRing,
                                                    width: 1.4,
                                                  )
                                                : null,
                                          ),
                                          child: isWide
                                              ? Icon(
                                                  Icons.close_rounded,
                                                  size: _s(c3, 16),
                                                  color: f
                                                      ? p.onBtn
                                                      : Colors.white,
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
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
