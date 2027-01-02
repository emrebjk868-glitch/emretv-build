import 'dart:math' as nm;
import 'tv_theme.dart';
import 'dart:async';
import 'btns.dart';
import 'dart:convert';
import 'dart:io' show File, Directory;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'api.dart';
import 'store.dart';
import 'extras.dart';
import 'intro.dart';
import 'title_logo.dart';
import 'subs.dart';
import 'exo.dart';

OverlayEntry? _playerSayEntry;
Timer? _playerSayTimer;

void _hidePlayerSay() {
  _playerSayTimer?.cancel();
  _playerSayTimer = null;
  _playerSayEntry?.remove();
  _playerSayEntry = null;
}

class PlayerScreen extends StatefulWidget {
  final String url;
  final Item item;
  final List<Item> queue;
  final String Function(Item)? urlOf;
  final String? seriesTitle;
  final bool openTracks;
  const PlayerScreen(this.url, this.item,
      {this.queue = const [], this.urlOf, this.seriesTitle, this.openTracks = false, super.key});
  @override
  State<PlayerScreen> createState() => _PlayerState();
}

class _PlayerState extends State<PlayerScreen> {
  static const _pipCh = MethodChannel('emretv/pip');
  bool _inPip = false;
  bool _mobLocked = false;
  bool _logoDone = false;
  static const _sysCh = MethodChannel('emretv/sys');
  double _dragVal = 0.0, _dragStartVal = 0.0, _dragStartY = 0.0;
  bool _dragRight = false, _dragActive = false, _dragReady = false;
  String? _dragLabel;
  Timer? _dragHideT;
  Animation<double>? _routeAnim;
  AnimationStatusListener? _routeL;
  void _hookRoutePop() {
    if (UiX.tv) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final a = ModalRoute.of(context)?.animation;
      if (a == null) return;
      _routeAnim = a;
      _routeL = (s) {
        if (s == AnimationStatus.reverse && !_handoff) _restorePortrait();
      };
      a.addStatusListener(_routeL!);
    });
  }
  void _restorePortrait() {
    if (UiX.tv) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }
  Future<void> _vDragStart(DragStartDetails d, double width) async {
    if (UiX.tv || _inPip || _mobLocked) return;
    _dragHideT?.cancel();
    _dragRight = d.globalPosition.dx >= width / 2;
    _dragStartY = d.globalPosition.dy;
    _dragActive = true; _dragReady = false;
    double cur = 0.5;
    try {
      final r = await _sysCh.invokeMethod<num>(_dragRight ? 'getVol' : 'getBri');
      if (r != null) cur = r.toDouble().clamp(0.0, 1.0);
    } catch (_) {}
    if (!mounted || !_dragActive) return;
    _dragStartVal = cur; _dragVal = cur; _dragReady = true;
    setState(() => _dragLabel = '${(_dragVal * 100).round()}%');
  }
  void _vDragUpdate(DragUpdateDetails d, double height) {
    if (!_dragActive || !_dragReady || UiX.tv || _inPip || _mobLocked) return;
    final span = (height * 0.65).clamp(160.0, 500.0);
    final next = (_dragStartVal + (_dragStartY - d.globalPosition.dy) / span).clamp(_dragRight ? 0.0 : 0.01, 1.0);
    _dragVal = next;
    _sysCh.invokeMethod(_dragRight ? 'setVol' : 'setBri', next).catchError((_) {});
    setState(() => _dragLabel = '${(next * 100).round()}%');
  }
  void _vDragEnd() {
    _dragActive = false; _dragReady = false;
    _dragHideT?.cancel();
    _dragHideT = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _dragLabel = null);
    });
  }
  static bool _handoff = false;
  double speed = 1.0;
  bool introShow = false;
  Timer? introTimer;
  IntroInfo? introInfo;
  bool introDone = false;
  StreamSubscription? introSub;
  int? nextIn;
  Timer? nextTimer;
  StreamSubscription? doneSub;

  List<Item> _q = const [];
  bool _noNext = false;
  bool _gone = false;
  final _pillKey = GlobalKey();

  // Bolum listesini kaydet; liste gelmediyse kayittan bul
  void _loadQ() {
    _q = widget.queue;
    if (widget.item.kind != Kind.series) return;
    if (_q.isNotEmpty) {
      final sk = 'sq_${_q.first.key}';
      Store.prefs.setStringList(
          sk, _q.map((e) => jsonEncode(e.toJson())).toList());
      final existing = Store.prefs
          .getKeys()
          .where((k) => k.startsWith('sq_'))
          .toSet();
      final lru = (Store.prefs.getStringList('series_q_lru') ?? <String>[])
          .where((k) => existing.contains(k))
          .toList()
        ..remove(sk);
      for (final k in existing) {
        if (k != sk && !lru.contains(k)) lru.insert(0, k);
      }
      lru.add(sk);
      while (lru.length > 15) {
        Store.prefs.remove(lru.removeAt(0));
      }
      Store.prefs.setStringList('series_q_lru', lru);
      return;
    }
    for (final k in Store.prefs.getKeys().where((k) => k.startsWith('sq_'))) {
      final l = (Store.prefs.getStringList(k) ?? <String>[])
          .map((e) => Item.fromJson(jsonDecode(e)))
          .toList();
      if (l.any((e) => e.key == widget.item.key)) {
        _q = l;
        return;
      }
    }
  }

  Item? get nextItem {
    final i = _q.indexWhere((e) => e.key == widget.item.key);
    return (i >= 0 && i + 1 < _q.length) ? _q[i + 1] : null;
  }

  void skipIntro() {
    final d = player.state.duration;
    introDone = true;
    var t = (introInfo != null && introInfo!.hasIntro)
        ? Duration(milliseconds: introInfo!.endMs)
        : player.state.position +
            Duration(
                seconds: IntroSvc.fallbackSec(widget.item, widget.seriesTitle));
    if (d > Duration.zero && t > d) t = d;
    player.seek(t);
  }

  void nextLeadMenu() => showModalBottomSheet(
      context: context,
      builder: (c) => ListView(shrinkWrap: true, children: [
            const ListTile(title: Text('Sonraki bölüm ne kadar erken çıksın?')),
            for (final v in [45, 60, 75, 90, 120, 150, 180])
              ListTile(
                  title: Text('Bitişten $v sn önce'),
                  trailing: v == IntroSvc.nextLeadSec(widget.item, widget.seriesTitle)
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () {
                    IntroSvc.saveNextLeadSec(widget.item, v, widget.seriesTitle);
                    Navigator.pop(c);
                    if (mounted) setState(() {});
                  }),
          ]));

  void speedMenu() => showModalBottomSheet(
      context: context,
      builder: (c) => ListView(shrinkWrap: true, children: [
            ListTile(
                leading: const Icon(Icons.skip_next),
                title: Text((introInfo != null && introInfo!.hasIntro)
                    ? 'İntro: otomatik (bulundu)'
                    : 'Jeneriği geç süresi: ${IntroSvc.fallbackSec(widget.item, widget.seriesTitle)} sn'),
                subtitle: const Text('Dokun: süreyi ayarla'),
                onTap: () {
                  Navigator.pop(context);
                  introMenu();
                }),
            if (!live)
              ListTile(
                  leading: const Icon(Icons.skip_next_rounded),
                  title: Text('Sonraki bölüm süresi: ${IntroSvc.nextLeadSec(widget.item, widget.seriesTitle)} sn önce'),
                  subtitle: const Text('Dokun: diziye özel ayarla'),
                  onTap: () {
                    Navigator.pop(context);
                    nextLeadMenu();
                  }),
            const ListTile(title: Text('Oynatma hızı')),
            for (final v in [0.75, 1.0, 1.25, 1.5, 2.0])
              ListTile(
                  title: Text('${v}x'),
                  trailing: v == speed ? const Icon(Icons.check) : null,
                  onTap: () {
                    Navigator.pop(c);
                    player.setRate(v);
                    setState(() => speed = v);
                  }),
          ]));

  void introMenu() {
    var v = IntroSvc.fallbackSec(widget.item, widget.seriesTitle);
    showModalBottomSheet(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, set) => Padding(
                padding: const EdgeInsets.all(16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Jeneriği geç süresi (bu dizi için)'),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () => set(() => v = (v - 5).clamp(5, 300))),
                    Text('$v sn', style: const TextStyle(fontSize: 22)),
                    IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () => set(() => v = (v + 5).clamp(5, 300))),
                  ]),
                  FilledButton(
                      onPressed: () {
                        IntroSvc.saveSec(widget.item, v, widget.seriesTitle);
                        Navigator.pop(c);
                        say('Süre: $v sn');
                      },
                      child: const Text('Kaydet')),
                ]))));
  }

  int _resumeSec = 0;
  Timer? _liveDog;
  int _liveTry = 0;

  // SD/MPEG-2 yayinda yazilim cozucu: 768x576 icin islemciye yuk degil
  Future<void> _sdSoft() async {
    if (_emb) return;
    for (var i = 0; i < 10 && !closed && mounted; i++) {
      await Future.delayed(const Duration(milliseconds: 1200));
      try {
        final f = '${await (player.platform as dynamic).getProperty('video-format')}'
            .toLowerCase();
        if (f.contains('mpeg2') || f.contains('mpeg1')) {
          await (player.platform as dynamic).setProperty('hwdec', 'no');
          return;
        }
        if (f.isNotEmpty && f != 'null') return;
      } catch (_) {}
    }
  }

  void _startLiveDog() {
    var lastPos = player.state.position;
    var still = 0;
    var lastFrame = '';
    _liveDog = Timer.periodic(const Duration(seconds: 3), (t) async {
      if (closed || !mounted) {
        t.cancel();
        return;
      }
      final st = player.state;
      if (!st.playing && !st.buffering) {
        still = 0;
        lastPos = st.position;
        return;
      }
      var frame = '';
      try {
        frame =
            '${await (player.platform as dynamic).getProperty('estimated-frame-number')}';
      } catch (_) {}
      final stuck =
          st.position == lastPos || (frame.isNotEmpty && frame == lastFrame);
      lastFrame = frame;
      if (stuck) {
        still++;
      } else {
        still = 0;
        _liveTry = 0;
        lastPos = st.position;
      }
      if (player is Player && still >= 2) {
        still = 0;
        if (_liveTry >= (UiX.tv ? 3 : 5)) {
          t.cancel();
          say('Yayın bağlanamadı');
          return;
        }
        say('Yayın yeniden bağlanıyor...');
        _liveTry++;
        try {
          await player.open(Media(widget.url));
        } catch (_) {}
      }
    });
  }

  Future<void> findIntro() async {
    final info = await IntroSvc.lookup(
        widget.item, player.state.duration.inSeconds, widget.seriesTitle);
    if (closed || !mounted) return;
    introTimer?.cancel();
    if (info != null) introInfo = info;
    // Bilgi yoksa ilk 3 dk "Jeneriği geç" (ayarlı süre, varsayılan 85 sn)
    introSub = player.stream.position.listen((p) {
      final s = p.inMilliseconds;
      final resuming = _resumeSec > 10 && s < (_resumeSec - 5) * 1000;
      final show = !introDone &&
          !resuming &&
          ((info != null && info.hasIntro)
              ? s >= info.startMs - 3000 && s < info.endMs - 1000
              : (_resumeSec > 10 ? false : s < 90000));
      if (show != introShow && mounted) setState(() => introShow = show);
    });
  }

  void onDone() {
    if (live || closed || _noNext || nextTimer != null) return;
    if (nextItem == null) return;
    setState(() => nextIn = 10);
    nextTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || !player.state.playing && !player.state.completed) return;
      final n = (nextIn ?? 1) - 1;
      if (n <= 0) {
        goNext();
      } else {
        setState(() => nextIn = n);
      }
    });
  }

  void cancelNext() {
    _noNext = true;
    nextTimer?.cancel();
    nextTimer = null;
    setState(() => nextIn = null);
  }

  void goNext() {
    final n = nextItem;
    nextTimer?.cancel();
    nextTimer = null;
    if (n == null || !mounted) return;
    _noNext = true;
    _gone = true;
    final _ps = Store.parentSeries(widget.item);
    if (_ps != null) Store.setParentSeries(n, _ps);
    Store.setPosition(widget.item, 0);
    Store.touch(n);
    _handoff = true;
    final url = widget.urlOf?.call(n) ??
        widget.url.replaceFirst(RegExp(r'[^/]+$'), '${n.id}.${n.ext}');
    Navigator.pushReplacement(
        context,
        MaterialPageRoute(
            builder: (_) => PlayerScreen(url, n,
                seriesTitle: widget.seriesTitle,
                queue: _q,
                urlOf: widget.urlOf)));
  }

  Widget _nextPill() => GestureDetector(
      onTap: goNext,
      child: _NextPill(
          key: _pillKey,
          paused: () => !player.state.playing && !player.state.completed));

  Timer? _hudHideTimer;
  Timer? _seekHoldTimer;
  bool _showControls = false;

  String? _tapMsg;
  bool _tapRight = true;
  int _tapAcc = 0, _lastTapMs = 0;
  Offset _lastTapPos = Offset.zero;
  Timer? _tapMsgT;

  // Cift dokunus: sol/sag yarida 10 sn geri/ileri (yalnizca mobil)
  void _tapWatch(PointerDownEvent e) {
    if (live) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final near = (e.position - _lastTapPos).distance < 80;
    if (now - _lastTapMs < 320 && near) {
      final w = MediaQuery.of(context).size.width;
      final right = e.position.dx > w / 2;
      final dur = player.state.duration;
      var t = player.state.position + Duration(seconds: right ? 10 : -10);
      if (t < Duration.zero) t = Duration.zero;
      if (dur > Duration.zero && t > dur) t = dur;
      player.seek(t);
      if (_tapMsg == null || _tapRight != right) _tapAcc = 0;
      _tapAcc += 10;
      _tapMsgT?.cancel();
      setState(() {
        _tapRight = right;
        _tapMsg = '${right ? '+' : '-'}$_tapAcc sn';
      });
      _tapMsgT = Timer(const Duration(milliseconds: 800), () {
        if (mounted) setState(() => _tapMsg = null);
      });
      _lastTapMs = 0;
    } else {
      _lastTapMs = now;
      _lastTapPos = e.position;
    }
  }

  void _armHudAutoHide() {
    _hudHideTimer?.cancel();
    _dragHideT?.cancel();
    if (!_showControls && mounted) setState(() => _showControls = true);
    _hudHideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      if ((player.state.playing || player.state.position == Duration.zero) && _showControls) {
        setState(() => _showControls = false);
      }
    });
  }

  late final dynamic player = exoOn()
      ? ExoPlayer(live: live)
      : Player(
          configuration: PlayerConfiguration(
              bufferSize: UiX.tv ? 64 * 1024 * 1024 : 32 * 1024 * 1024));
  bool get _emb =>
      player is ExoPlayer ||
      (UiX.tv &&
          (live
              ? (Store.prefs.getBool('tv_embed_live') ?? true)
              : (Store.prefs.getBool('tv_embed') ?? true)));
  late final controller = VideoController(
    player,
    configuration: VideoControllerConfiguration(
      enableHardwareAcceleration: true,
      vo: _emb ? 'mediacodec_embed' : null,
      hwdec: _emb ? 'mediacodec' : null,
    ),
  );
  StreamSubscription? sub;
  Timer? sleepTimer;
  int _rep = 0;
  int _seekAcc = 0;
  Timer? _seekAccT;
  void _tvSeek(int dir, int rep) {
    if (live) return;
    final step = rep < 3 ? 10 : rep < 8 ? 30 : rep < 16 ? 60 : 120;
    final dur = player.state.duration;
    var t = player.state.position + Duration(seconds: dir * step);
    if (t < Duration.zero) t = Duration.zero;
    if (dur > Duration.zero && t > dur) t = dur;
    player.seek(t);
    _seekAccT?.cancel();
    setState(() {
      _seekAcc = (_seekAcc == 0 || (_seekAcc > 0) != (dir > 0))
          ? dir * step
          : _seekAcc + dir * step;
    });
    _seekAccT = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _seekAcc = 0);
    });
    _armHudAutoHide();
  }

  late final bool Function(KeyEvent) _tvKey = (e) {
    if (!UiX.tv || !mounted) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    if (e is KeyUpEvent) {
      _rep = 0;
      return false;
    }
    final k = e.logicalKey;
    final isRep = e is KeyRepeatEvent;
    if (isRep) {
      _rep++;
    } else {
      _rep = 0;
    }
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.mediaFastForward) {
      _tvSeek(1, _rep);
      return true;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.mediaRewind) {
      _tvSeek(-1, _rep);
      return true;
    }
    if (isRep) return true;
    if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter || k == LogicalKeyboardKey.mediaPlayPause) {
      if (nextIn != null) { goNext(); return true; }
      if (!live && introShow) { skipIntro(); setState(() => introShow = false); return true; }
      player.playOrPause();
      _armHudAutoHide();
      return true;
    }
    if (k == LogicalKeyboardKey.mediaPlay) { player.play(); _armHudAutoHide(); return true; }
    if (k == LogicalKeyboardKey.mediaPause) { player.pause(); _armHudAutoHide(); return true; }
    if (k == LogicalKeyboardKey.mediaTrackNext && nextItem != null) { goNext(); return true; }
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.contextMenu ||
        k == LogicalKeyboardKey.info) {
      _armHudAutoHide();
      _tvOptions();
      return true;
    }
    if (k == LogicalKeyboardKey.arrowDown) {
      _armHudAutoHide();
      return true;
    }
    return false;
  };

  void _tvOptions({bool focusPic = false}) {
    showModalBottomSheet(
        context: context,
        backgroundColor: TvTheme.p.bgMid,
        builder: (c) => FocusScope(
            autofocus: true,
            child: ListView(shrinkWrap: true, children: [
              ListTile(autofocus: true, leading: const Icon(Icons.speed), title: Text('Hız: ${speed}x'),
                  onTap: () { Navigator.pop(c); speedMenu(); }),
              ListTile(leading: const Icon(Icons.aspect_ratio), title: Text('Görüntü: ${fitNames[fit]}'),
                  onTap: () { Navigator.pop(c); _fitMenu(); }),
              ListTile(leading: const Icon(Icons.subtitles), title: const Text('Ses / Altyazı'),
                  onTap: () { Navigator.pop(c); tracks(); }),
              if (!live)
                ListTile(leading: const Icon(Icons.skip_next), title: Text('+${IntroSvc.fallbackSec(widget.item, widget.seriesTitle)} sn atla'),
                    onTap: () { Navigator.pop(c); skipIntro(); }),
              ListTile(leading: const Icon(Icons.bedtime), title: const Text('Uyku zamanlayıcısı'),
                  onTap: () { Navigator.pop(c); sleepMenu(); }),
            ])));
  }

  bool ready = false, closed = false;

  // FILM_TIVIMATE_FIT_V2
  static const fits = [
    BoxFit.contain, BoxFit.cover, BoxFit.fill,
    BoxFit.contain, BoxFit.contain,
    BoxFit.contain, BoxFit.contain, BoxFit.contain, BoxFit.contain,
  ];
  static const fitNames = [
    'Sığdır', 'Kapla', 'Uzat',
    'Yakınlaştır 1.15x', 'Yakınlaştır 1.33x',
    '4:3', '16:9', '2.35:1', 'Küçült 0.88x',
  ];
  static const _fitModes = [
    'fit', 'cover', 'fill',
    'fit', 'fit',
    'fit', 'fit', 'fit', 'fit',
  ];
  static const _fitZooms = [
    1.0, 1.0, 1.0,
    1.15, 1.33,
    1.0, 1.0, 1.0, 0.88,
  ];
  static const _fitAspects = [
    0.0, 0.0, 0.0,
    0.0, 0.0,
    4.0 / 3.0, 16.0 / 9.0, 2.35, 0.0,
  ];
  static const _mpvZooms = [
    '0', '0', '0',
    '0.2016', '0.4114',
    '0', '0', '0', '-0.1844',
  ];
  static const _mpvAspects = [
    'no', 'no', 'no',
    'no', 'no',
    '4:3', '16:9', '2.35', 'no',
  ];
  int fit = (Store.prefs.getInt('fit') ?? 1)
      .clamp(0, fits.length - 1)
      .toInt();
  int pic = tvPicGet();

  int mobPic = (Store.prefs.getInt('mob_pic') ?? -1).clamp(-1, 3).toInt();

  Future<void> _mobPicApply() async {
    if (player is! Player) return;
    try {
      final dynamic p = player.platform;
      if (p == null) return;
      final List<String> v =
          mobPic < 0 ? const ['0', '0', '0', '0'] : _tvPicVals[mobPic];
      const keys = ['saturation', 'contrast', 'brightness', 'gamma'];
      for (var i = 0; i < keys.length; i++) {
        try {
          await p.setProperty(keys[i], v[i]);
        } catch (_) {}
      }
      try {
        await p.setProperty(
            'glsl-shaders', mobPic == 3 ? await _tvShaderPath() : '');
      } catch (_) {}
    } catch (_) {}
  }

  void nextMobPic() {
    setState(() => mobPic = mobPic >= 3 ? -1 : mobPic + 1);
    Store.prefs.setInt('mob_pic', mobPic);
    _mobPicApply();
    say('Renk: ${mobPic < 0 ? "Orijinal" : tvPicNames[mobPic]}');
  }

  void nextPic() {
    setState(() => pic = (pic + 1) % tvPicNames.length);
    Store.prefs.setInt('tv_pic', pic);
    tvApplyPic(player, pic, live);
  }

  bool get live => widget.item.kind == Kind.live;

  void say(String m) {
    if (!mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _hidePlayerSay();
    _playerSayEntry = OverlayEntry(
      builder: (ctx) => Positioned(
        right: 28,
        bottom: 28,
        child: IgnorePointer(
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xD90E1118),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white24, width: 1),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: TvTheme.p.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Text(
                    m,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_playerSayEntry!);
    _playerSayTimer = Timer(const Duration(seconds: 3), _hidePlayerSay);
  }

  Future<void> _tunePlayerQuality() async {
    if (_emb) {
      if (player is ExoPlayer) return;
      try {
        final dynamic p = player.platform;
        for (final kv in const [
          ['cache', 'yes'],
          ['demuxer-max-bytes', '160MiB'],
          ['demuxer-readahead-secs', '25'],
          ['network-timeout', '20'],
        ]) {
          try {
            await p.setProperty(kv[0], kv[1]);
          } catch (_) {}
        }
      } catch (_) {}
      return;
    }
    try {
      final dynamic p = player.platform;
      if (p != null) {
        final props = UiX.tv
            ? const [
                ['hwdec', 'mediacodec,mediacodec-copy'],
                ['hwdec-codecs', 'h264,hevc,vp9,vp8,av1,mpeg4'],
                ['profile', 'fast'],
                ['scale', 'spline36'],
                ['cscale', 'bilinear'],
                ['dscale', 'mitchell'],
                ['deband', 'no'],
                ['video-sync', 'audio'],
                ['interpolation', 'no'],
                ['cache', 'yes'],
                ['demuxer-max-bytes', '160MiB'],
                ['demuxer-max-back-bytes', '24MiB'],
                ['demuxer-readahead-secs', '25'],
                ['cache-pause-wait', '4'],
                ['framedrop', 'vo'],
                ['network-timeout', '20'],
              ]
            : live
            ? const [
                ['hwdec', 'mediacodec,mediacodec-copy'],
                ['profile', 'fast'],
                ['scale', 'spline36'],
                ['cscale', 'bilinear'],
                ['dscale', 'mitchell'],
                ['deband', 'no'],
                ['interpolation', 'no'],
                ['video-sync', 'audio'],
                ['cache', 'yes'],
                ['demuxer-max-bytes', '64MiB'],
                ['demuxer-readahead-secs', '12'],
                ['framedrop', 'vo'],
                ['network-timeout', '10'],
              ]
            : const [
                ['hwdec', 'auto-safe'],
                ['profile', 'gpu-hq'],
                ['scale', 'spline36'],
                ['cscale', 'spline36'],
                ['dscale', 'catmull_rom'],
                ['deband', 'yes'],
                ['video-sync', 'display-resample'],
                ['interpolation', 'no'],
                ['cache', 'yes'],
                ['demuxer-max-bytes', '96MiB'],
                ['demuxer-readahead-secs', '20'],
                ['network-timeout', '12'],
              ];
        for (final kv in props) {
          try {
            await p.setProperty(kv[0], kv[1]);
          } catch (_) {}
        }
      }
    } catch (_) {}
    if (UiX.tv) {
      if (live) {
        try {
          await (player.platform as dynamic).setProperty('profile', 'fast');
        } catch (_) {}
      }
      await tvApplyPic(player, pic, live);
      _tv4k();
      if (!live) {
        _tvScaleSub?.cancel();
        var scaled = false;
        _tvScaleSub = player.stream.height.listen((h) async {
          if (scaled || closed || !mounted || h == null || h < 1500) return;
          scaled = true;
          for (final kv in const [
            ['scale', 'bilinear'],
            ['cscale', 'bilinear'],
            ['dscale', 'bilinear'],
            ['deband', 'no'],
          ]) {
            try {
              await (player.platform as dynamic).setProperty(kv[0], kv[1]);
            } catch (_) {}
          }
        });
      }
    }
  }

  bool _copyMode = false;
  StreamSubscription? _tvScaleSub, _tv4kSub;

  // TV: 4K yayinlarda (HDR renk solgunlugu) uyumlu cozucu moduna gec.
  // Sadece 4K'da devreye girer, diger kanallara dokunmaz.
  void _tv4k() {
    _tv4kSub?.cancel();
    _tv4kSub = player.stream.height.listen((h) async {
      if (closed || !mounted || h == null) return;
      if (_emb) return;
      final dynamic p = player.platform;
      if (p == null) return;
      try {
        if (h < 1500) {
          if (_copyMode) {
            _copyMode = false;
            await p.setProperty('hwdec', 'mediacodec,mediacodec-copy');
          }
          return;
        }
        if (_copyMode) return;
        var g = '';
        try {
          g = '${await p.getProperty('video-params/gamma')}'.toLowerCase();
        } catch (_) {}
        if (g == 'bt.1886' || g == 'srgb') return;
        _copyMode = true;
        await p.setProperty('hwdec', 'mediacodec-copy');
        await p.setProperty('tone-mapping', 'bt.2390');
        await p.setProperty('hdr-compute-peak', 'no');
        for (final k in const ['gpu-pbo', 'opengl-pbo']) {
          try {
            await p.setProperty(k, 'yes');
          } catch (_) {}
        }
        say('4K uyumlu mod ${g.isEmpty ? "" : "($g)"}');
        Future.delayed(const Duration(seconds: 20), () async {
          if (closed || !mounted) return;
          Future<String> q(String key) async {
            try {
              return '${await p.getProperty(key)}';
            } catch (_) {
              return '?';
            }
          }

          final f = await q('container-fps');
          final d = await q('decoder-frame-drop-count');
          final o = await q('frame-drop-count');
          if (closed || !mounted) return;
          say('4K: $f kare/sn, atlanan: kod $d / goruntu $o');
        });
      } catch (_) {}
    });
  }

  void setSleep(int m) {
    sleepTimer?.cancel();
    if (m == 0) {
      say('Uyku zamanlayıcısı kapalı');
      return;
    }
    sleepTimer = Timer(Duration(minutes: m), () {
      if (!mounted) return;
      player.pause();
      Navigator.pop(context);
    });
    say('$m dakika sonra kapanacak');
  }

  void sleepMenu() => showModalBottomSheet(
      context: context,
      builder: (c) => ListView(shrinkWrap: true, children: [
            const ListTile(title: Text('Uyku zamanlayıcısı')),
            for (final m in [15, 30, 60, 90])
              ListTile(
                  title: Text('$m dakika sonra kapat'),
                  onTap: () {
                    Navigator.pop(c);
                    setSleep(m);
                  }),
            ListTile(
                title: const Text('Kapat'),
                onTap: () {
                  Navigator.pop(c);
                  setSleep(0);
                }),
          ]));

  bool _fitDone = false;
  String get _fitKey {
    if (widget.item.kind == Kind.series &&
        (widget.seriesTitle ?? '').trim().isNotEmpty) {
      final norm = widget.seriesTitle!
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9ğüşıöç]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      if (norm.isNotEmpty) return 'fit_series_$norm';
    }
    return 'fit_item_${widget.item.key}';
  }

  void _sayFit([String? prefix]) {
    final w = player.state.width, h = player.state.height;
    final res = (w != null && h != null && w > 0 && h > 0) ? '  ${w}x$h' : '';
    say('${prefix ?? fitNames[fit]}$res');
  }

  Future<void> _applyFit() async {
    try {
      if (player is! Player) {
        await (player as dynamic).setDisplayMode(
          mode: _fitModes[fit],
          zoomFactor: _fitZooms[fit],
          forcedAspect: _fitAspects[fit],
        );
        return;
      }
      final p = player.platform as dynamic;
      await p.setProperty('panscan', fit == 1 ? '1.0' : '0.0');
      await p.setProperty('keepaspect', fit == 2 ? 'no' : 'yes');
      await p.setProperty('video-zoom', _mpvZooms[fit]);
      await p.setProperty('video-aspect-override', _mpvAspects[fit]);
    } catch (_) {}
  }

  void _setFit(int idx, {bool applyAll = false}) {
    final maxIdx = fits.length - 1;
    setState(() => fit = idx.clamp(0, maxIdx).toInt());
    _applyFit();
    if (applyAll || !UiX.tv) {
      Store.prefs.setInt('fit', fit);
      final keys = Store.prefs
          .getKeys()
          .where((k) => k.startsWith('fit_item_') || k.startsWith('fit_series_'))
          .toList();
      for (final k in keys) {
        Store.prefs.remove(k);
      }
      _sayFit('${fitNames[fit]} (tümüne uygulandı)');
    } else {
      Store.prefs.setInt(_fitKey, fit);
      _sayFit();
    }
  }

  void _fitMenu() { final maxCount = fits.length; showModalBottomSheet( context: context, isScrollControlled: true, backgroundColor: TvTheme.p.bgMid, builder: (c) => SafeArea( child: UiX.tv ? FocusScope(autofocus: true, child: ListView(shrinkWrap: true, children: [ const ListTile(title: Text('Görüntü Modu', style: TextStyle(fontWeight: FontWeight.w700))), for (var i = 0; i < maxCount; i++) ListTile(autofocus: i == fit, leading: Icon(i == fit ? Icons.check_circle : Icons.aspect_ratio, color: i == fit ? TvTheme.p.accent : null), title: Text(fitNames[i]), onTap: () { Navigator.pop(c); _setFit(i); }), const Divider(height: 1), ListTile(leading: const Icon(Icons.done_all), title: Text('Tümüne uygula: ${fitNames[fit]}'), onTap: () { Navigator.pop(c); _setFit(fit, applyAll: true); }), ])) : SingleChildScrollView( padding: const EdgeInsets.fromLTRB(16, 12, 16, 16), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [ const Text('Görüntü Modu', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)), const Text('Seçimin tüm kanallara ve videolara uygulanır', style: TextStyle(color: Colors.white60, fontSize: 12)), const SizedBox(height: 12), Wrap(spacing: 8, runSpacing: 8, children: [ for (var i = 0; i < maxCount; i++) ChoiceChip(label: Text(fitNames[i]), selected: i == fit, showCheckmark: true, selectedColor: TvTheme.p.accent.withAlpha(0x66), labelStyle: TextStyle(color: i == fit ? Colors.white : Colors.white70, fontWeight: i == fit ? FontWeight.w700 : FontWeight.w500), side: BorderSide(color: i == fit ? TvTheme.p.accent : Colors.white24), onSelected: (_) { Navigator.pop(c); _setFit(i, applyAll: true); }), ]), ]), ), ), ); }

  void nextFit() {
    final maxCount = fits.length;
    _setFit((fit + 1) % maxCount);
  }

  void _mobSeek(int sec) {
    if (live) return;
    final dur = player.state.duration;
    var t = player.state.position + Duration(seconds: sec);
    if (t < Duration.zero) t = Duration.zero;
    if (dur > Duration.zero && t > dur) t = dur;
    player.seek(t);
    _armHudAutoHide();
  }

  void persist() {
    final p = player.state.position.inSeconds;
    final total = player.state.duration.inSeconds;
    if (_gone || !ready || live || p <= 0) return;
    Extras.setDuration(widget.item, total);
    Store.setPosition(widget.item, total > 0 && p > total * 0.92 ? 0 : p, total);
    // Bolum bittiyse "devam" listesinde sonraki bolum one gelsin
    final n = nextItem;
    if (total > 0 && p > total * 0.92 && n != null) {
      Store.touch(n);
    }
  }

  bool _trIcerik() {
    final t =
        '${widget.item.name} ${widget.item.title} ${widget.seriesTitle ?? ''}';
    return RegExp(r'[ğĞıİşŞ]|türk|yerli', caseSensitive: false).hasMatch(t);
  }

  Future<bool> _altyaziSor() async {
    if (!mounted || closed) return false;
    final r = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Altyazı indirilsin mi?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Evet')),
                  TextButton(
                      autofocus: true,
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Hayır')),
                ]));
    return r == true;
  }

  Future<void> autoSub([bool force = false]) async {
    try {
      if (!force) {
        if (RegExp('dublaj', caseSensitive: false)
            .hasMatch(widget.item.name)) return;
        await Future.delayed(const Duration(seconds: 4));
        if (closed || !mounted) return;
        if (player.state.tracks.subtitle.length > 2) return;
        if (_trIcerik()) return;
        if (!await _altyaziSor()) return;
      }
      if ((Subs.key ?? '').isEmpty) {
        if (force) say('Önce Subdl anahtarını gir');
        return;
      }
      var t = await Subs.cached(widget.item) ??
          await Subs.fetch(widget.item, widget.seriesTitle);
      if (t == null && (Subs.gkey ?? '').isNotEmpty) {
        say('Türkçe yok, İngilizce çevriliyor...');
        t = await Subs.translated(widget.item, widget.seriesTitle, say);
        say('Çeviri bitti, altyazı açılıyor...');
      }
      if (closed || !mounted) return;
      if (t == null) {
        say('Yok: ${Subs.dbg}');
        return;
      }
      await player.setSubtitleTrack(SubtitleTrack.data(Subs.clean(t)));
      say('Türkçe altyazı yüklendi (${t.length} bayt)');
    } catch (e) {
      say('Altyazı hatası: ${'$e'.split(', uri').first}');
    }
  }

  Future<void> loadSubtitle() async {
    final f = await openFile();
    if (f == null || closed) return;
    final bytes = await f.readAsBytes();
    String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      text = latin1
          .decode(bytes)
          .replaceAll('ð', 'ğ')
          .replaceAll('þ', 'ş')
          .replaceAll('ý', 'ı')
          .replaceAll('Ð', 'Ğ')
          .replaceAll('Þ', 'Ş')
          .replaceAll('Ý', 'İ');
    }
    await player.setSubtitleTrack(SubtitleTrack.data(text));
    say('Altyazı yüklendi');
  }

  @override
  void initState() {
    super.initState();
    try {
      _pipCh.setMethodCallHandler((c) async {
        if (c.method == 'pip' && mounted) {
          setState(() => _inPip = c.arguments == true);
        } else if (c.method == 'pip_close') {
          persist();
          try {
            player.pause();
          } catch (_) {}
        }
      });
      if (!UiX.tv) _pipCh.invokeMethod('arm', true).catchError((_) {});
      if (!UiX.tv) const MethodChannel('emretv/sys').invokeMethod('setKeepOn', true).catchError((_) {});
    } catch (_) {}
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight
    ]);
    HardwareKeyboard.instance.addHandler(_tvKey);
    _hookRoutePop();
    tvReg(player);
    if (UiX.tv) { final savedFit = Store.prefs.getInt(_fitKey); if (savedFit != null) fit = savedFit.clamp(0, fits.length - 1).toInt(); } else { fit = (Store.prefs.getInt('fit') ?? 1).clamp(0, fits.length - 1).toInt(); }
    start();
  }

  Future<void> start() async {
    _loadQ();
    if (live) Store.setLastLive(widget.item);
    final saved = live ? 0 : Store.position(widget.item);
    _resumeSec = saved;
    await _tunePlayerQuality();
    var tvStart = false;
    if ((UiX.tv || player is ExoPlayer) && saved > 10) {
      try {
        await (player.platform as dynamic).setProperty('start', '$saved');
        tvStart = true;
      } catch (_) {}
    }
    if (live) {
      try {
        await (player.platform as dynamic).setProperty('stream-lavf-o',
            'reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,reconnect_delay_max=2');
      } catch (_) {}
    }
    if (closed || !mounted) return;
    await player.open(Media(widget.url));
    if (closed || !mounted) return;
    if (player is! Player) _applyFit();
    if (live) {
      _startLiveDog();
    }
    if (tvStart) {
      say('Kaldığın yerden devam ediliyor');
      Future.delayed(const Duration(seconds: 8), () async {
        if (closed || !mounted) return;
        if (player.state.position.inSeconds < saved - 30) {
          await player.seek(Duration(seconds: saved));
        }
      });
    }
    if (saved > 10 && !tvStart) {
      for (var i = 0; i < 100; i++) {
        if (closed) return;
        if (player.state.duration.inSeconds > saved &&
            player.state.position > Duration.zero) break;
        await Future.delayed(const Duration(milliseconds: 300));
      }
      if (closed || player.state.duration.inSeconds <= saved) return;
      await player.seek(Duration(seconds: saved));
      await Future.delayed(const Duration(seconds: 6));
      if (closed) return;
      if (player.state.position.inSeconds < saved - 30) {
        await player.seek(Duration(seconds: saved));
      }
      say('Kaldığın yerden devam ediliyor');
    }
    if (closed) return;
    if (!live) findIntro();
    if (!live && !widget.openTracks) autoSub();
    if (!live && widget.openTracks) {
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted && !closed) tracks();
      });
    }
    if (!live && saved <= 10) {
      setState(() => introShow = true);
      introTimer = Timer(const Duration(seconds: 12), () {
        if (mounted) setState(() => introShow = false);
      });
    }
    ready = true;
    if (!live) doneSub = player.stream.completed.listen((c) {
      if (c) onDone();
    });
    if (!live) {
      var last = 0;
      sub = player.stream.position.listen((p) {
        final d = player.state.duration.inSeconds;
        final oMs = introInfo?.outroStartMs;
        if (oMs != null && oMs > 30000) {
          if (p.inMilliseconds >= oMs - 1000) onDone();
        } else {
          final lead = IntroSvc.nextLeadSec(widget.item, widget.seriesTitle);
          if (d > lead + 15 && p.inSeconds >= d - lead) onDone();
        }
        if ((p.inSeconds - last).abs() < 5) return;
        last = p.inSeconds;
        persist();
      });
    }
  }

  @override
  void dispose() {
    final h = _handoff;
    _handoff = false;
    if (!h) {
      try { if (!UiX.tv) const MethodChannel('emretv/sys').invokeMethod('setKeepOn', false).catchError((_) {}); } catch (_) {}
    }
    _hudHideTimer?.cancel();
    _dragHideT?.cancel();
    _hidePlayerSay();
    _seekHoldTimer?.cancel();
    _seekAccT?.cancel();
    persist();
    if (!h) {
      try {
        _pipCh.invokeMethod('arm', false).catchError((_) {});
        _pipCh.setMethodCallHandler(null);
      } catch (_) {}
    }
    closed = true;
    sub?.cancel();
    introSub?.cancel();
    _tvScaleSub?.cancel();
    _tv4kSub?.cancel();
    try {
      if (_routeL != null) _routeAnim?.removeStatusListener(_routeL!);
    } catch (_) {}
    HardwareKeyboard.instance.removeHandler(_tvKey);
    _liveDog?.cancel();
    sleepTimer?.cancel();
    nextTimer?.cancel();
    introTimer?.cancel();
    doneSub?.cancel();
    _tapMsgT?.cancel();
    tvUnreg(player);
    player.dispose();
    if (!h) {
      if (!UiX.tv) _sysCh.invokeMethod('setBri', -1.0).catchError((_) {});
      if (UiX.tv) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        SystemChrome.setPreferredOrientations([]);
      } else {
        _restorePortrait();
      }
    }
    super.dispose();
  }

  void tracks() {
    final t = player.state.tracks;
    String label(String id, String? title, String? lang) =>
        id == 'no' ? 'Kapalı' : id == 'auto' ? 'Otomatik' : title ?? lang ?? id;
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.95),
        builder: (c) => ListView(children: [
              ListTile(
                  leading: const Icon(Icons.folder_open),
                  title: const Text('Telefondan altyazı dosyası yükle (.srt)'),
                  onTap: () {
                    Navigator.pop(c);
                    loadSubtitle();
                  }),
              ListTile(
                  leading: const Icon(Icons.auto_awesome),
                  title: const Text('Türkçe altyazıyı otomatik bul'),
                  onTap: () {
                    Navigator.pop(c);
                    autoSub(true);
                  }),
              ListTile(
                  leading: const Icon(Icons.text_fields),
                  title: const Text('Altyazı ayarları (punto, renk)'),
                  onTap: () {
                    Navigator.pop(c);
                    SubStyle.menu(context, UiX.tv, () => setState(() {}));
                  }),
              ListTile(
                  leading: const Icon(Icons.key),
                  title: const Text('Subdl API anahtarı'),
                  onTap: () {
                    Navigator.pop(c);
                    SubStyle.keyDialog(context);
                  }),
              ListTile(
                  leading: const Icon(Icons.translate),
                  title: const Text('Groq API anahtarı (çeviri)'),
                  onTap: () {
                    Navigator.pop(c);
                    SubStyle.keyDialog(context, 'groq_key', 'Groq API anahtarı');
                  }),
              if (t.subtitle.length <= 2)
                const ListTile(subtitle: Text('Bu yayında gömülü altyazı yok')),
              const ListTile(title: Text('SES')),
              for (final a in t.audio)
                ListTile(
                    title: Text(label(a.id, a.title, a.language)),
                    onTap: () {
                      player.setAudioTrack(a);
                      Navigator.pop(c);
                    }),
              const ListTile(title: Text('ALTYAZI')),
              for (final s in t.subtitle)
                ListTile(
                    title: Text(label(s.id, s.title, s.language)),
                    onTap: () {
                      player.setSubtitleTrack(s);
                      Navigator.pop(c);
                    }),
            ]));
  }

  @override
  Widget build(BuildContext context) {
    final bar = MaterialVideoControlsThemeData(
      displaySeekBar: !UiX.mobile,
      seekOnDoubleTap: !live && !UiX.mobile,
      volumeGesture: true,
      brightnessGesture: true,
      seekGesture: !live,
      topButtonBar: [
        MaterialCustomButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(this.context)),
        Expanded(
            child: Text(widget.item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white))),
        MaterialCustomButton(
            icon: const Icon(Icons.bedtime), onPressed: sleepMenu),
        MaterialCustomButton(
            icon: const Icon(Icons.speed), onPressed: speedMenu),
        MaterialCustomButton(
            icon: const Icon(Icons.aspect_ratio), onPressed: nextFit),
        MaterialCustomButton(
            icon: const Icon(Icons.palette), onPressed: nextMobPic),
        MaterialCustomButton(
            icon: const Icon(Icons.subtitles), onPressed: tracks),
      ],
      bottomButtonBar: [
        if (live)
          Text('● CANLI', style: TextStyle(color: TvTheme.p.soft))
        else if (!UiX.mobile)
          const MaterialPositionIndicator(),
      ],
    );

    if (!_fitDone) {
      _fitDone = true;
      Future.microtask(_applyFit);
      if (!UiX.tv) {
        _tv4k();
        _mobPicApply();
        if (live && player is Player) {
          Future.delayed(const Duration(seconds: 20), () async {
            if (closed || !mounted) return;
            if ((player.state.height ?? 0) >= 1500) return;
            try {
              final dynamic pp = player.platform;
              Future<String> q(String key) async {
                try {
                  return '${await pp.getProperty(key)}';
                } catch (_) {
                  return '?';
                }
              }

              final f = await q('container-fps');
              final d = await q('decoder-frame-drop-count');
              final o = await q('frame-drop-count');
              say('Canlı: $f kare/sn, atlanan: kod $d / goruntu $o');
            } catch (_) {}
          });
        }
      }
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: MaterialVideoControlsTheme(
        normal: bar,
        fullscreen: bar,
        child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) {
              if (_mobLocked) return;
              _armHudAutoHide();
              if (UiX.mobile) _tapWatch(e);
            },
            child: Stack(
          children: [
            Positioned.fill(key: const ValueKey('pl_video'), 
              child: player is! Player
                  ? ExoView(
                      player: player,
                      fit: fits[fit],
                      subStyle: SubStyle.cfg(UiX.tv).style)
                  : Video(
                controller: controller,
                fit: fits[fit],
                filterQuality: FilterQuality.medium,
                subtitleViewConfiguration: SubStyle.cfg(UiX.tv),
                controls: (UiX.tv || _inPip) ? NoVideoControls : AdaptiveVideoControls,
              ),
            ), if (!UiX.tv && !_inPip && !_mobLocked && player is! Player) Positioned.fill(key: const ValueKey('pl_drag_det'), child: LayoutBuilder(builder: (ctx, box) => GestureDetector( behavior: HitTestBehavior.translucent, onVerticalDragStart: (d) => _vDragStart(d, box.maxWidth), onVerticalDragUpdate: (d) => _vDragUpdate(d, box.maxHeight), onVerticalDragEnd: (_) => _vDragEnd(), onVerticalDragCancel: _vDragEnd))),
            if (!live && !_logoDone) Positioned.fill(key: const ValueKey('pl_title_logo'),  child: TitleLogoLoading(
                      player: player,
                      title: widget.seriesTitle ?? widget.item.title,
                      series: widget.item.kind == Kind.series,
                      dubbed: RegExp(r'dublaj', caseSensitive: false)
                          .hasMatch(widget.item.name),
                      onBack: () => Navigator.pop(context), onDone: () { if (mounted && !_logoDone) setState(() => _logoDone = true); })),
            Positioned.fill(key: const ValueKey('pl_hud'), 
                child: IgnorePointer(
                    ignoring: !_showControls || _inPip || _mobLocked,
                    child: AnimatedOpacity(
                        opacity: (_showControls && !_inPip && !_mobLocked) ? 1 : 0,
                        duration: const Duration(milliseconds: 300),
                        child: Stack(children: [
                          if (UiX.tv)
                            _TvBar(player: player, live: live, item: widget.item, seriesTitle: widget.seriesTitle, seekAcc: _seekAcc, speed: speed)
                          else ...[
                            if (player is! Player)
                              _MobTopBar(
                                player: player,
                                item: widget.item,
                                seriesTitle: widget.seriesTitle,
                                live: live,
                                onBack: () { _restorePortrait(); Navigator.maybePop(context); },
                                onPip: () {
                                  _pipCh.invokeMethod('enter').catchError((_) {});
                                },
                                onLock: () => setState(() => _mobLocked = true),
                              ),
                            _TvHudOverlay(
                              item: widget.item,
                              player: player,
                              live: live,
                              onToggleFit: _fitMenu,
                              onTracks: tracks,
                              onSleep: sleepMenu,
                              onSpeed: speedMenu,
                              onSkip: skipIntro,
                              onSeekBack: live ? null : () => _mobSeek(-10),
                              onSeekFwd: live ? null : () => _mobSeek(10),
                              speed: speed,
                            ),
                          ],
                        ])))),
            if (!UiX.tv && !_inPip && _mobLocked)
              Positioned(key: const ValueKey('pl_unlock_btn'), 
                top: 0,
                right: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Material(
                      color: Colors.black54,
                      shape: const StadiumBorder(
                        side: BorderSide(color: Colors.white24),
                      ),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () {
                          setState(() => _mobLocked = false);
                          _armHudAutoHide();
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_open_rounded, color: Colors.white, size: 18),
                              SizedBox(width: 6),
                              Text('Kilidi aç',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_tapMsg != null)
              Positioned.fill(key: const ValueKey('pl_tap_msg'), 
                  child: IgnorePointer(
                      child: Align(
                          alignment: _tapRight
                              ? const Alignment(0.7, 0)
                              : const Alignment(-0.7, 0),
                          child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 10),
                              decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(30)),
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                        _tapRight
                                            ? Icons.fast_forward
                                            : Icons.fast_rewind,
                                        color: Colors.white),
                                    const SizedBox(width: 6),
                                    Text(_tapMsg!,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16)),
                                  ]))))),
            if (!live && introShow && nextIn == null)
              Positioned(key: const ValueKey('pl_intro_btn'), 
                  right: 20,
                  bottom: _showControls ? 130 : 28,
                  child: lampBtn(onPressed: () {
                        skipIntro();
                        setState(() => introShow = false);
                      }, label: Text((introInfo != null && introInfo!.hasIntro) ? 'İntroyu atla (OK)' : 'Jeneriği geç (+${IntroSvc.fallbackSec(widget.item, widget.seriesTitle)} sn)'))),
            if (nextIn != null)
              Positioned(key: const ValueKey('pl_next_pill'), 
                  right: 20,
                  bottom: _showControls ? 130 : 28,
                  child: PopScope(
                      canPop: false,
                      onPopInvoked: (did) {
                        if (!did) cancelNext();
                      },
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (!UiX.tv)
                          TextButton(
                              onPressed: cancelNext, child: const Text('İptal')),
                        _nextPill(),
                      ]))),
            if (_dragLabel != null && !_inPip) Positioned.fill(key: const ValueKey('pl_drag_hud'), child: IgnorePointer(child: Align(alignment: const Alignment(0, -0.25), child: Container( width: 170, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white24)), child: Column(mainAxisSize: MainAxisSize.min, children: [ Row(mainAxisAlignment: MainAxisAlignment.center, children: [ Icon(_dragRight ? (_dragVal <= 0.005 ? Icons.volume_off_rounded : Icons.volume_up_rounded) : Icons.brightness_6_rounded, color: Colors.white, size: 20), const SizedBox(width: 8), Text(_dragRight ? 'Ses $_dragLabel' : 'Parlaklık $_dragLabel', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)), ]), const SizedBox(height: 8), ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: _dragVal.clamp(0.0, 1.0), minHeight: 4, backgroundColor: Colors.white24, valueColor: AlwaysStoppedAnimation<Color>(TvTheme.p.accent))), ]))))),
          ],
        ),
      )),
    );
  }
}

