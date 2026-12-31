import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'store.dart';

// TV icin yerel ExoPlayer (Media3) koprusu. media_kit Player arayuzunun
// kullanilan kismini taklit eder; goruntu SurfaceView'e dogrudan basilir.
bool exoOn() => Store.prefs.getBool('tv_exo') ?? true;

class ExoTrack {
  final String id;
  final String? title;
  final String? language;
  final bool data;
  const ExoTrack(this.id, [this.title, this.language]) : data = false;
}

class ExoTracks {
  final List<ExoTrack> audio;
  final List<ExoTrack> subtitle;
  const ExoTracks(this.audio, this.subtitle);
}

class ExoState {
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  bool playing = false;
  bool buffering = false;
  bool completed = false;
  int? width;
  int? height;
  double? fps;
  ExoTracks tracks = const ExoTracks(
      [ExoTrack('auto'), ExoTrack('no')], [ExoTrack('auto'), ExoTrack('no')]);
}

class ExoStreams {
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration>.broadcast();
  final _playing = StreamController<bool>.broadcast();
  final _buffering = StreamController<bool>.broadcast();
  final _completed = StreamController<bool>.broadcast();
  final _width = StreamController<int?>.broadcast();
  final _height = StreamController<int?>.broadcast();
  final _fps = StreamController<double?>.broadcast();
  final _tracks = StreamController<ExoTracks>.broadcast();
  final _error = StreamController<String>.broadcast();
  Stream<Duration> get position => _position.stream;
  Stream<Duration> get duration => _duration.stream;
  Stream<bool> get playing => _playing.stream;
  Stream<bool> get buffering => _buffering.stream;
  Stream<bool> get completed => _completed.stream;
  Stream<int?> get width => _width.stream;
  Stream<int?> get height => _height.stream;
  Stream<double?> get fps => _fps.stream;
  Stream<ExoTracks> get tracks => _tracks.stream;
  Stream<String> get error => _error.stream;
  void close() {
    for (final c in [_position, _duration, _playing, _buffering, _completed, _width, _height, _fps, _tracks, _error]) {
      c.close();
    }
  }
}

class _MetricsProbe with WidgetsBindingObserver {
  bool changed = false;
  Completer<void>? _c;

  @override
  void didChangeMetrics() {
    changed = true;
    final c = _c;
    if (c != null && !c.isCompleted) c.complete();
  }

  Future<void> waitChange(Duration max) {
    if (changed) return Future<void>.value();
    final c = _c = Completer<void>();
    return c.future.timeout(max, onTimeout: () {});
  }
}

class _Cue {
  final int st, en;
  final String t;
  const _Cue(this.st, this.en, this.t);
}

class _ExoPlat {
  final ExoPlayer p;
  _ExoPlat(this.p);
  Future<dynamic> getProperty(String k) async => '';
  Future<void> setProperty(String k, String v) async {
    if (k == 'start') {
      p._startMs = ((double.tryParse(v) ?? 0) * 1000).round();
    } else if (k == 'video-zoom') {
      final vz = double.tryParse(v) ?? 0.0;
      final z = vz == 0.0 ? 1.0 : math.pow(2.0, vz).toDouble();
      await p.setDisplayMode(
        mode: p.fitMode.value,
        zoomFactor: z,
        forcedAspect: p.aspectOverride.value,
      );
    } else if (k == 'stream-lavf-o') {
      await p._call('reconnect', {'v': v});
    }
  }
}

class ExoPlayer {
  static const MethodChannel _ch = MethodChannel('emretv/exo');
  static int _next = 1;
  static final Map<int, ExoPlayer> _all = {};
  static bool _hooked = false;

  final int id = _next++;
  final bool live;
  final ExoState state = ExoState();
  final ExoStreams stream = ExoStreams();
  final ValueNotifier<String> cue = ValueNotifier<String>('');
  final ValueNotifier<Size?> videoSize = ValueNotifier<Size?>(null);
  final ValueNotifier<String> fitMode = ValueNotifier<String>('fit');
  final ValueNotifier<double> zoom = ValueNotifier<double>(1.0);
  final ValueNotifier<double> aspectOverride = ValueNotifier<double>(0.0);
  bool _modeSet = false;
  late final _ExoPlat platform = _ExoPlat(this);

