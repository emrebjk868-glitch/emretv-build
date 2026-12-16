part of 'main_tv.dart';

// Canli TV: kanal listesi + kucuk canli onizleme + tam ekran (kanal degistirmeli)

class TvLive extends StatefulWidget {
  // Canli sekme disinda onizleme arkada calmasin
  static final ValueNotifier<bool> active = ValueNotifier<bool>(true);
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
    cat = cats.first;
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
      child: TvTile(glowColor: Colors.white, 
          scale: 1.03,
          onTap: _toggleEdit,
          builder: (c, f) => Container(
              padding:
                  EdgeInsets.symmetric(horizontal: 14, vertical: _s(c, 12)),
              decoration: BoxDecoration(
                  color: f ? _red : const Color(0x33E53935),
                  borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Icon(edit ? Icons.check_rounded : Icons.tune_rounded,
                    size: _s(c, 18),
                    color: f ? Colors.white : Colors.white70),
                const SizedBox(width: 8),
                Text(edit ? 'Bitti' : 'Düzenle',
                    style: TextStyle(
                        color: f ? Colors.white : Colors.white,
                        fontSize: _s(c, 15))),
              ]))));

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
      _pl?.play();
    } else {
      pt?.cancel();
      _pl?.pause();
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
    if (!mounted) return;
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

  // Kanal uzerine gelince 0.7 sn sonra onizlemeyi baslat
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

  Widget _chan(Item it) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Expanded(
            child: TvTile(glowColor: Colors.white, 
                scale: 1.03,
                onTap: () => _ok(it),
                onFocus: () => _focus(it),
                builder: (c, f) => Container(
                    padding: EdgeInsets.all(_s(c, 8)),
                    decoration: BoxDecoration(
                        color: f ? null : const Color(0x14FFFFFF), gradient: f ? const LinearGradient(colors: [Color(0xFFFFA45E), Color(0xFFFF7F36)]) : null, borderRadius: BorderRadius.circular(12)),
 child: Row(children: [
                      SizedBox(
                          width: _s(c, 48),
                          height: _s(c, 48),
                          child: _img(c, it)),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(it.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: f ? const Color(0xFF2A0F06) : Colors.white,
                                  fontSize: _s(c, 16)))),
                    ])))),
        const SizedBox(width: 6),
        TvTile(glowColor: Colors.white, 
            scale: 1.15,
            onTap: () async {
              await Store.toggle(it);
              if (!mounted) return;
              setState(() {
                if (cat?.id == '__fav') _load();
              });
            },
            builder: (c, f) => Container(
                padding: EdgeInsets.all(_s(c, 10)),
                decoration: BoxDecoration(
                    color: f ? _red : const Color(0x14FFFFFF),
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
        padding: EdgeInsets.all(_s(c, 16)),
        decoration: BoxDecoration(
            color: const Color(0x14FFFFFF),
            borderRadius: BorderRadius.circular(16)),
        child: it == null
            ? _msg('Bir kanal seç')
            : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                TvTile(glowColor: Colors.white, 
                    scale: 1.04,
                    onTap: () => _ok(it),
                    builder: (c, f) => Container(
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: f ? _red : Colors.transparent,
                                width: 3)),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: AspectRatio(
                                aspectRatio: 16 / 9,
                                child: player is! Player
                                    ? ExoView(player: player)
                                    : Video(
                                        controller: controller,
                                        controls: NoVideoControls))))),
                SizedBox(height: _s(c, 14)),
                Text(it.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: _s(c, 20),
                        fontWeight: FontWeight.w700)),
                SizedBox(height: _s(c, 8)),
                Text('OK: tam ekran izle',
                    style: TextStyle(
                        color: Colors.white54, fontSize: _s(c, 14))),
              ]));
  }

  String? _focusCat;

  @override
  Widget build(BuildContext context) => Padding(
      padding: EdgeInsets.fromLTRB(
          _s(context, 24), _s(context, 24), _s(context, 24), 0),
      child: Row(children: [
        SizedBox(
            width: _s(context, 210),
            child: ListView.builder(
                itemCount: shownCats.length + 1,
                itemBuilder: (c, i) {
                  if (i == shownCats.length) return _editTile(c);
                  final k = shownCats[i];
                  final on = (_focusCat ?? cat?.id) == k.id;
                  return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TvTile(glowColor: Colors.white, 
                          scale: 1.03,
                          onTap: () {
                            if (edit) {
                              _hideToggle(k);
                            } else {
                              setState(() => _focusCat = k.id); _pick(k, now: true);
                            }
                          },
                          onFocus: () {
 if (!edit) { setState(() => _focusCat = k.id); _pick(k); }
 },
                          builder: (c, f) => Container(
                              padding: EdgeInsets.symmetric(
                                  horizontal: 14, vertical: _s(c, 12)),
                              decoration: BoxDecoration(
                                  color: f ? const Color(0xFFE0412E) : null, gradient: (!f && on) ? const LinearGradient(stops: [0.0, 0.02, 0.02, 1.0], colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x26FFFFFF), Color(0x26FFFFFF)]) : null, borderRadius: BorderRadius.circular(12)),
                              child: Text(k.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: f
                                          ? Colors.white
                                          : (edit &&
                                                  Store.hidden(Kind.live)
                                                      .contains(k.id))
                                              ? Colors.white38
                                              : Colors.white,
                                      fontSize: _s(c, 15),
                                      fontWeight: on
                                          ? FontWeight.w700
                                          : FontWeight.w400)))));
                })),
        const SizedBox(width: 16),
        SizedBox(
            width: _s(context, 400),
            child: FutureBuilder<List<Item>>(
                future: chans,
                builder: (c, s) {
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
                      itemCount: l.length,
                      itemBuilder: (c, i) => _chan(l[i]));
                })),
        const SizedBox(width: 16),
        Expanded(child: _preview(context)),
      ]));
}

