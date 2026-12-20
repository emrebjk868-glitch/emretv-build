import 'extras.dart';
part of 'main_tv.dart';

// Canli TV: kanal listesi + kucuk canli onizleme + tam ekran (kanal degistirmeli)

class TvLive extends StatefulWidget {
  // Canli sekme disinda onizleme arkada calmasin
  static final ValueNotifier<bool> active = ValueNotifier<bool>(true);
  static bool Function()? focusCat;
  final TvData d;
  const TvLive(this.d, {super.key});
  @override
  State<TvLive> createState() => _TvLiveState();
}

class _TvLiveState extends State<TvLive> {
  List<Category> cats = [
    Category('__fav', 'Favori kanallar'),
    Category('__rec', 'Son izlenenler')
  ];
  Category? cat;
  List<Category> allReal = [];
  bool edit = false;
  Future<List<Item>>? chans;
  List<Item> list = [];
  Item? sel, playing;
  Timer? t, pt;
  dynamic _pl;
  VideoController? _vc;
  bool _tuned = false;
  String? _focusCat;
  int _chanIdx = 0;
  bool _onStar = false;

  final ScrollController _catCtrl = ScrollController();
  final ScrollController _chanCtrl = ScrollController();
  final FocusNode _catBox = FocusNode(
      canRequestFocus: false, skipTraversal: true, debugLabel: 'live-cats');
  final FocusNode _chanBox = FocusNode(
      canRequestFocus: false, skipTraversal: true, debugLabel: 'live-chans');
  final FocusNode _editBox = FocusNode(
      canRequestFocus: false, skipTraversal: true, debugLabel: 'live-edit');
  final FocusNode _editNode = FocusNode(debugLabel: 'live-cat-edit');
  final FocusNode _previewNode = FocusNode(debugLabel: 'live-preview');
  final Map<int, FocusNode> _catNodes = {};
  final Map<int, FocusNode> _chanNodes = {};
  final Map<int, FocusNode> _starNodes = {};

  FocusNode _catNode(int idx) =>
      _catNodes.putIfAbsent(idx, () => FocusNode(debugLabel: 'lc-$idx'));
  FocusNode _chanNode(int idx) =>
      _chanNodes.putIfAbsent(idx, () => FocusNode(debugLabel: 'ch-$idx'));
  FocusNode _starNode(int idx) =>
      _starNodes.putIfAbsent(idx, () => FocusNode(debugLabel: 'st-$idx'));

  double _catRowH(BuildContext c) => _s(c, 46) + 12;
  double _chanRowH(BuildContext c) => _s(c, 64) + 12;

  void _scrollToIndex(ScrollController sc, int idx, double rowH,
      {bool jump = false}) {
    if (!sc.hasClients) return;
    final vh = sc.position.viewportDimension;
    final maxOff = sc.position.maxScrollExtent;
    final top = idx * rowH;
    final bot = top + rowH;
    final cur = sc.offset;
    double? target;
    if (top < cur) {
      target = top;
    } else if (bot > cur + vh) {
      target = bot - vh;
    }
    if (target != null) {
      final c = target.clamp(0.0, maxOff);
      if (jump || (c - cur).abs() > rowH * 4) {
        sc.jumpTo(c);
      } else {
        sc.animateTo(
          c,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
        );
      }
    }
  }