  List<_Cue> _ext = const [];
  String _embCue = '';
  Timer? _extTimer;
  int _startMs = 0;
  bool _disposed = false;

  ExoPlayer({this.live = false}) {
    if (!_hooked) {
      _hooked = true;
      _ch.setMethodCallHandler((call) async {
        if (call.method != 'ev') return null;
        final m = call.arguments;
        if (m is Map) {
          final p = _all[(m['id'] as num?)?.toInt()];
          p?._ev(m);
        }
        return null;
      });
    }
    _all[id] = this;
    _ready = _boot();
  }

  // Native ExoPlayer olusturma (ana is parcacigini tutar) sayfa gecis animasyonu
  // bitene kadar ertelenir. Tum cagrilar _ready'yi bekledigi icin sirasi bozulmaz.
  late final Future<void> _ready;

  Future<void> _boot() async {
    // Yatay donus varsa ilk karenin cizilmesini engellememek icin bekle; yoksa hizli basla.
    final b = WidgetsBinding.instance;
    final probe = _MetricsProbe();
    b.addObserver(probe);
    try {
      await probe.waitChange(const Duration(milliseconds: 300));
      if (probe.changed) {
        await b.endOfFrame;
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    } finally {
      b.removeObserver(probe);
    }
    if (_disposed) return;
    try {
      await _ch.invokeMethod('create', {
        'id': id,
        'live': live,
        'tunnel': Store.prefs.getBool('tv_tunnel') ?? false,
      });
    } catch (_) {}
  }

  Future<void> _call(String m, [Map<String, Object?>? a]) async {
    if (_disposed && m != 'dispose') return;
    await _ready;
    if (_disposed && m != 'dispose') return;
    try {
      await _ch.invokeMethod(m, {'id': id, ...?a});
    } catch (_) {}
  }

  void _add<T>(StreamController<T> c, T v) {
    if (!c.isClosed) c.add(v);
  }

  void _ev(Map m) {
    if (_disposed) return;
    switch (m['k']) {
      case 'pos':
        final p = Duration(milliseconds: (m['p'] as num?)?.toInt() ?? 0);
        final d = Duration(milliseconds: (m['d'] as num?)?.toInt() ?? 0);
        state.position = p;
        _add(stream._position, p);
        if (d != state.duration) {
          state.duration = d;
          _add(stream._duration, d);
        }
        break;
      case 'play':
        state.playing = m['v'] == true;
        _add(stream._playing, state.playing);
        break;
      case 'buf':
        state.buffering = m['v'] == true;
        _add(stream._buffering, state.buffering);
        break;
      case 'end':
        state.completed = true;
        _add(stream._completed, true);
        break;
      case 'size':
        final w = (m['w'] as num?)?.toInt();
        final h = (m['h'] as num?)?.toInt();
        if (w != null && h != null && w > 0 && h > 0) {
          state.width = w;
          state.height = h;
          videoSize.value = Size(w.toDouble(), h.toDouble());
          _add(stream._width, w);
          _add(stream._height, h);
        }
        break;
      case 'fps':
        final f = (m['v'] as num?)?.toDouble();
        if (f != null && f > 0) {
          state.fps = f;
          _add(stream._fps, f);
        }
        break;
      case 'tracks':
        List<ExoTrack> conv(dynamic l) => [
              const ExoTrack('auto'),
              const ExoTrack('no'),
              for (final e in (l as List? ?? const []))
                ExoTrack('${e['id']}', e['title'] as String?, e['lang'] as String?)
            ];
        state.tracks = ExoTracks(conv(m['audio']), conv(m['sub']));
        _add(stream._tracks, state.tracks);
        break;
      case 'cue':
        _embCue = '${m['t'] ?? ''}';
        if (_ext.isEmpty) cue.value = _embCue;
        break;
      case 'err':
        _add(stream._error, '${m['m']}');
        break;
    }
  }

  Future<void> open(dynamic media, {bool play = true}) async {
    final u = media is String ? media : '${(media as dynamic).uri}';
    state.completed = false;
    state.position = Duration.zero;
    state.playing = play;
    _add(stream._completed, false);
    state.fps = null;
    _add(stream._fps, null);
    _embCue = '';
    _ext = const [];
    _extTimer?.cancel();
    _extTimer = null;
    cue.value = '';
    final s = _startMs;
    _startMs = 0;
    await _call('open', {'url': u, 'start': s, 'play': play});
  }

  Future<void> play() => _call('play');
  Future<void> pause() => _call('pause');
  Future<void> playOrPause() => state.playing ? pause() : play();

  Future<void> seek(Duration d) async {
    state.position = d;
    _add(stream._position, d);
    await _call('seek', {'ms': d.inMilliseconds});
  }

  Future<void> stop() {
    state.playing = false;
    _add(stream._playing, false);
    return _call('stop');
  }
  Future<void> setRate(double r) => _call('rate', {'r': r});

  Future<void> setDisplayMode({
    required String mode, // 'fit' | 'cover' | 'fill'
    double zoomFactor = 1.0,
    double forcedAspect = 0.0,
    double? zoom,
    double? aspectOverride,
  }) async {
    final m = (mode == 'cover' || mode == 'fill') ? mode : 'fit';
    final z = (zoom ?? zoomFactor).clamp(0.5, 3.0).toDouble();
    final arRaw = aspectOverride ?? forcedAspect;
    final ar = arRaw > 0 ? arRaw : 0.0;
    _modeSet = true;
    fitMode.value = m;
    this.zoom.value = z;
    this.aspectOverride.value = ar;
    await _call('fit', {'mode': m, 'zoom': z, 'ar': ar});
  }

  Future<void> setAudioTrack(dynamic t) => _call('audio', {'tid': '${t.id}'});

  Future<void> setSubtitleTrack(dynamic t) async {
    if (t.data == true) {
      _ext = _parse('${t.id}');
      await _call('sub', {'tid': 'no'});
      _extTimer?.cancel();
      var lastMs = -1;
      var idx = 0;
      _extTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (_disposed) {
          _extTimer?.cancel();
          return;
        }
        final ms = state.position.inMilliseconds;
        if (ms == lastMs) return;
        final back = ms < lastMs;
        lastMs = ms;
        var s = '';
        if (back || idx >= _ext.length) idx = 0;
        for (var i = idx; i < _ext.length; i++) {
          final c = _ext[i];
          if (ms < c.st) break;
          if (ms < c.en) {
            s = c.t;
            idx = i;
            break;
          }
          idx = i + 1;
        }
        if (cue.value != s) cue.value = s;
      });
    } else {
      _ext = const [];
      _extTimer?.cancel();
      cue.value = '';
      await _call('sub', {'tid': '${t.id}'});
    }
  }

  static List<_Cue> _parse(String s) {
    final out = <_Cue>[];
    final re = RegExp(
        r'(\d+):(\d\d):(\d\d)[,.](\d{1,3})\s*-->\s*(\d+):(\d\d):(\d\d)[,.](\d{1,3})');
    final lines = s.replaceAll('\r', '').split('\n');
    var i = 0;
    while (i < lines.length) {
      final m = re.firstMatch(lines[i]);
      if (m == null) {
        i++;
        continue;
      }
      int ms(int a) =>
          ((int.parse(m[a]!) * 60 + int.parse(m[a + 1]!)) * 60 +
                  int.parse(m[a + 2]!)) *
              1000 +
          int.parse(m[a + 3]!.padRight(3, '0'));
      final st = ms(1), en = ms(5);
      i++;
      final buf = <String>[];
      while (i < lines.length && lines[i].trim().isNotEmpty) {
        buf.add(lines[i]);
        i++;
      }
      final t = buf
          .join('\n')
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .replaceAll(RegExp(r'\{\\[^}]*\}'), '')
          .trim();
      if (t.isNotEmpty) out.add(_Cue(st, en, t));
    }
    out.sort((a, b) => a.st.compareTo(b.st));
    return out;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    final f = _call('dispose');
    _disposed = true;
    _extTimer?.cancel();
    _all.remove(id);
    stream.close();
    await f;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final n in <ChangeNotifier>[
        cue,
        videoSize,
        fitMode,
        zoom,
        aspectOverride,
      ]) {
        n.dispose();
      }
    });
  }
}