// Tam ekran canli yayin: Asagi/CH+ sonraki, Yukari/CH- onceki kanal
class _TvFull extends StatefulWidget {
  final _TvLiveState o;
  const _TvFull(this.o);
  @override
  State<_TvFull> createState() => _TvFullState();
}

class _TvFullState extends State<_TvFull> {
  Timer? hide;
  bool show = true;
  String quality = '';
  StreamSubscription? hs;
  int _pic = tvPicGet();

  void _cyc(int d) {
    _pic = (_pic + d + tvPicNames.length) % tvPicNames.length;
    Store.prefs.setInt('tv_pic', _pic);
    tvApplyPic(widget.o.player, _pic, true);
    _flash();
  }

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    hs = widget.o.player.stream.height.listen((h) {
      if (!mounted || h == null || h <= 0) return;
      setState(() => quality = (widget.o.player.state.width ?? 0) > 0 ? '${widget.o.player.state.width}x$h' : '${h}p');
    });
    _flash();
  }

  @override
  void dispose() {
    hide?.cancel();
    hs?.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  // Kanal bilgisini 4 sn goster
  void _flash() {
    hide?.cancel();
    setState(() => show = true);
    hide = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => show = false);
    });
  }

  void _zap(int d) {
    quality = '';
    widget.o.zap(d);
    _flash();
  }

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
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
    if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter) {
      _flash();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaPlayPause) {
      widget.o.player.playOrPause();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.o.playing;
    return Scaffold(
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
              Positioned(
                  left: _s(context, 32),
                  top: _s(context, 28),
                  child: AnimatedOpacity(
                      opacity: show ? 1 : 0,
                      duration: const Duration(milliseconds: 250),
                      child: Container(
                          padding: EdgeInsets.symmetric(
                              horizontal: _s(context, 16),
                              vertical: _s(context, 8)),
                          decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(10)),
                          child: Text(
                              quality.isEmpty
                                  ? (it?.name ?? '')
                                  : '${it?.name ?? ''}   •   $quality',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: _s(context, 22),
                                  fontWeight: FontWeight.w700))))),
              Positioned(
                  left: 0,
                  right: 0,
                  bottom: _s(context, 24),
                  child: AnimatedOpacity(
                      opacity: show ? 1 : 0,
                      duration: const Duration(milliseconds: 250),
                      child: Text('◀▶ görüntü: ${tvPicNames[_pic]}   •   ▲▼ kanal değiştir   •   Geri: listeye dön',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.white70,
                              fontSize: _s(context, 16))))),
            ])));
  }
}
