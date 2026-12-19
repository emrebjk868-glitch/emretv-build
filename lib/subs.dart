import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit_video/media_kit_video.dart';
import 'api.dart';
import 'store.dart';
import 'tmdb.dart';
import 'intro.dart';

class Subs {

  static String dbg = '';
  static String? get gkey {
    final s = (Store.prefs.getString('groq_key') ?? '').trim();
    if (s.isNotEmpty) return s;
    const e = String.fromEnvironment('GROQ_KEY');
    final et = e.trim();
    return et.isNotEmpty ? et : null;
  }

  static final Map<String, Future<String?>> _run = {};

  static Future<Map<int, String>?> _chat(
      Map<int, String> part, void Function(String) say) async {
    final body = jsonEncode({
      'model': Store.prefs.getString('groq_model') ?? 'openai/gpt-oss-120b',
      'temperature': 0.2,
      'reasoning_effort': 'low',
      'include_reasoning': false,
      'response_format': {'type': 'json_object'},
      'messages': [
        {
          'role': 'system',
          'content': 'Dizi altyazısını İngilizceden doğal, akıcı Türkçeye çevir. '
              'Özel isimleri çevirme. Yalnız JSON döndür: aynı anahtarlar, değerler Türkçe.'
        },
        {
          'role': 'user',
          'content': jsonEncode(part.map((k, v) => MapEntry('$k', v)))
        }
      ]
    });
    var bad = 0, wait = 0;
    while (bad < 6 && wait < 30) {
      try {
        final r = await http
            .post(Uri.https('api.groq.com', '/openai/v1/chat/completions'),
                headers: {
                  'Authorization': 'Bearer $gkey',
                  'Content-Type': 'application/json'
                },
                body: body)
            .timeout(const Duration(seconds: 90));
        final j = jsonDecode(utf8.decode(r.bodyBytes));
        if (r.statusCode == 429) {
          wait++;
          dbg = 'Groq 429: ${j['error']?['message']}';
          final s = double.tryParse(r.headers['retry-after'] ?? '') ?? 20;
          if (s > 120) return null;
          say('Groq sınırı, ${s.ceil()} sn bekleniyor...');
          await Future.delayed(Duration(seconds: s.ceil() + 1));
          continue;
        }
        if (r.statusCode != 200) {
          dbg = 'Groq ${r.statusCode}: ${j['error']?['message']}';
          if (r.statusCode == 401 || r.statusCode == 403) return null;
          bad++;
          continue;
        }
        final m = jsonDecode(j['choices'][0]['message']['content'] as String) as Map;
        final got = {
          for (final k in part.keys)
            if (m['$k'] != null) k: '${m['$k']}'
        };
        if (got.isNotEmpty) return got;
        dbg = 'Groq eksik satir';
        bad++;
      } catch (e) {
        dbg = 'Groq: baglanti koptu';
        bad++;
        await Future.delayed(Duration(seconds: 3 * bad));
      }
    }
    return null;
  }

  static Future<String?> translated(
          Item it, String? series, void Function(String) say) =>
      _run[it.key] ??=
          _translate(it, series, say).whenComplete(() {
        _run.remove(it.key);
      });

  static Future<String?> _translate(
      Item it, String? series, void Function(String) say) async {
    final dir = Subs.dir;
    final f = File('${dir.path}/${it.key}_trgem.srt');
    if (await f.exists()) return decode(await f.readAsBytes());
    final en0 = await fetch(it, series, 'EN');
    if (en0 == null) return null;
    final en = clean(en0);
    final times = <String>[], texts = <String>[];
    for (final b in en.replaceAll('\r', '').trim().split(RegExp(r'\n\s*\n'))) {
      final ls = b.split('\n');
      final ti = ls.indexWhere((x) => x.contains('-->'));
      if (ti < 0) continue;
      times.add(ls[ti]);
      texts.add(ls.sublist(ti + 1).join('\n'));
    }
    if (texts.isEmpty) return null;
    await dir.create(recursive: true);
    final pf = File('${dir.path}/${it.key}_part2.json');
    final done = <int, String>{};
    try {
      (jsonDecode(await pf.readAsString()) as Map)
          .forEach((k, v) => done[int.parse('$k')] = '$v');
    } catch (_) {}
    const n = 30;
    var koptu = false;
    for (var s = 0; s < texts.length && !koptu; s += n) {
      for (var tur = 0; tur < 3; tur++) {
        final part = {
          for (var i = s; i < math.min(s + n, texts.length); i++)
            if (!done.containsKey(i)) i: texts[i]
        };
        if (part.isEmpty) break;
        final tr = await _chat(part, say);
        if (tr == null) {
          koptu = true;
          break;
        }
        done.addAll(tr);
        await pf.writeAsString(
            jsonEncode(done.map((k, v) => MapEntry('$k', v))));
        say('Çeviri %${done.length * 100 ~/ texts.length} (${done.length}/${texts.length})');
      }
    }
    if (done.isEmpty) return null;
    if (done.length < texts.length) say('Çeviri yarım, ${texts.length - done.length} satır kaldı: $dbg');
    final sb = StringBuffer();
    for (var i = 0; i < texts.length; i++) {
      sb.write('${i + 1}\n${times[i]}\n${done[i] ?? texts[i]}\n\n');
    }
    if (done.length == texts.length) await f.writeAsString(sb.toString());
    return sb.toString();
  }

