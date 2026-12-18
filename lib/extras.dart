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
  static final _reHdr = RegExp(r'\b(hdr|hdr10|dolby ?vision)\b');
  static final _reDub = RegExp(r'dublaj|\btr ?dub');
  static final Expando<List<String>> _bc = Expando<List<String>>();

  static List<String> badges(Item i) {
    final c = _bc[i];
    if (c != null) return c;
    final n = i.name.toLowerCase();
    return _bc[i] = [
      if (_re4k.hasMatch(n)) '4K',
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
    final d = Store.prefs.getInt('dur_${i.key}') ?? 0;
    final p = Store.position(i);
    if (d <= 0 || p <= 10) return 0;
    return (p / d).clamp(0.0, 1.0).toDouble();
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