class _TvHudOverlay extends StatelessWidget {
  final dynamic player;
  final Item item;
  final bool live;
  final VoidCallback onToggleFit;
  final VoidCallback onTracks;
  final VoidCallback onSleep, onSpeed, onSkip;
  final VoidCallback? onSeekBack, onSeekFwd;
  final double speed;
  const _TvHudOverlay({
    required this.item,
    required this.onSpeed,
    required this.onSkip,
    this.onSeekBack,
    this.onSeekFwd,
    required this.speed,
    required this.player,
    required this.live,
    required this.onToggleFit,
    required this.onTracks,
    required this.onSleep,
  });

  String _fmt(Duration d) {
    final totalSec = d.inSeconds < 0 ? 0 : d.inSeconds;
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 14, right: 14, bottom: 8,
      child: StreamBuilder<bool>(
        stream: player.stream.playing,
        initialData: player.state.playing,
        builder: (context, playSnap) {
          final playing = playSnap.data ?? player.state.playing;
          return StreamBuilder<Duration>(
            stream: player.stream.position,
            initialData: player.state.position,
            builder: (context, posSnap) {
              final pos = posSnap.data ?? player.state.position;
              return StreamBuilder<Duration>(
                stream: player.stream.duration,
                initialData: player.state.duration,
                builder: (context, durSnap) {
                  final dur = durSnap.data ?? player.state.duration;
                  final maxMs = dur.inMilliseconds > 0
                      ? dur.inMilliseconds.toDouble()
                      : 1.0;
                  final curMs = pos.inMilliseconds
                      .clamp(
                        0,
                        dur.inMilliseconds > 0
                            ? dur.inMilliseconds
                            : pos.inMilliseconds,
                      )
                      .toDouble();
                  return SafeArea(
                    top: false,
                    child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [TvTheme.p.hudA, TvTheme.p.hudB]),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TvTheme.p.accent.withAlpha(0x40)),
        boxShadow: [BoxShadow(color: TvTheme.p.accent.withAlpha(0x33), blurRadius: 18)],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!live)
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              activeTrackColor: TvTheme.p.mark,
                              inactiveTrackColor: Colors.white24,
                              thumbColor: Colors.white,
                              thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 6.5),
          overlayColor: TvTheme.p.mark.withAlpha(0x33),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                            ),
                            child: Slider(
                              value: curMs.clamp(0.0, maxMs),
                              max: maxMs,
                              onChanged: (v) => player
                                  .seek(Duration(milliseconds: v.round())),
                            ),
                          ),
                        Row(
                          children: [
                            if (!live && onSeekBack != null)
                              IconButton(
                                tooltip: '10 sn geri',
                                iconSize: 24,
                                color: Colors.white,
                                icon: const Icon(Icons.replay_10_rounded),
                                onPressed: onSeekBack,
                              ),
                            IconButton(
                              tooltip: playing ? 'Duraklat' : 'Oynat',
                              iconSize: 30,
                              color: Colors.white,
                              icon: Icon(playing
                                  ? Icons.pause_circle_filled
                                  : Icons.play_circle_filled),
                              onPressed: () => player.playOrPause(),
                            ),
                            if (!live && onSeekFwd != null)
                              IconButton(
                                tooltip: '10 sn ileri',
                                iconSize: 24,
                                color: Colors.white,
                                icon: const Icon(Icons.forward_10_rounded),
                                onPressed: onSeekFwd,
                              ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Row(
                                children: [
                                  if (live)
                              Text('● CANLI',
                                  style: TextStyle(
                                      color: TvTheme.p.soft,
                                      fontWeight: FontWeight.bold))
                            else
                              Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: _fmt(pos),
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700)),
              TextSpan(
                  text: ' / ${_fmt(dur)}',
                  style: const TextStyle(color: Colors.white54)),
            ]),
            style: const TextStyle(fontSize: 13)),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: StreamBuilder<int?>(
                                        stream: player.stream.height,
                                        initialData: player.state.height,
                                        builder: (_, hsn) => StreamBuilder<double?>(
                                          stream: Extras.playerFpsStream(player),
                                          initialData: Extras.readPlayerFps(player),
                                          builder: (_, fsn) {
                                            final wi = player.state.width is num
                                                ? (player.state.width as num).toInt()
                                                : 0;
                                            final hv = hsn.data ?? player.state.height;
                                            final hi = hv is num ? hv.toInt() : 0;
                                            final rTag = (wi >= 3600 || hi >= 2000)
                                                ? '4K UHD'
                                                : (wi >= 1800 || hi >= 1000)
                                                    ? '1080p FHD'
                                                    : (wi >= 1200 || hi >= 700)
                                                        ? '720p HD'
                                                        : '';
                                            final fv = fsn.data ?? Extras.readPlayerFps(player);
                                            if (fv != null) Extras.saveFps(item, fv);
                                            final fTag = (fv != null && fv >= 10)
                                                ? '${fv.round()} FPS'
                                                : Extras.fpsTag(item, const {});
                                            if (rTag.isEmpty && fTag.isEmpty) {
                                              return const SizedBox.shrink();
                                            }
                                            final label = rTag.isNotEmpty
                                                ? (fTag.isNotEmpty ? '$rTag • $fTag' : rTag)
                                                : fTag;
                                            return Container(
                                              key: const ValueKey('mob_info_pill'),
                                              margin: const EdgeInsets.only(left: 10),
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: const Color(0x2E38BDF8),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: const Color(0x8038BDF8)),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    rTag.isNotEmpty ? Icons.hd_rounded : Icons.speed_rounded,
                                                    size: 13,
                                                    color: const Color(0xFFBAE6FD),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    label,
                                                    style: const TextStyle(
                                                      color: Color(0xFFBAE6FD),
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
              style: TextButton.styleFrom(
                  foregroundColor: TvTheme.p.soft,
                  backgroundColor: TvTheme.p.accent.withAlpha(0x1F),
                  shape: const StadiumBorder(),
                  minimumSize: const Size(46, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 12)),
              onPressed: onSpeed,
                                child: Text('${speed}x')),
                            IconButton(
                              tooltip: 'Uyku zamanlayıcısı',
                              color: Colors.white70,
                              icon: const Icon(Icons.bedtime),
                              onPressed: onSleep,
                            ),
                            IconButton(
                              tooltip: 'Görüntü oranı',
                              color: Colors.white70,
                              icon: const Icon(Icons.aspect_ratio),
                              onPressed: onToggleFit,
                            ),
                            IconButton(
                              tooltip: 'Ses ve altyazı',
                              color: Colors.white70,
                              icon: const Icon(Icons.subtitles),
                              onPressed: onTracks,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}


class _MobTopBar extends StatelessWidget {
  final dynamic player;
  final Item item;
  final String? seriesTitle;
  final bool live;
  final VoidCallback onBack, onPip, onLock;
  const _MobTopBar({
    required this.player,
    required this.item,
    this.seriesTitle,
    required this.live,
    required this.onBack,
    required this.onPip,
    required this.onLock,
  });

  @override
  Widget build(BuildContext context) {
    final title = (seriesTitle != null && seriesTitle!.isNotEmpty)
        ? '$seriesTitle — ${item.name}'
        : item.name;
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xCC000000), Color(0x00000000)],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 12, 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Geri',
                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  onPressed: onBack,
                ),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Ekran kilidi',
                  icon: const Icon(Icons.lock_outline_rounded, color: Colors.white),
                  onPressed: onLock,
                ),
                IconButton(
                  tooltip: 'Küçük pencere',
                  icon: const Icon(Icons.picture_in_picture_alt_rounded, color: Colors.white),
                  onPressed: onPip,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TvBar extends StatelessWidget {
  final dynamic player;
  final bool live;
  final Item item;
  final String? seriesTitle;
  final int seekAcc;
  final double speed;
  const _TvBar(
      {required this.player,
      required this.live,
      required this.item,
      this.seriesTitle,
      required this.seekAcc,
      this.speed = 1.0});

  String _f(Duration d) {
    final t = d.inSeconds < 0 ? 0 : d.inSeconds;
    final h = t ~/ 3600, m = (t % 3600) ~/ 60, sec = t % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
  }

  String _fpsTag() {
    try {
      final f = (player.state as dynamic).fps;
      if (f is num && f > 0) {
        final r = f.round();
        return '${r} FPS';
      }
    } catch (_) {}
    return '';
  }

  Widget _pill(double w, String txt,
          {Color bg = const Color(0x1FFFFFFF),
          Color bd = const Color(0x33FFFFFF),
          Color fg = Colors.white,
          IconData? ic}) =>
      Container(
        padding: EdgeInsets.symmetric(horizontal: 10 * w, vertical: 4 * w),
        decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8 * w),
            border: Border.all(color: bd)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (ic != null) ...[
            Icon(ic, size: 14 * w, color: fg),
            SizedBox(width: 5 * w)
          ],
          Text(txt,
              style: TextStyle(
                  color: fg, fontSize: 13 * w, fontWeight: FontWeight.w700)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width / 1280,
        isSeries = item.kind == Kind.series;
    final st = (seriesTitle ?? '').trim();
    final mainTitle = (st.isNotEmpty && st != item.name.trim())
        ? '$st • ${item.name}'
        : item.name;
    final fps = _fpsTag();
    return IgnorePointer(
        child: Stack(children: [
      Positioned(
          top: 24 * w,
          right: 36 * w,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 14 * w, vertical: 8 * w),
            decoration: BoxDecoration(
                color: TvTheme.p.hudA.withAlpha(0xCC),
                borderRadius: BorderRadius.circular(12 * w),
                border: Border.all(color: const Color(0x33FFFFFF))),
            child: Text('▲ Seçenekler',
                style: TextStyle(
                    color: Colors.white70,
                    fontSize: 15 * w,
                    fontWeight: FontWeight.w600)),
          )),
      if (seekAcc != 0)
        Positioned(
            left: 0,
            right: 0,
            bottom: 168 * w,
            child: Center(
                child: Container(
              padding:
                  EdgeInsets.symmetric(horizontal: 22 * w, vertical: 10 * w),
              decoration: BoxDecoration(
                  color: TvTheme.p.hudA.withAlpha(0xE6),
                  borderRadius: BorderRadius.circular(14 * w),
                  border: Border.all(
                      color: TvTheme.p.accent.withAlpha(0x80), width: 1.5)),
              child: Text('${seekAcc > 0 ? '+' : ''}$seekAcc sn',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 28 * w,
                      fontWeight: FontWeight.w800)),
            ))),
      Positioned(
          left: 36 * w,
          right: 36 * w,
          bottom: 26 * w,
          child: StreamBuilder<Duration>(
            stream: player.stream.position,
            initialData: player.state.position,
            builder: (c, ps) {
              final pos = ps.data ?? Duration.zero;
              return StreamBuilder<Duration>(
                stream: player.stream.duration,
                initialData: player.state.duration,
                builder: (c, ds) {
                  final dur = ds.data ?? Duration.zero,
                      rem = dur > pos ? dur - pos : Duration.zero;
                  final v = dur.inMilliseconds > 0
                      ? (pos.inMilliseconds / dur.inMilliseconds)
                          .clamp(0.0, 1.0)
                      : 0.0;
                  return Container(
                    padding: EdgeInsets.symmetric(
                        horizontal: 20 * w, vertical: 15 * w),
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                            colors: [TvTheme.p.hudA.withAlpha(0xE0), TvTheme.p.hudB.withAlpha(0xF0)]),
                        borderRadius: BorderRadius.circular(18 * w),
                        border: Border.all(
                            color: const Color(0x3DFFFFFF), width: 1.2)),
                    child: Row(children: [
                      Container(
                          width: 4 * w,
                          height: 88 * w,
                          color: TvTheme.p.mark),
                      SizedBox(width: 14 * w),
                      Container(
                          width: 64 * w,
                          height: 92 * w,
                          decoration: BoxDecoration(
                              color: const Color(0x24FFFFFF),
                              borderRadius: BorderRadius.circular(10 * w),
                              border:
                                  Border.all(color: const Color(0x2EFFFFFF))),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(9 * w),
                              child: item.icon.isEmpty
                                  ? Icon(
                                      isSeries
                                          ? Icons.video_library_rounded
                                          : Icons.movie_rounded,
                                      color: Colors.white70,
                                      size: 34 * w)
                                  : Image.network(item.icon,
                                      cacheWidth: 240,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Icon(
                                          isSeries
                                              ? Icons.video_library_rounded
                                              : Icons.movie_rounded,
                                          color: Colors.white70,
                                          size: 34 * w)))),
                      SizedBox(width: 18 * w),
                      Expanded(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(mainTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22 * w,
                                    fontWeight: FontWeight.w800)),
                            SizedBox(height: 8 * w),
                            Wrap(
                                spacing: 8 * w,
                                runSpacing: 6 * w,
                                children: [
                                  _pill(
                                      w,
                                      live
                                          ? 'CANLI'
                                          : (isSeries ? 'DİZİ' : 'FİLM'),
                                      bg: TvTheme.p.accent.withAlpha(0x33),
                                      bd: TvTheme.p.accent.withAlpha(0x80),
                                      fg: TvTheme.p.soft,
                                      ic: live
                                          ? Icons.fiber_manual_record_rounded
                                          : (isSeries
                                              ? Icons.tv_rounded
                                              : Icons.movie_filter_rounded)),
                                  if (item.score > 0)
                                    _pill(w,
                                        '★ ${item.score.toStringAsFixed(1)}',
                                        bg: const Color(0x2EF59E0B),
                                        bd: const Color(0x80F59E0B),
                                        fg: const Color(0xFFFDE68A)),
                                  StreamBuilder<int?>(
                                    stream: player.stream.height,
                                    initialData: player.state.height,
                                    builder: (_, hsn) => StreamBuilder<double?>(
                                      stream: Extras.playerFpsStream(player),
                                      initialData: Extras.readPlayerFps(player),
                                      builder: (_, fsn) {
                                        final wi = player.state.width is num ? (player.state.width as num).toInt() : 0;
                                        final hv = hsn.data ?? player.state.height;
                                        final hi = hv is num ? hv.toInt() : 0;
                                        final rTag = (wi >= 3600 || hi >= 2000)
                                            ? '4K UHD'
                                            : (wi >= 1800 || hi >= 1000)
                                                ? '1080p FHD'
                                                : (wi >= 1200 || hi >= 700)
                                                    ? '720p HD'
                                                    : '';
                                        final fv = fsn.data ?? Extras.readPlayerFps(player);
                                        if (fv != null) Extras.saveFps(item, fv);
                                        final fTag = (fv != null && fv >= 10)
                                            ? '${fv.round()} FPS'
                                            : Extras.fpsTag(item, const {});
                                        if (rTag.isEmpty && fTag.isEmpty) return const SizedBox.shrink();
                                        return _pill(
                                          w,
                                          rTag.isNotEmpty
                                              ? (fTag.isNotEmpty ? '$rTag • $fTag' : rTag)
                                              : fTag,
                                          bg: const Color(0x2E38BDF8),
                                          bd: const Color(0x8038BDF8),
                                          fg: const Color(0xFFBAE6FD),
                                          ic: rTag.isNotEmpty ? Icons.hd_rounded : Icons.speed_rounded,
                                        );
                                      },
                                    ),
                                  ),
                                  if (speed != 1.0)
                                    _pill(w, '${speed}x',
                                        ic: Icons.speed_rounded),
                                ]),
                            if (!live) ...[
                              SizedBox(height: 11 * w),
                              Row(children: [
                                StreamBuilder<bool>(
                                    stream: player.stream.playing,
                                    initialData: player.state.playing,
                                    builder: (c, pl) => Icon(
                                        (pl.data ?? true)
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 24 * w)),
                                SizedBox(width: 8 * w),
                                Text(_f(pos),
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 15 * w,
                                        fontWeight: FontWeight.w700)),
                                SizedBox(width: 10 * w),
                                Expanded(
                                    child: ClipRRect(
                                        borderRadius:
                                            BorderRadius.circular(5 * w),
                                        child: LinearProgressIndicator(
                                            value: v,
                                            minHeight: 7 * w,
                                            backgroundColor: Colors.white24,
                                            valueColor:
                                                AlwaysStoppedAnimation(
                                                    TvTheme.p.mark)))),
                                SizedBox(width: 10 * w),
                                Text('-${_f(rem)} / ${_f(dur)}',
                                    style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 15 * w,
                                        fontWeight: FontWeight.w600)),
                              ]),
                            ],
                          ])),
                      SizedBox(width: 16 * w),
                      Container(
                          width: 1,
                          height: 76 * w,
                          color: const Color(0x2EFFFFFF)),
                      SizedBox(width: 18 * w),
                      _VodClock(scale: w, rem: live ? Duration.zero : rem),
                    ]),
                  );
                },
              );
            },
          )),
    ]));
  }
}