// TIVIMATE_FIT_V2
class ExoView extends StatefulWidget {
  final dynamic player;
  final BoxFit fit;
  final TextStyle? subStyle;
  final bool preview;
  const ExoView({
    super.key,
    required this.player,
    this.fit = BoxFit.contain,
    this.subStyle,
    this.preview = false,
  });

  @override
  State<ExoView> createState() => _ExoViewState();
}

class _ExoViewState extends State<ExoView> {
  // PlatformView sayfa gecis animasyonu bitene kadar olusturulmaz; boylece ag/kodek
  // islemleri ile hybrid-composition maliyeti animasyonu dondurmaz.
  Widget? _pv;
  bool _armed = false;
  Timer? _fallback;
  Animation<double>? _anim;

  String _fitModeOf(BoxFit f) => f == BoxFit.cover
      ? 'cover'
      : f == BoxFit.fill
          ? 'fill'
          : 'fit';

  Widget _buildSurface(ExoPlayer p) => PlatformViewLink(
        viewType: 'emretv/exoview',
        surfaceFactory: (context, controller) => AndroidViewSurface(
          controller: controller as AndroidViewController,
          gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
          hitTestBehavior: PlatformViewHitTestBehavior.transparent,
        ),
        onCreatePlatformView: (params) {
          return PlatformViewsService.initExpensiveAndroidView(
            id: params.id,
            viewType: 'emretv/exoview',
            layoutDirection: TextDirection.ltr,
            creationParams: <String, Object?>{
              'id': p.id,
              'preview': widget.preview,
            },
            creationParamsCodec: const StandardMessageCodec(),
            onFocus: () => params.onFocusChanged(true),
          )
            ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
            ..create();
        },
      );