  static String clean(String srt) {
    final out = StringBuffer();
    var n = 0;
    for (final b in srt.replaceAll('\r', '').trim().split(RegExp(r'\n\s*\n'))) {
      final ls = b.split('\n');
      final ti = ls.indexWhere((x) => x.contains('-->'));
      if (ti < 0) continue;
      final tx = ls
          .sublist(ti + 1)
          .map((l) => l
              .replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)|[♪♫][^\n]*'), '')
              .trim())
          .where((l) => l.isNotEmpty && l != '-' && l != '–')
          .toList();
      if (tx.isEmpty) continue;
      n++;
      out.write('$n\n${ls[ti]}\n${tx.join('\n')}\n\n');
    }
    return out.toString();
  }

  static Directory get dir {
    final fl = Directory('${Directory.systemTemp.parent.path}/files');
    return Directory(
        '${fl.existsSync() ? fl.path : Directory.systemTemp.path}/emretv_subs');
  }

  static Future<String?> cached(Item it) async {
    final f = File('${dir.path}/${it.key}_trgem.srt');
    return await f.exists() ? decode(await f.readAsBytes()) : null;
  }

  static String? get key => Store.prefs.getString('subdl_key');

  static String decode(List<int> b) {
    try {
      return utf8.decode(b);
    } on FormatException {
      return latin1.decode(b).replaceAll('ð', 'ğ').replaceAll('þ', 'ş').replaceAll('ý', 'ı').replaceAll('Ð', 'Ğ').replaceAll('Þ', 'Ş').replaceAll('Ý', 'İ');
    }
  }

  static List<int>? unzip(List<int> z, int? ep) {
    final d = Uint8List.fromList(z);
    final bd = ByteData.sublistView(d);
    int u16(int o) => bd.getUint16(o, Endian.little);
    int u32(int o) => bd.getUint32(o, Endian.little);
    var e = d.length - 22;
    while (e >= 0 && u32(e) != 0x06054b50) e--;
    if (e < 0) return null;
    var p = u32(e + 16);
    final found = <String, List<int>>{};
    for (var i = 0; i < u16(e + 10); i++) {
      final nl = u16(p + 28), xl = u16(p + 30), cl = u16(p + 32);
      final name = latin1.decode(d.sublist(p + 46, p + 46 + nl)).toLowerCase();
      final m = u16(p + 10), cs = u32(p + 20), lo = u32(p + 42);
      p += 46 + nl + xl + cl;
      if (!name.endsWith('.srt')) continue;
      final s = lo + 30 + u16(lo + 26) + u16(lo + 28);
      final raw = d.sublist(s, s + cs);
      found[name] = m == 0 ? raw : ZLibCodec(raw: true).decode(raw);
    }
    if (found.isEmpty) return null;
    if (found.length == 1 || ep == null) return found.values.first;
    final re = RegExp('[ex]0*$ep(?!\\d)');
    for (final k in found.keys) {
      if (re.hasMatch(k)) return found[k];
    }
    return null;
  }

  static Future<String?> fetch(Item it, String? series, [String lang = 'TR']) async {
    final k = key;
    if (k == null || k.isEmpty) return null;
    final dir = Subs.dir;
    final f = File('${dir.path}/${it.key}${lang == 'TR' ? '' : '_$lang'}.srt');
    if (await f.exists()) return decode(await f.readAsBytes());
    final p = IntroSvc.parse(it, series);
    final tv = it.kind == Kind.series;
    if (tv && p == null) {
      dbg = 'adda SxxExx yok';
      return null;
    }
    final tk0 = await Store.tmdbKey();
    final tk = (tk0 == null || tk0.isEmpty)
        ? const String.fromEnvironment('TMDB_KEY')
        : tk0;
    final noTmdb = tk.isEmpty;
    final nm = (p?.show ?? it.title)
        .replaceAll(RegExp(r'\s*[\[\(][^\]\)]*[\]\)]'), '')
        .trim();
    dynamic r;
    for (var i = 0; !noTmdb && i < 3 && r == null; i++) {
      try {
        r = await Tmdb(tk!).search(nm);
      } catch (_) {
        await Future.delayed(const Duration(seconds: 2));
      }
    }
    if (!noTmdb && r == null) { dbg = 'TMDB baglanti hatasi';
      return null;
    }
    final c = noTmdb ? [] : r.where((e) => e.tv == tv).toList(); if (!noTmdb && c.isEmpty) {
      dbg = 'TMDB bulunamadi: ${p?.show ?? it.title}';
      return null;
    }
    final q = {
      'api_key': k,
      if (noTmdb) 'film_name': nm else 'tmdb_id': '${c.first.id}',
      'languages': lang,
      'type': tv ? 'tv' : 'movie',
      'subs_per_page': '10',
      if (tv) 'season_number': '${p!.s}',
      if (tv) 'episode_number': '${p!.e}',
    };
    final u = Uri.https('api.subdl.com', '/api/v1/subtitles', q);
    final h = await http.get(u).timeout(const Duration(seconds: 10));
    final j = jsonDecode(utf8.decode(h.bodyBytes));
    final l = (j['subtitles'] as List?) ?? [];
    dbg = 'Subdl ${h.statusCode}: ${l.length} sonuc ${j['error'] ?? ''} tmdb ${noTmdb ? '-' : c.first.id}';
    for (final s in l.take(4)) {
      try {
        final path = s['url'] as String?;
        if (path == null) continue;
        final rr = await http.get(Uri.parse('https://dl.subdl.com$path')).timeout(const Duration(seconds: 20));
        if (rr.statusCode != 200) continue;
        List<int>? b = rr.bodyBytes;
        if (b.length > 2 && b[0] == 0x50 && b[1] == 0x4b) b = unzip(b, p?.e);
        if (b == null) continue;
        await dir.create(recursive: true);
        await f.writeAsBytes(b);
        return decode(b);
      } catch (e) {
        dbg = 'indirme: $e';
      }
    }
    return null;
  }
}

