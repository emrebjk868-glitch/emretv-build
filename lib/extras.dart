import 'package:flutter/material.dart';
import 'api.dart';
import 'store.dart';
import 'tv_theme.dart';
export 'ui_extra.dart';
export 'ui_extra2.dart';

class Refresh {
  static final tick = ValueNotifier<int>(0);
}

class Extras {
  static final _re4k = RegExp(r'\b(4k|uhd|2160p?)\b');
  static final _reFhd = RegExp(r'\b(fhd|1080p?|full\s*hd)\b');
  static final _reHd = RegExp(r'\b(hd|720p?)\b');
  static final _reHdr = RegExp(r'\b(hdr|hdr10|dolby ?vision)\b');
  static final _reDub = RegExp(r'dublaj|\btr ?dub');
  static final Expando<List<String>> _bc = Expando<List<String>>();

  static List<String> badges(Item i) {
    final c = _bc[i];
    if (c != null) return c;
    final n = i.name.toLowerCase();
    final is4k = _re4k.hasMatch(n);
    final isFhd = !is4k && _reFhd.hasMatch(n);
    final isHd = !is4k && !isFhd && _reHd.hasMatch(n);
    return _bc[i] = [
      if (is4k) '4K',
      if (isFhd) 'FHD',
      if (isHd) 'HD',
      if (_reHdr.hasMatch(n)) 'HDR',
      if (_reDub.hasMatch(n)) 'DUBLAJ',
    ];
  }

  static final RegExp _reYear = RegExp(r'\b(19|20)\d{2}\b');
  static final Expando<int> _yc = Expando<int>();
  static int year(Item i) => _yc[i] ??= _year0(i);
  static int _year0(Item i) {
    final m = _reYear.firstMatch(i.name);
    return m == null ? 0 : int.parse(m.group(0)!);
  }

  static void setDuration(Item i, int sec) {
    if (sec > 0) Store.prefs.setInt('dur_${i.key}', sec);
  }

  static double progress(Item i) {
    var d = Store.prefs.getInt('dur_${i.key}') ?? 0;
    if (d <= 0) d = Store.duration(i);
    final p = Store.position(i);
    if (d <= 0 || p <= 10) return 0;
    return (p / d).clamp(0.0, 1.0).toDouble();
  }

  static final ValueNotifier<int> fpsTick = ValueNotifier<int>(0);

  static String _fmtFps(double v) =>
      (v >= 10 && v <= 125) ? '${v.round()} FPS' : '';

  static double? _parseFpsMap(Map<String, String> m) {
    final srcs = [
      m['avg_frame_rate'] ?? '',
      m['r_frame_rate'] ?? '',
      m['fps'] ?? '',
      m['frame_rate'] ?? '',
      m['video'] ?? '',
      m['video_info'] ?? '',
    ];
    final reRate = RegExp(
      r'''(?:avg_frame_rate|r_frame_rate)["']?\s*[:=]\s*["']?(\d+(?:\.\d+)?)(?:\s*/\s*(\d+(?:\.\d+)?))?''',
      caseSensitive: false,
    );
    final rePlain = RegExp(
      r'''(?:\bfps\b|frame_rate)["']?\s*[:=]\s*["']?(\d+(?:\.\d+)?)''',
      caseSensitive: false,
    );
    for (final raw in srcs) {
      if (raw.isEmpty) continue;
      final df = RegExp(r'^(\d+(?:\.\d+)?)\s*/\s*(\d+(?:\.\d+)?)$').firstMatch(raw.trim());
      if (df != null) {
        final nv = double.tryParse(df.group(1)!) ?? 0;
        final dv = double.tryParse(df.group(2)!) ?? 0;
        if (dv > 0) {
          final v = nv / dv;
          if (v >= 10 && v <= 125) return v;
        }
      }
      final dn = double.tryParse(raw.trim());
      if (dn != null && dn >= 10 && dn <= 125) return dn;
      for (final mt in reRate.allMatches(raw)) {
        final nv = double.tryParse(mt.group(1)!) ?? 0;
        final ds = mt.group(2);
        final dv = ds == null ? 1.0 : (double.tryParse(ds) ?? 0);
        if (dv > 0) {
          final v = nv / dv;
          if (v >= 10 && v <= 125) return v;
        }
      }
      for (final mt in rePlain.allMatches(raw)) {
        final v = double.tryParse(mt.group(1)!) ?? 0;
        if (v >= 10 && v <= 125) return v;
      }
    }
    return null;
  }