  @override
  void initState() {
    super.initState();
    final p = widget.player as ExoPlayer;
    if (!widget.preview && !p._modeSet && widget.fit != BoxFit.contain) {
      p.setDisplayMode(mode: _fitModeOf(widget.fit));
    }
  }

  bool _animDone = false;
  bool _readyDone = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_armed) return;
    _armed = true;
    // PlatformView, hem sayfa gecisi/donusu bitince hem de native Exo hazir olunca kurulur.
    (widget.player as ExoPlayer)._ready.then((_) {
      _readyDone = true;
      _tryMount();
    });
    final anim = ModalRoute.of(context)?.animation;
    if (anim == null || anim.status == AnimationStatus.completed) {
      _animDone = true;
    } else {
      _anim = anim;
      anim.addStatusListener(_onAnim);
    }
    _fallback = Timer(const Duration(milliseconds: 2000), () {
      _animDone = true;
      _readyDone = true;
      _tryMount();
    });
  }

  void _onAnim(AnimationStatus s) {
    if (s == AnimationStatus.completed) {
      _animDone = true;
      _tryMount();
    }
  }

  void _tryMount() {
    if (!_animDone || !_readyDone) return;
    _fallback?.cancel();
    _fallback = null;
    _anim?.removeStatusListener(_onAnim);
    _anim = null;
    if (!mounted || _pv != null) return;
    setState(() => _pv = _buildSurface(widget.player as ExoPlayer));
  }

  @override
  void dispose() {
    _fallback?.cancel();
    _anim?.removeStatusListener(_onAnim);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ExoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final p = widget.player as ExoPlayer;
    if (_pv != null &&
        (oldWidget.player != widget.player || oldWidget.preview != widget.preview)) {
      _pv = _buildSurface(p);
    }
    if (!widget.preview && !p._modeSet && oldWidget.fit != widget.fit) {
      p.setDisplayMode(mode: _fitModeOf(widget.fit));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player as ExoPlayer;
    return Stack(fit: StackFit.expand, children: [
      const ColoredBox(color: Colors.black),
      _pv ?? const SizedBox.shrink(),
      Positioned(
        left: 24,
        right: 24,
        bottom: 36,
        child: IgnorePointer(
          child: ValueListenableBuilder<String>(
            valueListenable: p.cue,
            builder: (c, t, _) => t.isEmpty
                ? const SizedBox.shrink()
                : Text(
                    t,
                    textAlign: TextAlign.center,
                    style: widget.subStyle ??
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 40,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          backgroundColor: Color(0x99000000),
                        ),
                  ),
          ),
        ),
      ),
    ]);
  }
}