  void _focusCatAt(int idx, {int tries = 0}) {
    if (!mounted) return;
    final total = shownCats.length + 1;
    if (total <= 0) return;
    final i = idx.clamp(0, total - 1);
    final rowH = _catRowH(context);
    _scrollToIndex(_catCtrl, i, rowH, jump: tries > 0);
    final node = i == shownCats.length ? _editNode : _catNode(i);
    if (node.parent != null && node.context != null) {
      node.requestFocus();
      return;
    }
    if (tries < 6) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusCatAt(i, tries: tries + 1);
      });
    }
  }

  void _focusChanAt(int idx, {bool star = false, int tries = 0}) {
    if (!mounted || list.isEmpty) return;
    final i = idx.clamp(0, list.length - 1);
    _chanIdx = i;
    _onStar = star;
    final rowH = _chanRowH(context);
    _scrollToIndex(_chanCtrl, i, rowH, jump: tries > 0);
    final node = star ? _starNode(i) : _chanNode(i);
    if (node.parent != null && node.context != null) {
      node.requestFocus();
      return;
    }
    if (tries < 6) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusChanAt(i, star: star, tries: tries + 1);
      });
    }
  }

  void _enterLoadedCat(String targetCatId) {
    final f = chans;
    if (f == null) return;
    f.then((items) {
      if (!mounted ||
          !TvLive.active.value ||
          cat?.id != targetCatId ||
          _focusCat != targetCatId) {
        return;
      }
      if (items.isEmpty) return;
      list = items;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            cat?.id == targetCatId &&
            _focusCat == targetCatId &&
            list.isNotEmpty) {
          final pIdx = playing == null
              ? -1
              : list.indexWhere((e) => e.key == playing!.key);
          _focusChanAt(pIdx >= 0 ? pIdx : 0);
        }
      });
    }).catchError((_) {});
  }

  bool _focusCatImpl() {
    if (!mounted || !TvLive.active.value) return false;
    final activeId = _focusCat ?? cat?.id;
    final idx = activeId == null
        ? 0
        : shownCats.indexWhere((c) => c.id == activeId);
    _focusCatAt(idx < 0 ? 0 : idx);
    return true;
  }

  KeyEventResult _onCatKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final isRepeat = e is KeyRepeatEvent;
    final total = shownCats.length + 1;
    final cur = FocusManager.instance.primaryFocus;
    int idx = -1;
    if (cur == _editNode) {
      idx = shownCats.length;
    } else {
      for (final en in _catNodes.entries) {
        if (en.value == cur) {
          idx = en.key;
          break;
        }
      }
    }
    if (idx < 0) {
      idx = shownCats.indexWhere((c) => c.id == (_focusCat ?? cat?.id));
      if (idx < 0) idx = 0;
    }

    if (k == LogicalKeyboardKey.arrowDown) {
      if (idx < total - 1) _focusCatAt(idx + 1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      if (idx > 0) {
        _focusCatAt(idx - 1);
        return KeyEventResult.handled;
      }
      // En ust kategoride basili tutma (repeat) sekmeye tasmaz; tek basista ust bara cikar
      return isRepeat ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      if (isRepeat || edit) return KeyEventResult.handled;
      if (idx >= 0 && idx < shownCats.length) {
        final target = shownCats[idx];
        t?.cancel();
        _focusCat = target.id;
        if (cat?.id != target.id) {
          _pick(target, now: true);
          _enterLoadedCat(target.id);
        } else if (list.isNotEmpty) {
          final pIdx = playing == null
              ? -1
              : list.indexWhere((item) => item.key == playing!.key);
          _focusChanAt(pIdx >= 0 ? pIdx : _chanIdx);
        } else {
          _enterLoadedCat(target.id);
        }
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _onChanKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final isRepeat = e is KeyRepeatEvent;

    if (k != LogicalKeyboardKey.arrowUp &&
        k != LogicalKeyboardKey.arrowDown &&
        k != LogicalKeyboardKey.arrowLeft &&
        k != LogicalKeyboardKey.arrowRight &&
        k != LogicalKeyboardKey.pageUp &&
        k != LogicalKeyboardKey.pageDown &&
        k != LogicalKeyboardKey.channelUp &&
        k != LogicalKeyboardKey.channelDown) {
      return KeyEventResult.ignored;
    }

    if (list.isEmpty) return KeyEventResult.handled;

    final cur = FocusManager.instance.primaryFocus;
    int idx = -1;
    bool onStar = _onStar;
    for (final en in _chanNodes.entries) {
      if (en.value == cur) {
        idx = en.key;
        onStar = false;
        break;
      }
    }
    if (idx < 0) {
      for (final en in _starNodes.entries) {
        if (en.value == cur) {
          idx = en.key;
          onStar = true;
          break;
        }
      }
    }
    if (idx < 0 || idx >= list.length) {
      idx = _chanIdx.clamp(0, list.length - 1);
    }

    if (k == LogicalKeyboardKey.arrowDown) {
      if (idx < list.length - 1) _focusChanAt(idx + 1, star: onStar);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      if (idx > 0) _focusChanAt(idx - 1, star: onStar);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.pageDown ||
        k == LogicalKeyboardKey.channelUp) {
      _focusChanAt(idx + 7, star: onStar);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.pageUp ||
        k == LogicalKeyboardKey.channelDown) {
      _focusChanAt(idx - 7, star: onStar);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      if (isRepeat) return KeyEventResult.handled;
      if (!onStar) {
        _focusChanAt(idx, star: true);
      } else if (sel != null &&
          _previewNode.parent != null &&
          _previewNode.context != null) {
        _previewNode.requestFocus();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      if (isRepeat) return KeyEventResult.handled;
      if (onStar) {
        _focusChanAt(idx, star: false);
      } else {
        t?.cancel();
        final ci = shownCats.indexWhere((c) => c.id == cat?.id);
        _focusCat = cat?.id;
        _focusCatAt(ci < 0 ? 0 : ci);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _onPreviewKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowLeft) {
      if (list.isNotEmpty) _focusChanAt(_chanIdx, star: true);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp ||
        k == LogicalKeyboardKey.arrowDown ||
        k == LogicalKeyboardKey.arrowRight) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  dynamic get player {
    if (_pl == null) {
      _pl = exoOn()
          ? ExoPlayer(live: true)
          : Player(
              configuration: PlayerConfiguration(bufferSize: 64 * 1024 * 1024));
      tvReg(_pl);
    }
    return _pl;
  }
  bool get _embLive => Store.prefs.getBool('tv_embed_live') ?? true;
  VideoController get controller => _vc ??= VideoController(player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: true,
        vo: _embLive ? 'mediacodec_embed' : null,
        hwdec: _embLive ? 'mediacodec' : null,
      ));

  @override
  void initState() {
    super.initState();
    TvLive.active.addListener(_act);
    TvLive.focusCat = _focusCatImpl;
    cat = cats.first;
    _focusCat = cat?.id;
    _load();
    widget.d.cats(Kind.live).then((l) {
      if (!mounted) return;
      allReal = l;
      final hid = Store.hidden(Kind.live);
      final real = l.where((c) => !hid.contains(c.id)).toList();
      setState(() {
        cats = [...cats, ...real];
        final noFav = Store.favorites().every((i) => i.kind != Kind.live);
        if (noFav && real.isNotEmpty) {
          cat = real.first;
          _focusCat = cat?.id;
          _load();
        }
      });
    }).catchError((_) {});
  }

  @override
  void dispose() {
    t?.cancel();
    pt?.cancel();
    TvLive.active.removeListener(_act);
    if (TvLive.focusCat == _focusCatImpl) TvLive.focusCat = null;
    _catCtrl.dispose();
    _chanCtrl.dispose();
    _catBox.dispose();
    _chanBox.dispose();
    _editBox.dispose();
    _editNode.dispose();
    _previewNode.dispose();
    for (final n in _catNodes.values) {
      n.dispose();
    }
    for (final n in _chanNodes.values) {
      n.dispose();
    }
    for (final n in _starNodes.values) {
      n.dispose();
    }
    if (_pl != null) tvUnreg(_pl!);
    _pl?.dispose();
    super.dispose();
  }

  List<Category> get shownCats => edit
      ? [...cats.where((c) => c.id.startsWith('__')), ...allReal]
      : cats;

  Future<void> _toggleEdit() async {
    if (!edit && !await askPin(context)) return;
    if (!mounted) return;
    setState(() {
      edit = !edit;
      if (!edit) {
        final hid = Store.hidden(Kind.live);
        cats = [
          ...cats.where((c) => c.id.startsWith('__')),
          ...allReal.where((c) => !hid.contains(c.id))
        ];
        if (cat != null && !cats.any((c) => c.id == cat!.id)) {
          cat = cats.first;
          _focusCat = cat?.id;
          _load();
        }
      }
    });
  }

  Future<void> _hideToggle(Category k) async {
    if (k.id.startsWith('__')) return;
    final h = Store.hidden(Kind.live).contains(k.id);
    await Store.setHidden(Kind.live, k.id, !h);
    if (mounted) setState(() {});
  }

  Widget _editTile(BuildContext c) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Focus(
          focusNode: _editBox,
          canRequestFocus: false,
          skipTraversal: true,
          child: Center(
              child: TvTile(
                  focusNode: _editNode,
                  scale: 1.03,
                  onTap: _toggleEdit,
                  builder: (c, f) => Container(
                      height: _s(c, 46),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                          color: f ? _glass : const Color(0x14FFFFFF),
                          borderRadius: BorderRadius.circular(10)),
                      child: Row(children: [
                        Icon(edit ? Icons.check_rounded : Icons.tune_rounded,
                            size: _s(c, 18),
                            color: f ? Colors.white : Colors.white70),
                        const SizedBox(width: 8),
                        Text(edit ? 'Bitti' : 'Düzenle',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: _s(c, 15))),
                      ]))))));

  void _load() {
    final c = cat!;
    if (c.id == '__fav') {
      chans = Future.value(
          Store.favorites().where((i) => i.kind == Kind.live).toList());
    } else if (c.id == '__rec') {
      chans = Future.value(
          Store.recent().where((i) => i.kind == Kind.live).toList());
    } else {
      chans = widget.d.cat(Kind.live, c.id);
    }
  }

  void _pick(Category c, {bool now = false}) {
    if (cat?.id == c.id) return;
    t?.cancel();
    void go() {
      if (!mounted) return;
      list = [];
      _chanIdx = 0;
      _onStar = false;
      if (_chanCtrl.hasClients) _chanCtrl.jumpTo(0);
      setState(() {
        cat = c;
        _load();
      });
    }

    if (now) {
      go();
    } else {
      t = Timer(const Duration(milliseconds: 350), go);
    }
  }

  // Baska sekmeye gecilince kanal durur, donunce devam eder
  void _act() {
    if (TvLive.active.value) {
      final p = _pl;
      if (p is ExoPlayer) {
        p.play();
      } else if (p != null && playing != null) {
        p.open(Media(widget.d.x.url(playing!)));
      }
    } else {
      pt?.cancel();
      final p = _pl;
      if (p != null) p.stop();
    }
  }

  // Secili kanali kucuk ekranda oynat
  Future<void> _play(Item it) async {
    playing = it;
    final p = player;
    if (!_tuned) {
      _tuned = true;
      if (_embLive) {
        final dynamic pp = p.platform;
        for (final kv in const [
          ['cache', 'yes'],
          ['demuxer-max-bytes', '48MiB'],
          ['demuxer-readahead-secs', '10'],
          ['network-timeout', '20'],
        ]) {
          try {
            await pp.setProperty(kv[0], kv[1]);
          } catch (_) {}
        }
      } else {
        await tvTuneLive(p);
      }
    }
    if (!mounted || !TvLive.active.value) return;
    p.open(Media(widget.d.x.url(it)));
  }

  void _ok(Item it) {
    if (playing?.key == it.key) {
      _full(it);
    } else {
      setState(() => sel = it);
      _play(it);
    }
  }

  // Kanal uzerine gelince secili kanali guncelle
  void _focus(Item it) {
    setState(() => sel = it);
    pt?.cancel();
  }

  // Tam ekranda kanal degistir: dir=1 sonraki, dir=-1 onceki
  void zap(int dir) {
    if (list.isEmpty) return;
    final k = playing?.key;
    var i = list.indexWhere((e) => e.key == k);
    i = i < 0 ? 0 : (i + dir) % list.length;
    final it = list[i];
    pt?.cancel();
    _play(it);
    Store.setLastLive(it);
    setState(() => sel = it);
  }

  // Ayni oynaticiyla tam ekran: kanal yeniden baglanmaz
  Future<void> _full(Item it) async {
    pt?.cancel();
    if (playing?.key != it.key) _play(it);
    sel = it;
    Store.setLastLive(it);
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => _TvFull(this)));
    if (mounted) setState(() {});
  }

  (String, List<String>) _cleanCh(String raw) {
    var s = raw.trim();
    s = s.replaceFirst(RegExp(r'^[A-Za-z]{2}\s*[:\-|]\s*'), '');
    final parts = s.split('|').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final name = (parts.isEmpty ? raw : parts.first).trim();
    final tags = <String>[];
    for (var i = 1; i < parts.length; i++) {
      final t = parts[i].replaceAll(RegExp(r'\+{2,}$'), '').replaceAll(RegExp(r'\+$'), '').trim();
      if (t.isNotEmpty && tags.length < 2) tags.add(t);
    }
    return (name, tags);
  }

  Widget _chTag(BuildContext c, String t, {double fs = 10.5}) {
    final u = t.toUpperCase();
    Color bg = const Color(0x24FFFFFF), bd = const Color(0x3DFFFFFF), fg = Colors.white70;
    if (u.contains('4K') || u.contains('UHD')) {
      bg = const Color(0x2EF59E0B); bd = const Color(0x80F59E0B); fg = const Color(0xFFFDE68A);
    } else if (u.contains('FHD') || u.contains('1080')) {
      bg = const Color(0x2E38BDF8); bd = const Color(0x8038BDF8); fg = const Color(0xFFBAE6FD);
    } else if (u.contains('HD') || u.contains('720')) {
      bg = const Color(0x2E10B981); bd = const Color(0x8010B981); fg = const Color(0xFFA7F3D0);
    } else if (u.contains('PREM') || u.contains('VIP')) {
      bg = TvTheme.p.accent.withAlpha(0x33); bd = TvTheme.p.accent.withAlpha(0x80); fg = TvTheme.p.soft;
    }
    return Container(
      padding: EdgeInsets.symmetric(horizontal: _s(c, 6), vertical: _s(c, 2)),
      decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(_s(c, 6)),
          border: Border.all(color: bd, width: 0.8)),
      child: Text(t,
          style: TextStyle(color: fg, fontSize: _s(c, fs), fontWeight: FontWeight.w700)),
    );
  }

  Widget _chan(Item it, int idx) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Expanded(
            child: TvTile(
                focusNode: _chanNode(idx),
                scale: 1.03,
                onTap: () => _ok(it),
                onFocus: () {
                  _chanIdx = idx;
                  _onStar = false;
                  _focus(it);
                },
                builder: (c, f) => Container(
                    height: _s(c, 64),
                    padding: EdgeInsets.symmetric(horizontal: _s(c, 8)),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                        color: f ? null : const Color(0x14FFFFFF),
                        gradient: f
                            ? LinearGradient(
                                stops: const [0.0, 0.0085, 0.0085, 1.0],
                                colors: [_mark, _mark, _glass, _glass])
                            : null,
                        borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      SizedBox(
                          width: _s(c, 48),
                          height: _s(c, 48),
                          child: _img(c, it)),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Builder(builder: (c) {
                        final (nm, tgs) = _cleanCh(it.name);
                        return Row(children: [
                          Expanded(
                              child: Text(nm,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: _s(c, 15.5),
                                      fontWeight: FontWeight.w600))),
                          if (tgs.isNotEmpty) ...[
                            SizedBox(width: _s(c, 6)),
                            _chTag(c, tgs.first),
                          ],
                        ]);
                      })),
                    ])))),
        const SizedBox(width: 6),
        TvTile(
            focusNode: _starNode(idx),
            scale: 1.15,
            onTap: () async {
              await Store.toggle(it);
              if (!mounted) return;
              setState(() {
                if (cat?.id == '__fav') _load();
              });
            },
            onFocus: () {
              _chanIdx = idx;
              _onStar = true;
            },
            builder: (c, f) => Container(
                padding: EdgeInsets.all(_s(c, 10)),
                decoration: BoxDecoration(
                    color: f ? _glass : const Color(0x14FFFFFF),
                    shape: BoxShape.circle),
                child: Icon(
                    Store.isFavorite(it)
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: Store.isFavorite(it)
                        ? const Color(0xFFFFC107)
                        : (f ? Colors.white : Colors.white54),
                    size: _s(c, 24)))),
      ]));

  Widget _preview(BuildContext c) {
    final it = sel;
    return Container(
        margin: EdgeInsets.only(bottom: _s(c, 24)),
        padding: EdgeInsets.all(_s(c, 12)),
        decoration: BoxDecoration(
            color: const Color(0x14FFFFFF),
            borderRadius: BorderRadius.circular(16)),
        child: it == null
            ? _msg('Bir kanal seç')
            : Column(
                mainAxisAlignment: MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onKeyEvent: _onPreviewKey,
                    child: TvTile(
                        focusNode: _previewNode,
                        bare: true,
                        scale: 1.0,
                        onTap: () => _ok(it),
                        builder: (c, f) => Container(
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: f ? _glow : Colors.transparent,
                                    width: 2)),
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: AspectRatio(
                                    aspectRatio: 16 / 9,
                                    child: ColoredBox(
                                        color: Colors.black,
                                        child: player is! Player
                                            ? ExoView(player: player, preview: true)
                                            : Video(
                                                controller: controller,
                                                controls: NoVideoControls))))))),
                SizedBox(height: _s(c, 14)),
                Builder(builder: (c) {
                  final (nm, tgs) = _cleanCh(it.name);
                  return Column(children: [
                    Text(nm,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: _s(c, 21),
                            fontWeight: FontWeight.w800)),
                    SizedBox(height: _s(c, 10)),
                    StreamBuilder<double?>(
                      stream: Extras.playerFpsStream(player),
                      initialData: Extras.readPlayerFps(player),
                      builder: (c, fsn) {
                        final fv = fsn.data ?? Extras.readPlayerFps(player);
                        if (fv != null) Extras.saveFps(it, fv);
                        final pFps = (fv != null && fv >= 10)
                            ? '${fv.round()} FPS'
                            : Extras.fpsTag(it, const {});
                        return Wrap(
                          alignment: WrapAlignment.center,
                          spacing: _s(c, 6),
                          runSpacing: _s(c, 6),
                          children: [
                            _chTag(c, '● CANLI', fs: 11.5),
                            if ((cat?.name ?? '').isNotEmpty)
                              _chTag(c, cat!.name, fs: 11.5),
                            if (pFps.isNotEmpty)
                              _chTag(c, pFps, fs: 11.5),
                            for (final tg in tgs)
                              _chTag(c, tg, fs: 11.5),
                          ],
                        );
                      },
                    ),
                    SizedBox(height: _s(c, 14)),
                    Container(
                      padding: EdgeInsets.symmetric(
                          horizontal: _s(c, 14), vertical: _s(c, 8)),
                      decoration: BoxDecoration(
                          color: const Color(0x18FFFFFF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0x26FFFFFF))),
                      child: Text(
                        'OK: Tam ekran  •  ★: Favori  •  ◀▶: Kategori',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: _s(c, 12.5),
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]);
                }),
              ]));
  }

  @override
  Widget build(BuildContext context) => Padding(
      padding: EdgeInsets.fromLTRB(
          _s(context, 24), _s(context, 24), _s(context, 24), 0),
      child: Row(children: [
        SizedBox(
            width: _s(context, 210),
            child: Focus(
                focusNode: _catBox,
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _onCatKey,
                child: ListView.builder(
                    controller: _catCtrl,
                    cacheExtent: _s(context, 480),
                    itemExtent: _catRowH(context),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    itemCount: shownCats.length + 1,
                    itemBuilder: (c, i) {
                      if (i == shownCats.length) return _editTile(c);
                      final k = shownCats[i];
                      final on = (_focusCat ?? cat?.id) == k.id;
                      return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Center(
                              child: TvTile(
                                  focusNode: _catNode(i),
                                  scale: 1.03,
                                  onTap: () {
                                    if (edit) {
                                      _hideToggle(k);
                                    } else {
                                      t?.cancel();
                                      setState(() => _focusCat = k.id);
                                      if (cat?.id != k.id) {
                                        _pick(k, now: true);
                                        _enterLoadedCat(k.id);
                                      } else if (list.isNotEmpty) {
                                        final pIdx = playing == null
                                            ? -1
                                            : list.indexWhere(
                                                (item) =>
                                                    item.key == playing!.key);
                                        _focusChanAt(pIdx >= 0 ? pIdx : 0);
                                      } else {
                                        _enterLoadedCat(k.id);
                                      }
                                    }
                                  },
                                  onFocus: () {
                                    if (!edit) {
                                      setState(() => _focusCat = k.id);
                                      _pick(k);
                                    }
                                  },
                                  builder: (c, f) => Container(
                                      height: _s(c, 46),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14),
                                      alignment: Alignment.centerLeft,
                                      decoration: BoxDecoration(
                                          color: f ? _glass : null,
                                          gradient: (!f && on)
                                              ? LinearGradient(
                                                  stops: const [
                                                    0.0,
                                                    0.014,
                                                    0.014,
                                                    1.0
                                                  ],
                                                  colors: [
                                                    _mark,
                                                    _mark,
                                                    const Color(0x26FFFFFF),
                                                    const Color(0x26FFFFFF)
                                                  ])
                                              : null,
                                          borderRadius:
                                              BorderRadius.circular(12)),
                                      child: Text(k.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              color: f
                                                  ? Colors.white
                                                  : (edit &&
                                                          Store.hidden(
                                                                  Kind.live)
                                                              .contains(k.id))
                                                      ? Colors.white38
                                                      : Colors.white,
                                              fontSize: _s(c, 15),
                                              fontWeight: on
                                                  ? FontWeight.w700
                                                  : FontWeight.w400))))));
                    }))),
        const SizedBox(width: 16),
        SizedBox(
            width: _s(context, 400),
            child: Focus(
                focusNode: _chanBox,
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _onChanKey,
                child: FutureBuilder<List<Item>>(
                    future: chans,
                    builder: (c, s) {
                      if (s.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (s.hasError) return _msg('Kanallar yüklenemedi.');
                      if (!s.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final l = s.data!;
                      list = l;
                      if (l.isEmpty) {
                        return _msg(cat?.id == '__fav'
                            ? 'Favori kanal yok. Bir kanalın sağındaki yıldızda OK’a basarak ekle.'
                            : 'Bu listede kanal yok.');
                      }
                      return ListView.builder(
                          controller: _chanCtrl,
                          cacheExtent: _s(context, 560),
                          itemExtent: _chanRowH(context),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          itemCount: l.length,
                          itemBuilder: (c, i) => _chan(l[i], i));
                    }))),
        const SizedBox(width: 16),
        Expanded(child: _preview(context)),
      ]));
}