  static final RegExp _reFpsName = RegExp(
    r'\b(23\.976|24|25|29\.97|30|48|50|59\.94|60|120)\s*fps\b',
    caseSensitive: false,
  );

  static void saveFps(Item i, double? fps) {
    if (fps == null || fps < 10 || fps > 125) return;
    final r = fps.round();
    final key = 'fps_${i.key}';
    if (Store.prefs.getInt(key) == r) return;
    Store.prefs.setInt(key, r);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      fpsTick.value++;
    });
  }

  static String fpsTag(Item i, [Map<String, String> m = const {}]) {
    final saved = Store.prefs.getInt('fps_${i.key}') ?? 0;
    if (saved >= 10 && saved <= 125) return '$saved FPS';
    final fromMap = _parseFpsMap(m);
    if (fromMap != null) return _fmtFps(fromMap);
    final hay = '${i.name} ${i.title} ${m['name'] ?? ''}';
    final mt = _reFpsName.firstMatch(hay);
    if (mt != null) {
      final v = double.tryParse(mt.group(1)!) ?? 0;
      if (v >= 10 && v <= 125) return _fmtFps(v);
    }
    return '';
  }

  static double? readPlayerFps(dynamic player) {
    try {
      final f = (player.state as dynamic).fps;
      if (f is num && f >= 10 && f <= 125) return f.toDouble();
    } catch (_) {}
    return null;
  }

  static Stream<double?> playerFpsStream(dynamic player) {
    try {
      final s = (player.stream as dynamic).fps;
      if (s is Stream<double?>) return s;
    } catch (_) {}
    return const Stream<double?>.empty();
  }

  static Widget overlay(Item i) {
    final b = badges(i);
    final pr = progress(i);
    return Stack(children: [
      if (b.isNotEmpty)
        Positioned(
            bottom: pr > 0 ? 8 : 6,
            left: 6,
            child: Row(children: [
              for (final t in b)
                Container(
                    margin: const EdgeInsets.only(right: 3),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(4)),
                    child: Text(t,
                        style: const TextStyle(
                            fontSize: 9, fontWeight: FontWeight.w800)))
            ])),
      if (pr > 0)
        Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: LinearProgressIndicator(
                value: pr,
                minHeight: 4,
                backgroundColor: Colors.black54,
                color: TvTheme.p.mark)),
    ]);
  }

  static List<String> queries() => Store.prefs.getStringList('recent_q') ?? [];
  static void addQuery(String q) {
    q = q.trim();
    if (q.length < 2) return;
    final l = queries()..remove(q);
    l.insert(0, q);
    Store.prefs.setStringList('recent_q', l.take(10).toList());
  }

  static Widget recentBox(void Function(String) pick, VoidCallback cleared) {
    final l = queries();
    if (l.isEmpty) return const Center(child: Text('En az 2 harf yaz'));
    return ListView(padding: const EdgeInsets.all(12), children: [
      Row(children: [
        const Expanded(
            child: Text('Son aramalar',
                style: TextStyle(fontWeight: FontWeight.w700))),
        TextButton(
            onPressed: () {
              Store.prefs.remove('recent_q');
              cleared();
            },
            child: const Text('Temizle'))
      ]),
      Wrap(spacing: 8, children: [
        for (final s in l)
          ActionChip(avatar: const Icon(Icons.history, size: 16), label: Text(s), onPressed: () => pick(s))
      ])
    ]);
  }
}
