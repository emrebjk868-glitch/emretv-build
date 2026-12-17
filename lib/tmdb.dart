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

  Future<String> backdropByTitle(String title) async {
    final year = RegExp(r'\((\d{4})\)').firstMatch(title)?.group(1);
    var q = title.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ');
    q = q.replaceAll(RegExp(r'^\s*[A-Za-z]{2,3}\s*[:\-]\s+'), '');
    q = q.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (q.length < 2) return '';
    List results = const [];
    if (year != null) {
      final j = await _get('search/movie', {'query': q, 'year': year});
      results = (j['results'] as List?) ?? const [];
    }
    if (results.isEmpty) {
      final j = await _get('search/movie', {'query': q});
      results = (j['results'] as List?) ?? const [];
    }
    for (final e in results) {
      final b = e['backdrop_path'];
      if (b != null && '$b'.isNotEmpty) {
        return 'https://image.tmdb.org/t/p/w1280$b';
      }
    }
    for (final e in results) {
      final p = e['poster_path'];
      if (p != null && '$p'.isNotEmpty) {
        return 'https://image.tmdb.org/t/p/w780$p';
      }
    }
    return '';
  }

  Future<String?> logoByTitle(String title, bool tv) async {
    final q = title.replaceAll(RegExp(r'\(\d{4}\)'), '').trim();
    final j = await _get(tv ? 'search/tv' : 'search/movie', {'query': q});
    final l = j['results'] as List;
    if (l.isEmpty) return null;
    final id = l.first['id'];
    final im = await _get('${tv ? 'tv' : 'movie'}/$id/images',
        {'include_image_language': 'tr,en,null'}, 'en-US');
    final logos = ((im['logos'] as List?) ?? const [])
        .where((e) => !'${e['file_path']}'.toLowerCase().endsWith('.svg'))
        .toList();
    if (logos.isEmpty) return null;
    for (final lang in ['tr', 'en', null]) {
      final c = logos.where((e) => e['iso_639_1'] == lang).toList();
      if (c.isNotEmpty) {
        c.sort((a, b) => ((b['vote_average'] ?? 0) as num)
            .compareTo((a['vote_average'] ?? 0) as num));
        return 'https://image.tmdb.org/t/p/w500${c.first['file_path']}';
      }
    }
    return 'https://image.tmdb.org/t/p/w500${logos.first['file_path']}';
  }

  Future<String?> trailerByTitle(String title, bool tv) async {
    final j = await _get(tv ? 'search/tv' : 'search/movie', {'query': title});
    final l = j['results'] as List;
    if (l.isEmpty) return null;
    return trailer(l.first['id'] as int, tv);
  }
}