// Tam ekran canli yayin: TiviMate OSD + OK kanal listesi + donma bekcisi
class _TvFull extends StatefulWidget {
  final _TvLiveState o;
  const _TvFull(this.o);
  @override
  State<_TvFull> createState() => _TvFullState();
}

class _TvFullState extends State<_TvFull> {
  Timer? hide, _dog;
  bool show = true, _drawer = false;
  int _cursor = 0, _dogTries = 0, _st = 0;
  Duration _lp = Duration.zero;
  final ScrollController _dsc = ScrollController();
  String quality = '';
  StreamSubscription? hs;
  int _pic = tvPicGet();

  void _cyc(int d) {
    _pic = (_pic + d + tvPicNames.length) % tvPicNames.length;
    Store.prefs.setInt('tv_pic', _pic);
    tvApplyPic(widget.o.player, _pic, true);
    _flash();
  }

  void _startWatchdog() {
    _dog?.cancel();
    _lp = Duration.zero;
    _st = 0;
    _dog = Timer.periodic(const Duration(seconds: 4), (_) {
      final cur = widget.o.playing;
      if (!mounted || cur == null) return;
      final s = widget.o.player.state;
      if (!s.playing && !s.buffering) {
        _st = 0;
        return;
      }
      if (s.position == _lp && !s.buffering) {
        _st++;
      } else {
        _st = 0;
        _lp = s.position;
        _dogTries = 0;
      }
      if (_st >= 2 && _dogTries < 3) {
        _st = 0;
        _dogTries++;
        widget.o.player.open(Media(widget.o.widget.d.x.url(cur)));
      }
    });
  }

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    hs = widget.o.player.stream.height.listen((h) {
      if (!mounted || h == null || h <= 0) return;
      setState(() => quality = (widget.o.player.state.width ?? 0) > 0
          ? '${widget.o.player.state.width}x$h'
          : '${h}p');
    });
    _startWatchdog();
    _flash();
  }

  @override
  void dispose() {
    hide?.cancel();
    _dog?.cancel();
    hs?.cancel();
    _dsc.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _flash() {
    hide?.cancel();
    setState(() => show = true);
    hide = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => show = false);
    });
  }

  void _zap(int d) {
    quality = '';
    _dogTries = 0;
    _st = 0;
    widget.o.zap(d);
    _flash();
  }

  void _syncCursor(double itemH) {
    final l = widget.o.list, k = widget.o.playing?.key;
    final i = k == null ? 0 : l.indexWhere((e) => e.key == k);
    _cursor = i < 0 ? 0 : i;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_dsc.hasClients && l.isNotEmpty) {
        _dsc.jumpTo((_cursor * itemH - itemH * 3)
            .clamp(0.0, _dsc.position.maxScrollExtent));
      }
    });
  }

  void _moveCursor(int d, double itemH) {
    final l = widget.o.list;
    if (l.isEmpty) return;
    setState(() => _cursor = (_cursor + d + l.length) % l.length);
    if (_dsc.hasClients) {
      _dsc.animateTo(
          (_cursor * itemH - itemH * 3)
              .clamp(0.0, _dsc.position.maxScrollExtent),
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut);
    }
  }

  String _qTier(String q) {
    final h =
        int.tryParse(RegExp(r'(\d+)p?$').firstMatch(q.trim())?.group(1) ?? '') ??
            0;
    return h >= 2000
        ? '4K UHD'
        : h >= 1000
            ? '1080p FHD'
            : h >= 700
                ? '720p HD'
                : h > 0
                    ? 'SD'
                    : '';
  }

  Widget _badge(BuildContext c, String txt,
          {Color bg = const Color(0x1FFFFFFF),
          Color bd = const Color(0x33FFFFFF),
          Color fg = Colors.white,
          IconData? ic}) =>
      Container(
        padding:
            EdgeInsets.symmetric(horizontal: _s(c, 10), vertical: _s(c, 4)),
        decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(_s(c, 8)),
            border: Border.all(color: bd)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (ic != null) ...[
            Icon(ic, size: _s(c, 14), color: fg),
            SizedBox(width: _s(c, 5))
          ],
          Text(txt,
              style: TextStyle(
                  color: fg,
                  fontSize: _s(c, 13),
                  fontWeight: FontWeight.w700)),
        ]),
      );

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    final k = e.logicalKey,
        ok = k == LogicalKeyboardKey.select ||
            k == LogicalKeyboardKey.enter ||
            k == LogicalKeyboardKey.numpadEnter ||
            k == LogicalKeyboardKey.gameButtonA;
    if (_drawer) {
      if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
        return KeyEventResult.handled;
      }
      final h = _s(context, 56);
      if (k == LogicalKeyboardKey.arrowDown ||
          k == LogicalKeyboardKey.channelUp ||
          k == LogicalKeyboardKey.pageDown) {
        _moveCursor(1, h);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowUp ||
          k == LogicalKeyboardKey.channelDown ||
          k == LogicalKeyboardKey.pageUp) {
        _moveCursor(-1, h);
        return KeyEventResult.handled;
      }
      if (e is KeyDownEvent && ok) {
        final l = widget.o.list;
        if (_cursor >= 0 && _cursor < l.length) {
          final p = l[_cursor];
          quality = '';
          _dogTries = 0;
          _st = 0;
          widget.o.pt?.cancel();
          widget.o._play(p);
          Store.setLastLive(p);
          widget.o.sel = p;
        }
        setState(() => _drawer = false);
        _flash();
        return KeyEventResult.handled;
      }
      if (e is KeyDownEvent &&
          (k == LogicalKeyboardKey.arrowLeft ||
              k == LogicalKeyboardKey.escape ||
              k == LogicalKeyboardKey.goBack)) {
        setState(() => _drawer = false);
        return KeyEventResult.handled;
      }
      return KeyEventResult.handled;
    }
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.arrowDown ||
        k == LogicalKeyboardKey.channelUp ||
        k == LogicalKeyboardKey.pageDown) {
      _zap(1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp ||
        k == LogicalKeyboardKey.channelDown ||
        k == LogicalKeyboardKey.pageUp) {
      _zap(-1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      _cyc(1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      _cyc(-1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.info || k == LogicalKeyboardKey.guide) {
      _flash();
      return KeyEventResult.handled;
    }
    if (ok) {
      if (widget.o.list.isNotEmpty) {
        setState(() => _drawer = true);
        _syncCursor(_s(context, 56));
      } else {
        _flash();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaPlayPause) {
      widget.o.player.playOrPause();
      _flash();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.o.playing, l = widget.o.list, itemH = _s(context, 56);
    final chIdx = it == null ? -1 : l.indexWhere((e) => e.key == it.key);
    final qRaw = quality.trim(), qTier = _qTier(qRaw), osd = show && !_drawer;
    return PopScope(
        canPop: !_drawer,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _drawer && mounted) {
            setState(() => _drawer = false);
          }
        },
        child: Scaffold(
            backgroundColor: Colors.black,
            body: Focus(
            autofocus: true,
            onKeyEvent: _key,
            child: Stack(children: [
              Positioned.fill(
                  child: widget.o.player is! Player
                      ? ExoView(player: widget.o.player, fit: BoxFit.contain)
                      : Video(
                          controller: widget.o.controller,
                          controls: NoVideoControls,
                          fit: BoxFit.contain)),
              Positioned.fill(
                  child: IgnorePointer(
                      child: StreamBuilder<bool>(
                          stream: widget.o.player.stream.buffering,
                          initialData: widget.o.player.state.buffering,
                          builder: (_, bs) => (bs.data == true)
                              ? Center(
                                  child:
                                      CircularProgressIndicator(color: _mark))
                              : const SizedBox.shrink()))),
              Positioned(
                  left: _s(context, 36),
                  right: _s(context, 36),
                  bottom: _s(context, 28),
                  child: IgnorePointer(
                      child: AnimatedSlide(
                          offset: osd ? Offset.zero : const Offset(0, 0.14),
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          child: AnimatedOpacity(
                              opacity: osd ? 1 : 0,
                              duration: const Duration(milliseconds: 220),
                              child: Container(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: _s(context, 20),
                                      vertical: _s(context, 16)),
                                  decoration: BoxDecoration(
                                      gradient: LinearGradient(colors: [
                                        TvTheme.p.hudA.withAlpha(0xD9),
                                        TvTheme.p.hudB.withAlpha(0xE8)
                                      ]),
                                      borderRadius: BorderRadius.circular(
                                          _s(context, 18)),
                                      border: Border.all(
                                          color: const Color(0x3DFFFFFF),
                                          width: 1.2)),
                                  child: Row(children: [
                                    Container(
                                        width: _s(context, 4),
                                        height: _s(context, 62),
                                        color: _red),
                                    SizedBox(width: _s(context, 14)),
                                    Container(
                                        width: _s(context, 74),
                                        height: _s(context, 74),
                                        padding:
                                            EdgeInsets.all(_s(context, 8)),
                                        decoration: BoxDecoration(
                                            color: const Color(0x24FFFFFF),
                                            borderRadius:
                                                BorderRadius.circular(
                                                    _s(context, 14))),
                                        child: (it != null &&
                                                it.icon.isNotEmpty)
                                            ? Image.network(it.icon,
                                                cacheWidth: 160,
                                                fit: BoxFit.contain,
                                                errorBuilder: (_, __, ___) =>
                                                    Icon(Icons.live_tv_rounded,
                                                        color: Colors.white70,
                                                        size: _s(context, 34)))
                                            : Icon(Icons.live_tv_rounded,
                                                color: Colors.white70,
                                                size: _s(context, 34))),
                                    SizedBox(width: _s(context, 18)),
                                    Expanded(
                                        child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                          Text(
                                              chIdx >= 0
                                                  ? '${chIdx + 1}. ${it?.name ?? ''}'
                                                  : (it?.name ?? ''),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: _s(context, 24),
                                                  fontWeight: FontWeight.w800)),
                                          SizedBox(height: _s(context, 10)),
                                          Wrap(
                                              spacing: _s(context, 8),
                                              runSpacing: _s(context, 6),
                                              children: [
                                                StreamBuilder<bool>(
                                                    stream: widget.o.player
                                                        .stream.buffering,
                                                    initialData: widget
                                                        .o
                                                        .player
                                                        .state
                                                        .buffering,
                                                    builder: (_, bs) {
                                                      final b = bs.data == true;
                                                      return _badge(
                                                          context,
                                                          b
                                                              ? 'YÜKLENİYOR'
                                                              : 'CANLI',
                                                          bg: b
                                                              ? const Color(
                                                                  0x33F59E0B)
                                                              : TvTheme.p.accent.withAlpha(0x33),
                                                          bd: b
                                                              ? const Color(
                                                                  0x80F59E0B)
                                                              : TvTheme.p.accent.withAlpha(0x80),
                                                          fg: b
                                                              ? const Color(
                                                                  0xFFFDE68A)
                                                              : TvTheme.p.soft,
                                                          ic: Icons
                                                              .fiber_manual_record_rounded);
                                                    }),
                                                _badge(
                                                    context,
                                                    widget.o.cat?.name ??
                                                        'Canlı TV',
                                                    ic: Icons.tv_rounded),
                                                StreamBuilder<double?>(
                                                  stream: Extras.playerFpsStream(widget.o.player),
                                                  initialData: Extras.readPlayerFps(widget.o.player),
                                                  builder: (_, fsn) {
                                                    final fv = fsn.data ?? Extras.readPlayerFps(widget.o.player);
                                                    final cur = widget.o.playing;
                                                    if (fv != null && cur != null) Extras.saveFps(cur, fv);
                                                    final lf = (fv != null && fv >= 10)
                                                        ? '${fv.round()} FPS'
                                                        : (cur != null ? Extras.fpsTag(cur, const {}) : '');
                                                    if (qTier.isEmpty && lf.isEmpty) return const SizedBox.shrink();
                                                    final lbl = qTier.isNotEmpty
                                                        ? (lf.isNotEmpty ? '$qTier • $lf' : qTier)
                                                        : lf;
                                                    return _badge(context, lbl,
                                                        bg: const Color(0x2E38BDF8),
                                                        bd: const Color(0x8038BDF8),
                                                        fg: const Color(0xFFBAE6FD),
                                                        ic: qTier.isNotEmpty ? Icons.hd_rounded : Icons.speed_rounded);
                                                  },
                                                ),
                                                if (qRaw.isNotEmpty)
                                                  _badge(context, qRaw),
                                              ]),
                                        ])),
                                    SizedBox(width: _s(context, 16)),
                                    Container(
                                        width: 1,
                                        height: _s(context, 58),
                                        color: const Color(0x2EFFFFFF)),
                                    SizedBox(width: _s(context, 18)),
                                    _TiviClock(scale: _s(context, 1)),
                                  ])))))),
              if (_drawer)
                Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: _s(context, 380),
                    child: Container(
                        decoration: BoxDecoration(
                            gradient: LinearGradient(
                                colors: [TvTheme.p.hudA, TvTheme.p.hudB]),
                            border: Border(
                                right: BorderSide(
                                    color: TvTheme.p.accent.withAlpha(0x66), width: 1.5))),
                        padding: EdgeInsets.fromLTRB(
                            _s(context, 20),
                            _s(context, 24),
                            _s(context, 16),
                            _s(context, 20)),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.o.cat?.name ?? 'Kanallar',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: _s(context, 22),
                                      fontWeight: FontWeight.w800)),
                              SizedBox(height: _s(context, 12)),
                              Expanded(
                                  child: ListView.builder(
                                      controller: _dsc,
                                      itemExtent: itemH,
                                      itemCount: l.length,
                                      itemBuilder: (c, i) {
                                        final ch = l[i],
                                            cur = i == _cursor,
                                            on = ch.key == it?.key;
                                        return Container(
                                            margin: const EdgeInsets.only(
                                                bottom: 6),
                                            padding: EdgeInsets.symmetric(
                                                horizontal: _s(c, 12)),
                                            decoration: BoxDecoration(
                                                color: cur
                                                    ? _red
                                                    : on
                                                        ? TvTheme.p.accent.withAlpha(0x33)
                                                        : const Color(
                                                            0x14FFFFFF),
                                                borderRadius:
                                                    BorderRadius.circular(10)),
                                            child: Row(children: [
                                              SizedBox(
                                                  width: _s(c, 34),
                                                  height: _s(c, 34),
                                                  child: ch.icon.isEmpty
                                                      ? Icon(
                                                          Icons
                                                              .live_tv_rounded,
                                                          color:
                                                              Colors.white70,
                                                          size: _s(
                                                              context, 20))
                                                      : Image.network(ch.icon,
                                                          cacheWidth: 96,
                                                          fit: BoxFit.contain,
                                                          errorBuilder: (_,
                                                                  __,
                                                                  ___) =>
                                                              Icon(
                                                                  Icons
                                                                      .live_tv_rounded,
                                                                  color: Colors
                                                                      .white70,
                                                                  size: _s(
                                                                      context,
                                                                      20)))),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                  child: Text(ch.name,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: _s(c, 16),
                                                          fontWeight: cur || on
                                                              ? FontWeight.w700
                                                              : FontWeight
                                                                  .w400))),
                                              if (on)
                                                Icon(Icons.play_arrow_rounded,
                                                    color: Colors.white,
                                                    size: _s(c, 22)),
                                            ]));
                                      })),
                            ]))),
            ]))));
  }
}

class _TiviClock extends StatefulWidget {
  final double scale;
  const _TiviClock({required this.scale});
  @override
  State<_TiviClock> createState() => _TiviClockState();
}

class _TiviClockState extends State<_TiviClock> {
  static const _d = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
  static const _m = [
    'Oca',
    'Şub',
    'Mar',
    'Nis',
    'May',
    'Haz',
    'Tem',
    'Ağu',
    'Eyl',
    'Eki',
    'Kas',
    'Ara'
  ];
  late DateTime _n = DateTime.now();
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _n = DateTime.now());
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scale,
        hh = _n.hour.toString().padLeft(2, '0'),
        mm = _n.minute.toString().padLeft(2, '0');
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('$hh:$mm',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 31 * s,
                  height: 1.05,
                  fontWeight: FontWeight.w800)),
          SizedBox(height: 4 * s),
          Text('${_n.day} ${_m[_n.month - 1]} ${_d[_n.weekday - 1]}',
              style: TextStyle(
                  color: const Color(0xB8CBD5E1),
                  fontSize: 13.5 * s,
                  fontWeight: FontWeight.w600)),
        ]);
  }
}