class SubStyle {
  static const List<Color> cols = [Colors.white, Colors.yellow, Colors.cyanAccent];
  static const List<Color> bgs = [Colors.transparent, Color(0x99000000), Colors.black];
  static int _i(String k, int d) => Store.prefs.getInt(k) ?? d;
  static double _d(String k, double d) => Store.prefs.getDouble(k) ?? d;

  static SubtitleViewConfiguration cfg(bool tv) => SubtitleViewConfiguration(
        style: TextStyle(
          fontSize: _d('sub_size', tv ? 44 : 26),
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: cols[_i('sub_col', 0)],
          backgroundColor: bgs[_i('sub_bg', 1)],
          shadows: _i('sub_sh', 1) == 1
              ? const [Shadow(blurRadius: 4, color: Colors.black, offset: Offset(1, 1))]
              : null,
        ),
        textAlign: TextAlign.center,
        padding: EdgeInsets.fromLTRB(24, 0, 24, _d('sub_pos', 36)),
      );

  static void keyDialog(BuildContext ctx, [String pk = 'subdl_key', String ti = 'Subdl API anahtarı']) {
    final t = TextEditingController(text: Store.prefs.getString(pk) ?? '');
    showDialog(
        context: ctx,
        builder: (c) => AlertDialog(
                title: Text(ti),
                content: TextField(controller: t),
                actions: [
                  TextButton(
                      onPressed: () {
                        Store.prefs.setString(pk, t.text.trim());
                        Navigator.pop(c);
                      },
                      child: const Text('Kaydet'))
                ]));
  }

  static void menu(BuildContext ctx, bool tv, VoidCallback ch) {
    showModalBottomSheet(
        context: ctx,
        isScrollControlled: true,
        builder: (c) => StatefulBuilder(builder: (c, set) {
              void sv(String k, num v) {
                if (v is int) {
                  Store.prefs.setInt(k, v);
                } else {
                  Store.prefs.setDouble(k, v.toDouble());
                }
                set(() {});
                ch();
              }

              Widget chips(String k, int d, List<String> n) =>
                  Wrap(spacing: 8, children: [
                    for (var i = 0; i < n.length; i++)
                      ChoiceChip(
                          label: Text(n[i]),
                          selected: _i(k, d) == i,
                          onSelected: (_) => sv(k, i)),
                  ]);
              final sz = _d('sub_size', tv ? 44 : 26);
              final ps = _d('sub_pos', 36);
              return MediaQuery(
                  data: MediaQuery.of(c)
                      .copyWith(navigationMode: NavigationMode.directional),
                  child: SafeArea(
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                Text('Punto: ${sz.round()}'),
                Slider(min: 14, max: 70, value: sz.clamp(14, 70).toDouble(), onChanged: (v) => sv('sub_size', v)),
                Text('Alttan yükseklik: ${ps.round()}'),
                Slider(min: 0, max: 160, value: ps.clamp(0, 160).toDouble(), onChanged: (v) => sv('sub_pos', v)),
                const Text('Renk'),
                chips('sub_col', 0, ['Beyaz', 'Sarı', 'Mavi']),
                const Text('Arka plan'),
                chips('sub_bg', 1, ['Yok', 'Yarı saydam', 'Siyah']),
                const Text('Gölge'),
                chips('sub_sh', 1, ['Kapalı', 'Açık']),
              ])));
            }));
  }
}