class _VodClock extends StatefulWidget {
  final double scale;
  final Duration rem;
  const _VodClock({required this.scale, required this.rem});
  @override
  State<_VodClock> createState() => _VodClockState();
}

class _VodClockState extends State<_VodClock> {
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
    final end = widget.rem.inSeconds > 10 ? _n.add(widget.rem) : null;
    final endTxt = end != null
        ? 'Bitiş ${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}'
        : '';
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('$hh:$mm',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 30 * s,
                  height: 1.05,
                  fontWeight: FontWeight.w800)),
          SizedBox(height: 4 * s),
          Text('${_n.day} ${_m[_n.month - 1]} ${_d[_n.weekday - 1]}',
              style: TextStyle(
                  color: const Color(0xB8CBD5E1),
                  fontSize: 13 * s,
                  fontWeight: FontWeight.w600)),
          if (endTxt.isNotEmpty) ...[
            SizedBox(height: 3 * s),
            Text(endTxt,
                style: TextStyle(
                    color: const Color(0xFFFDE68A),
                    fontSize: 12.5 * s,
                    fontWeight: FontWeight.w700))
          ],
        ]);
  }
}

// ---------------------------------------------------------------------------
// TV: goruntu modu, canli oynatici ayari, uygulama arka plana gidince durdurma
const tvPicNames = ['Doğal (hafif)', 'Canlı', 'Çok canlı', 'Canlı + keskin'];
// doygunluk, kontrast, parlaklik, gama, olcekleyici
const _tvPicVals = [
  ['6', '3', '0', '0', 'bilinear'],
  ['20', '9', '-1', '0', 'spline36'],
  ['32', '15', '-3', '0', 'spline36'],
  ['20', '9', '-1', '0', 'spline36'],
];

