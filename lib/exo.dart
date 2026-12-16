import 'dart:async';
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
  final _tracks = StreamController<ExoTracks>.broadcast();
  final _error = StreamController<String>.broadcast();
  Stream<Duration> get position => _position.stream;
  Stream<Duration> get duration => _duration.stream;
  Stream<bool> get playing => _playing.stream;
  Stream<bool> get buffering => _buffering.stream;
  Stream<bool> get completed => _completed.stream;
  Stream<int?> get width => _width.stream;
  Stream<int?> get height => _height.stream;
  Stream<ExoTracks> get tracks => _tracks.stream;
  Stream<String> get error => _error.stream;
  void close() {
    for (final c in [_position, _duration, _playing, _buffering, _completed, _width, _height, _tracks, _error]) {
      c.close();
    }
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
    if (k == 'start') p._startMs = ((double.tryParse(v) ?? 0) * 1000).round();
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
    _call('create', {
      'live': live,
      'tunnel': Store.prefs.getBool('tv_tunnel') ?? false,
    });
  }

  Future<void> _call(String m, [Map<String, Object?>? a]) async {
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
          _add(stream._width, w);
          _add(stream._height, h);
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
    state.playing = true;
    _add(stream._completed, false);
    _embCue = '';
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

  Future<void> setRate(double r) => _call('rate', {'r': r});

  Future<void> setAudioTrack(dynamic t) => _call('audio', {'tid': '${t.id}'});

  Future<void> setSubtitleTrack(dynamic t) async {
    if (t.data == true) {
      _ext = _parse('${t.id}');
      await _call('sub', {'tid': 'no'});
      _extTimer?.cancel();
      _extTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        final ms = state.position.inMilliseconds;
        var s = '';
        for (final c in _ext) {
          if (ms >= c.st && ms < c.en) {
            s = c.t;
            break;
          }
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
  }
}

class ExoView extends StatelessWidget {
  final dynamic player;
  final BoxFit fit;
  final TextStyle? subStyle;
  final double zoom;
  final EdgeInsetsGeometry subPadding;
  const ExoView({super.key, required this.player, this.fit = BoxFit.contain, this.subStyle, this.zoom = 1.0, this.subPadding = const EdgeInsets.fromLTRB(24, 0, 24, 36)});

  Widget _surface(ExoPlayer p) => PlatformViewLink(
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
            creationParams: <String, Object?>{'id': p.id},
            creationParamsCodec: const StandardMessageCodec(),
            onFocus: () => params.onFocusChanged(true),
          )
            ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
            ..create();
        },
      );

  @override
  Widget build(BuildContext context) {
    final p = player as ExoPlayer;
    return Stack(fit: StackFit.expand, children: [
      const ColoredBox(color: Colors.black),
      StreamBuilder<int?>(
        stream: p.stream.height,
        initialData: p.state.height,
        builder: (c, _) => LayoutBuilder(builder: (c, cons) {
          final cw = cons.maxWidth, ch = cons.maxHeight;
          var vw = cw, vh = ch;
          final w = p.state.width, h = p.state.height;
          if (w != null && h != null && w > 0 && h > 0 && fit != BoxFit.fill) {
            final ar = w / h;
            final wide = cw / ch > ar;
            if (fit == BoxFit.cover) {
              vw = wide ? cw : ch * ar;
              vh = wide ? cw / ar : ch;
            } else {
              vw = wide ? ch * ar : cw;
              vh = wide ? ch : cw / ar;
            }
          }
          final surf = zoom > 1.001 ? Transform.scale(scale: zoom, child: _surface(p)) : _surface(p);
          return ClipRect(child: OverflowBox(maxWidth: vw, maxHeight: vh, child: SizedBox(width: vw, height: vh, child: surf)));
        }),
      ),
      Positioned.fill(
        child: Padding(
          padding: subPadding,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: IgnorePointer(
          child: ValueListenableBuilder<String>(
            valueListenable: p.cue,
            builder: (c, t, _) => t.isEmpty
                ? const SizedBox.shrink()
                : Text(t,
                    textAlign: TextAlign.center,
                    style: subStyle ??
                        const TextStyle(
                            color: Colors.white,
                            fontSize: 40,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                            backgroundColor: Color(0x99000000))),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
