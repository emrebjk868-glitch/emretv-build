import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api.dart';
import 'store.dart';
import 'tmdb.dart';

/// Intro araligi (ms)
class IntroInfo {
  final int startMs, endMs;
  const IntroInfo(this.startMs, this.endMs);
}

class IntroSvc {
  static final _ep = RegExp(r'[Ss](\d{1,2})\s*[Ee](\d{1,3})');

  /// "Teskilat - S07E12 - 12. Bolum" -> (dizi, sezon, bolum)
  static ({String show, int s, int e})? parse(Item it, [String? series]) {
    final m = _ep.firstMatch(it.name);
    if (m == null) return null;
    var show = (series != null && series.trim().isNotEmpty)
        ? series.trim()
        : it.name.substring(0, m.start).replaceAll(RegExp(r'[-|\s]+$'), '').trim();
    if (show.isEmpty) return null;
    return (show: show, s: int.parse(m.group(1)!), e: int.parse(m.group(2)!));
  }

  static String _seriesKey(String show) => show.toLowerCase();

  /// Kullanici ayari (sn): diziye ozel, yoksa genel, yoksa 35
  static int fallbackSec(Item it, [String? series]) {
    final p = parse(it, series);
    final per = p == null ? null : Store.prefs.getInt('intro_sn_${_seriesKey(p.show)}');
    return per ?? Store.prefs.getInt('intro_sn') ?? 35;
  }

  static Future<void> saveSec(Item it, int sec, [String? series]) async {
    final p = parse(it, series);
    if (p != null) {
      await Store.prefs.setInt('intro_sn_${_seriesKey(p.show)}', sec);
    } else {
      await Store.prefs.setInt('intro_sn', sec);
    }
  }

  /// Sonraki bolum butonunun bitisten kac sn once cikacagi (varsayilan 90)
  static int nextLeadSec(Item it, [String? series]) {
    final p = parse(it, series);
    final per = p == null ? null : Store.prefs.getInt('next_sn_${_seriesKey(p.show)}');
    return per ?? Store.prefs.getInt('next_sn') ?? 90;
  }

  static Future<void> saveNextLeadSec(Item it, int sec, [String? series]) async {
    final p = parse(it, series);
    if (p != null) {
      await Store.prefs.setInt('next_sn_${_seriesKey(p.show)}', sec);
    } else {
      await Store.prefs.setInt('next_sn', sec);
    }
  }

  /// Topluluk veritabanindan (SkipDB) gercek intro zamani. Bulamazsa null.
  static Future<IntroInfo?> lookup(Item it, int durationSec,
      [String? series]) async {
    final p = parse(it, series);
    if (p == null) return null;
    try {
      final ck = 'intro_${_seriesKey(p.show)}_${p.s}_${p.e}';
      final cached = Store.prefs.getString(ck);
      if (cached != null) {
        final j = jsonDecode(cached);
        return j == null ? null : IntroInfo(j[0] as int, j[1] as int);
      }
      final key = await Store.tmdbKey();
      if (key == null) return null;
      final ik = 'imdb_${_seriesKey(p.show)}';
      var imdb = Store.prefs.getString(ik);
      if (imdb == null) {
        final t = Tmdb(key);
        final r = await t.search(p.show);
        final tv = r.where((e) => e.tv).toList();
        if (tv.isEmpty) return null;
        imdb = await t.imdbOfTv(tv.first.id);
        if (imdb.isEmpty) return null;
        await Store.prefs.setString(ik, imdb);
      }
      final uri = Uri.https('api.skipdb.tv', '/api/segments', {
        'imdb_id': imdb,
        'season': '${p.s}',
        'episode': '${p.e}',
        if (durationSec > 0) 'duration': '$durationSec',
      });
      final r = await http.get(uri).timeout(const Duration(seconds: 8));
      if (r.statusCode == 404) {
        await Store.prefs.setString(ck, 'null');
        return null;
      }
      if (r.statusCode != 200) return null;
      final seg = (jsonDecode(utf8.decode(r.bodyBytes))['segments'] ?? {})['intro'];
      if (seg is! Map) {
        await Store.prefs.setString(ck, 'null');
        return null;
      }
      final a = (seg['start_ms'] as num).toInt(), b = (seg['end_ms'] as num).toInt();
      if (b <= a) return null;
      await Store.prefs.setString(ck, jsonEncode([a, b]));
      return IntroInfo(a, b);
    } catch (_) {
      return null;
    }
  }
}