int tvPicGet() => (Store.prefs.getInt('tv_pic') ?? 2).clamp(0, 3).toInt();

Future<void> tvApplyPic(dynamic pl, [int? pic, bool live = false]) async {}

// Canli TV onizleme/tam ekran oynaticisi icin TV ayari
Future<void> tvTuneLive(dynamic pl) async {}

final Set<dynamic> _tvPl = {};
final Set<dynamic> _tvWas = {};
AppLifecycleListener? _tvLife;

void tvReg(dynamic p) {
  if (!UiX.tv) return;
  _tvPl.add(p);
  _tvLife ??= AppLifecycleListener(onStateChange: (s) {
    if (s == AppLifecycleState.hidden || s == AppLifecycleState.paused || s == AppLifecycleState.detached) {
      _tvWas.clear();
      for (final x in _tvPl) {
        try {
          if (x.state.playing) _tvWas.add(x);
          x.pause();
        } catch (_) {}
      }
    } else if (s == AppLifecycleState.resumed) {
      for (final x in _tvWas) {
        try {
          if (_tvPl.contains(x)) x.play();
        } catch (_) {}
      }
      _tvWas.clear();
    }
  });
}

void tvUnreg(dynamic p) {
  _tvPl.remove(p);
  _tvWas.remove(p);
}


