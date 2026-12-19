import 'dart:convert';
import 'package:http/http.dart' as http;

class TItem {
  final int id;
  final String title, poster, overview, date, orig;
  final double rating;
  final bool tv;
  TItem(this.id, this.title, this.poster, this.overview, this.date,
      this.rating, this.tv,
      [this.orig = '']);
  String get year => date.length >= 4 ? date.substring(0, 4) : '';
  String get posterUrl =>
      poster.isEmpty ? '' : 'https://image.tmdb.org/t/p/w342$poster';
}

class TmdbArt {
  final String backdrop, logo;
  const TmdbArt([this.backdrop = '', this.logo = '']);
}

String _normTitle(String s) => s
    .replaceAll('İ', 'i')
    .replaceAll('I', 'i')
    .replaceAll('ı', 'i')
    .toLowerCase()
    .replaceAll('ş', 's')
    .replaceAll('ğ', 'g')
    .replaceAll('ü', 'u')
    .replaceAll('ö', 'o')
    .replaceAll('ç', 'c')
    .replaceAll('â', 'a')
    .replaceAll('î', 'i')
    .replaceAll('û', 'u')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

(String, String?) _cleanSearch(String title) {
  final ym = RegExp(r'\(((?:19|20)\d{2})\)').firstMatch(title);
  final year = ym?.group(1);
  var q = title.split(RegExp(r'\s*[-–]\s*S\d{1,2}\s*E\d{1,3}', caseSensitive: false)).first;
  q = q.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ');
  q = q.replaceAll(RegExp(r'^\s*[A-Za-z]{2,3}\s*[:\-]\s+'), '');
  q = q.replaceAll(RegExp(r'\s+'), ' ').trim();
  return (q, year);
}

Map? _pickBestTmdb(List results, String q, String? year, bool tv) {
  final nq = _normTitle(q);
  if (nq.isEmpty || results.isEmpty) return null;
  final qw = nq.split(' ').length;
  final yInt = year == null ? null : int.tryParse(year);
  Map? best;
  double bestScore = -99999;
  for (final raw in results) {
    if (raw is! Map) continue;
    final t1 = _normTitle('${(tv ? raw['name'] : raw['title']) ?? ''}');
    final t2 = _normTitle('${(tv ? raw['original_name'] : raw['original_title']) ?? ''}');
    double sc = 0;
    if (t1 == nq || t2 == nq) {
      sc += 100;
    } else if (t1.startsWith('$nq ') || t2.startsWith('$nq ')) {
      final cand = t1.startsWith('$nq ') ? t1 : t2;
      final cw = cand.split(' ').length;
      sc += 30 - (cw - qw).abs() * 15 - (cand.length - nq.length);
    } else if (t1.contains(nq) || t2.contains(nq)) {
      final cand = t1.contains(nq) ? t1 : t2;
      final cw = cand.split(' ').length;
      sc += 15 - (cw - qw).abs() * 15 - (cand.length - nq.length);
    } else {
      sc -= 20;
    }
    final dt = '${(tv ? raw['first_air_date'] : raw['release_date']) ?? ''}';
    final cy = dt.length >= 4 ? int.tryParse(dt.substring(0, 4)) : null;
    if (yInt != null && cy != null) {
      final diff = (cy - yInt).abs();
      if (diff == 0) {
        sc += 80;
      } else if (diff == 1) {
        sc += 25;
      } else {
        sc -= 40;
      }
    }
    final vc = ((raw['vote_count'] ?? 0) as num).toDouble();
    sc += vc > 5000 ? 5.0 : vc / 1000.0;
    if (sc > bestScore) {
      bestScore = sc;
      best = raw;
    }
  }
  final minScore = yInt != null ? 55.0 : 30.0;
  return bestScore >= minScore ? best : null;
}

class Tmdb {
  final String key;
  Tmdb(this.key);