// "Canli + keskin" modu icin hafif keskinlestirme golgelendiricisi (mpv)
const _tvSharpGlsl = """//!HOOK LUMA
//!BIND HOOKED
//!DESC tv keskin
vec4 hook() {
    vec4 c = HOOKED_texOff(vec2(0.0, 0.0));
    float n = HOOKED_texOff(vec2(0.0, -1.0)).x + HOOKED_texOff(vec2(0.0, 1.0)).x
            + HOOKED_texOff(vec2(-1.0, 0.0)).x + HOOKED_texOff(vec2(1.0, 0.0)).x;
    c.x = clamp(c.x + 0.6 * (c.x - 0.25 * n), 0.0, 1.0);
    return c;
}
""";

Future<String> _tvShaderPath() async {
  final p = '${Directory.systemTemp.path}/tv_keskin.glsl';
  final f = File(p);
  if (!await f.exists()) await f.writeAsString(_tvSharpGlsl);
  return p;
}

// Sonraki bolum hapi: bordo ic, beyaz isikli cerceve, su gibi dolma
class _NextPill extends StatefulWidget {
  final bool Function() paused;
  const _NextPill({super.key, required this.paused});
  @override
  State<_NextPill> createState() => _NextPillState();
}

class _NextPillState extends State<_NextPill>
    with SingleTickerProviderStateMixin {
  final _v = ValueNotifier<Offset>(Offset.zero); // dx: doluluk, dy: dalga
  Duration _last = Duration.zero;
  late final _t = createTicker((now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    final f = widget.paused() ? _v.value.dx : _v.value.dx + dt / 10;
    _v.value = Offset(f.clamp(0.0, 1.0).toDouble(), _v.value.dy + dt);
  });

  @override
  void initState() {
    super.initState();
    _t.start();
  }

  @override
  void dispose() {
    _t.dispose();
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: Container(
          width: 270,
          height: 50,
          decoration: BoxDecoration(
              color: TvTheme.p.accentDeep,
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(color: TvTheme.p.ring.withAlpha(0x55), blurRadius: 10)
              ]),
          foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: TvTheme.p.ring, width: 2.5)),
          child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: CustomPaint(
                  painter: _WaterPainter(_v),
                  child: const Center(
                      child: Text('▶  Sonraki bölüm',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700)))))));
}

class _WaterPainter extends CustomPainter {
  final ValueNotifier<Offset> v;
  _WaterPainter(this.v) : super(repaint: v);

  @override
  void paint(Canvas canvas, Size size) {
    final x = -12 + (size.width + 24) * v.value.dx;
    void wave(double phase, double shift, Color color) {
      final path = Path()..moveTo(0, 0);
      for (double y = 0; y <= size.height; y += 2) {
        path.lineTo(x + shift + 6 * nm.sin(y / 9 + v.value.dy * 5 + phase), y);
      }
      path
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    wave(2.4, 6, TvTheme.p.waveA);
    wave(0, 0, TvTheme.p.waveB);
  }

  @override
  bool shouldRepaint(_WaterPainter old) => false;
}