  Future<dynamic> _get(String path,
      [Map<String, String> q = const {}, String lang = 'tr-TR']) async {
    final bearer = key.startsWith('eyJ');
    final uri = Uri.https('api.themoviedb.org', '/3/$path', {
      'language': lang,
      'region': 'TR',
      ...q,
      if (!bearer) 'api_key': key,
    });
    final r = await http
        .get(uri, headers: bearer ? {'Authorization': 'Bearer $key'} : {})
        .timeout(const Duration(seconds: 15));
    if (r.statusCode == 401) throw Exception('API anahtarı geçersiz');
    if (r.statusCode != 200) throw Exception('TMDB hatası ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  TItem _parse(Map e, bool tv) => TItem(
      e['id'] as int,
      ((tv ? e['name'] : e['title']) ?? '').toString(),
      (e['poster_path'] ?? '').toString(),
      (e['overview'] ?? '').toString(),
      ((tv ? e['first_air_date'] : e['release_date']) ?? '').toString(),
      ((e['vote_average'] ?? 0) as num).toDouble(),
      tv,
      ((tv ? e['original_name'] : e['original_title']) ?? '').toString());

  Future<List<TItem>> _list(String path, bool tv) async {
    final j = await _get(path);
    return (j['results'] as List).map((e) => _parse(e, tv)).toList();
  }

  /// Dizinin IMDb id'si (yoksa bos)
  Future<String> imdbOfTv(int id) async {
    final j = await _get('tv/$id/external_ids');
    return (j['imdb_id'] ?? '').toString();
  }

  Future<List<TItem>> nowPlaying() => _list('movie/now_playing', false);
  Future<List<TItem>> popularMovies() => _list('movie/popular', false);
  Future<List<TItem>> popularTv() => _list('tv/popular', true);

  Future<List<TItem>> search(String q) async {
    final j = await _get('search/multi', {'query': q, 'include_adult': 'false'});
    final out = <TItem>[];
    for (final e in (j['results'] as List)) {
      final t = e['media_type'];
      if (t == 'movie' || t == 'tv') out.add(_parse(e, t == 'tv'));
    }
    return out;
  }

  /// YouTube fragman linki (yoksa null)
  Future<String?> trailer(int id, bool tv) async {
    for (final lang in ['tr-TR', 'en-US']) {
      final j = await _get('${tv ? 'tv' : 'movie'}/$id/videos', {}, lang);
      final l = (j['results'] as List)
          .where((v) => v['site'] == 'YouTube')
          .toList();
      for (final type in ['Trailer', 'Teaser']) {
        for (final v in l) {
          if (v['type'] == type) {
            return 'https://www.youtube.com/watch?v=${v['key']}';
          }
        }
      }
    }
    return null;
  }

  Future<TmdbArt> artByTitle(String title, bool tv, {String? year, bool withLogo = true}) async {
    final (q, yFromTitle) = _cleanSearch(title);
    final yr = (year != null && year.trim().length == 4) ? year.trim() : yFromTitle;
    if (q.length < 2) return const TmdbArt();
    final ep = tv ? 'search/tv' : 'search/movie';
    final yKey = tv ? 'first_air_date_year' : 'year';
    Map? hit;
    if (yr != null) {
      final j = await _get(ep, {'query': q, yKey: yr});
      hit = _pickBestTmdb((j['results'] as List?) ?? const [], q, yr, tv);
    }
    if (hit == null) {
      final j = await _get(ep, {'query': q});
      hit = _pickBestTmdb((j['results'] as List?) ?? const [], q, yr, tv);
    }
    if (hit == null) {
      final jm = await _get('search/multi', {'query': q, 'include_adult': 'false'});
      final ml = ((jm['results'] as List?) ?? const [])
          .where((e) => e is Map && (tv ? e['media_type'] == 'tv' : e['media_type'] == 'movie'))
          .toList();
      hit = _pickBestTmdb(ml, q, yr, tv);
    }
    if (hit == null) return const TmdbArt();
    final b = hit['backdrop_path'];
    final p = hit['poster_path'];
    final back = (b != null && '$b'.isNotEmpty)
        ? 'https://image.tmdb.org/t/p/w1280$b'
        : ((p != null && '$p'.isNotEmpty) ? 'https://image.tmdb.org/t/p/w780$p' : '');
    var logo = '';
    if (withLogo) {
      try {
        final id = hit['id'];
        final im = await _get('${tv ? 'tv' : 'movie'}/$id/images',
            {'include_image_language': 'tr,en,null'}, 'en-US');
        final logos = ((im['logos'] as List?) ?? const [])
            .where((e) => !'${e['file_path']}'.toLowerCase().endsWith('.svg'))
            .toList();
        for (final lang in ['tr', 'en', null]) {
          final c = logos.where((e) => e['iso_639_1'] == lang).toList();
          if (c.isNotEmpty) {
            c.sort((a, b) => ((b['vote_average'] ?? 0) as num)
                .compareTo((a['vote_average'] ?? 0) as num));
            logo = 'https://image.tmdb.org/t/p/w500${c.first['file_path']}';
            break;
          }
        }
        if (logo.isEmpty && logos.isNotEmpty) {
          logo = 'https://image.tmdb.org/t/p/w500${logos.first['file_path']}';
        }
      } catch (_) {}
    }
    return TmdbArt(back, logo);
  }

  Future<String> backdropByTitle(String title) async =>
      (await artByTitle(title, false, withLogo: false)).backdrop;

  Future<String?> logoByTitle(String title, bool tv) async {
    final u = (await artByTitle(title, tv)).logo;
    return u.isEmpty ? null : u;
  }

  Future<String?> trailerByTitle(String title, bool tv) async {
    final j = await _get(tv ? 'search/tv' : 'search/movie', {'query': title});
    final l = j['results'] as List;
    if (l.isEmpty) return null;
    return trailer(l.first['id'] as int, tv);
  }
}
