import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;

dynamic _decodeJson(Uint8List b) =>
    jsonDecode(utf8.decode(b, allowMalformed: true));

enum Kind { live, movie, series }

class Item {
  final String id, name, icon, ext;
  final Kind kind;
  final int added;
  final double rating;
  Item(this.id, this.name, this.icon, this.ext, this.kind,
      [this.added = 0, this.rating = 0]);
  Map<String, dynamic> toJson() =>
      {
        'id': id,
        'name': name,
        'icon': icon,
        'ext': ext,
        'kind': kind.index,
        'added': added,
        'rating': rating
      };
  factory Item.fromJson(Map<String, dynamic> j) => Item(
      j['id'], j['name'], j['icon'], j['ext'], Kind.values[j['kind']],
      j['added'] ?? 0, ((j['rating'] ?? 0) as num).toDouble());
  String get key => '${kind.name}_$id';

  /// "Sırlar | 2026 | 5.2 |" -> "Sırlar"
  static final Expando<String> _tc = Expando<String>();
  static final Expando<double> _sc = Expando<double>();
  static final RegExp _scRe = RegExp(r'^\d{1,2}([.,]\d)?$');
  String get title => _tc[this] ??= _title0();
  String _title0() {
    final first = name.split('|').first.trim();
    return first.length > 3 ? first : name;
  }

  /// Gerçek puan: addaki "| 2026 | 5.2 |" kısmından; panelin rating alanı
  /// (102.0, 10.0 gibi) güvenilmez, yalnızca 0-10 arası makul değerse yedek.
  double get score => _sc[this] ??= _score0();

  double _score0() {
    for (final p in name.split('|').skip(1)) {
      final t = p.trim();
      if (_scRe.hasMatch(t)) {
        final v = double.tryParse(t.replaceAll(',', '.')) ?? 0;
        if (v > 0 && v <= 10) return v;
      }
    }
    return (rating > 0 && rating < 10) ? rating : 0;
  }

  String get details => title == name
      ? ''
      : name
          .split('|')
          .skip(1)
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .join(' • ');
}

class Category {
  final String id, name;
  Category(this.id, this.name);
}

class Xtream {
  final String server, user, pass;
  Xtream(String server, this.user, this.pass) : server = clean(server);

  static String clean(String s) {
    s = s.trim();
    if (!s.startsWith('http')) s = 'http://$s';
    final u = Uri.parse(s);
    return u.origin;
  }

  Future<dynamic> _get([Map<String, String> q = const {}]) async {
    final uri = Uri.parse('$server/player_api.php').replace(
        queryParameters: {'username': user, 'password': pass, ...q});
    final r = await http.get(uri).timeout(const Duration(seconds: 60));
    if (r.statusCode != 200) throw Exception('Sunucu hatası ${r.statusCode}');
    final b = r.bodyBytes;
    if (b.length > 120000) return compute(_decodeJson, b);
    return _decodeJson(b);
  }

  Future<void> login() async {
    final d = await _get();
    if (d is! Map || '${d['user_info']?['auth']}' != '1') {
      throw Exception('Kullanıcı adı veya şifre hatalı');
    }
  }

  Future<List<Category>> categories(Kind k) async {
    final a = ['get_live_categories', 'get_vod_categories',
        'get_series_categories'][k.index];
    final d = await _get({'action': a});
    if (d is! List) return [];
    return d
        .map((e) => Category('${e['category_id']}', '${e['category_name']}'))
        .toList();
  }

  /// category boşsa tüm liste gelir.
  Future<List<Item>> items(Kind k, [String? category]) async {
    final a = ['get_live_streams', 'get_vod_streams', 'get_series'][k.index];
    final d = await _get(
        {'action': a, if (category != null) 'category_id': category});
    if (d is! List) return [];
    return d
        .map((e) => Item(
            '${k == Kind.series ? e['series_id'] : e['stream_id']}',
            '${e['name'] ?? ''}',
            '${(k == Kind.series ? e['cover'] : e['stream_icon']) ?? ''}',
            '${e['container_extension'] ?? 'mp4'}',
            k,
            int.tryParse(
                    '${k == Kind.series ? e['last_modified'] : e['added']}') ??
                0,
            double.tryParse('${e['rating'] ?? ''}') ?? 0))
        .toList();
  }

  Future<List<Item>> newest(Kind k) async => newestOf(await items(k));

  /// En yüksek puanlı 5 (posterli, tekrarsız)
  static List<Item> topOf(List<Item> src) {
    final l = src.where((e) => e.icon.isNotEmpty && e.score >= 6 && e.score <= 9).toList();
    l.sort((a, b) => b.score.compareTo(a.score));
    final seen = <String>{};
    final q = l.where((i) => seen.add(i.title.toLowerCase())).take(30).toList()..shuffle();
    return q.take(5).toList();
  }

  static List<Item> newestOf(List<Item> l) {
    l = List.of(l);
    l.sort((a, b) => b.added.compareTo(a.added));
    // Aynı yapımın farklı kopyaları tek görünsün
    final seen = <String>{};
    return l.where((i) => seen.add(i.title.toLowerCase())).take(60).toList();
  }

  /// Konu, oyuncular vb.
  final Map<String, Future<dynamic>> _sInfoFut = {};
  final Map<String, dynamic> _sInfoData = {};
  final Map<String, DateTime> _sInfoTime = {};

  Future<dynamic> _seriesRaw(String id) async {
    final ts = _sInfoTime[id];
    if (ts != null &&
        DateTime.now().difference(ts).inMinutes < 3 &&
        _sInfoData.containsKey(id)) {
      return _sInfoData[id];
    }
    final f = _sInfoFut.putIfAbsent(id, () async {
      dynamic lastErr;
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final res = await _get({'action': 'get_series_info', 'series_id': id});
          if (res is Map) return res;
        } catch (e) {
          lastErr = e;
        }
        if (attempt == 0) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
      }
      if (lastErr != null) throw lastErr;
      return <String, dynamic>{};
    });
    try {
      final d = await f;
      if (d is Map && d['episodes'] != null) {
        _sInfoData[id] = d;
        _sInfoTime[id] = DateTime.now();
      }
      return d;
    } finally {
      _sInfoFut.remove(id);
    }
  }

  Future<Map<String, String>> info(Item i) async {
    final series = i.kind == Kind.series;
    final d = series
        ? await _seriesRaw(i.id)
        : await _get({'action': 'get_vod_info', 'vod_id': i.id});
    final m = d is Map ? d['info'] : null;
    if (m is! Map) return {};
    return m.map((k, v) => MapEntry('$k', v == null ? '' : '$v'));
  }

  /// Sezon numarası -> bölümler
  Future<Map<String, List<Item>>> episodes(String seriesId) async {
    final d = await _seriesRaw(seriesId);
    final raw = d is Map ? d['episodes'] : null;
    final seasons = <String, List<dynamic>>{};
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is List) {
          seasons['$k'] = List<dynamic>.from(v.whereType<Map>());
        } else if (v is Map) {
          seasons['$k'] = List<dynamic>.from(v.values.whereType<Map>());
        }
      });
    } else if (raw is List) {
      for (var i = 0; i < raw.length; i++) {
        final v = raw[i];
        if (v is List) {
          seasons['${i + 1}'] = List<dynamic>.from(v.whereType<Map>());
        } else if (v is Map &&
            (v.containsKey('id') || v.containsKey('episode_num'))) {
          final sk = '${v['season'] ?? '1'}';
          seasons.putIfAbsent(sk, () => <dynamic>[]).add(v);
        } else if (v is Map) {
          seasons['${i + 1}'] = List<dynamic>.from(v.values.whereType<Map>());
        }
      }
    }
    seasons.removeWhere((_, v) => v.isEmpty);
    final info = d is Map ? d['info'] : null;
    final cover = info is Map ? '${info['cover'] ?? ''}' : '';
    // added = -1: tek bölüm
    return seasons.map((s, list) => MapEntry(
        s,
        list
            .map((e) => Item('${e['id']}', '${e['title'] ?? 'Bölüm'}', cover,
                '${e['container_extension'] ?? 'mp4'}', Kind.series, -1))
            .toList()));
  }

  /// series türünde Item burada tek bir bölümdür.
  String url(Item i) {
    final u = Uri.encodeComponent(user), p = Uri.encodeComponent(pass);
    switch (i.kind) {
      case Kind.live:
        return '$server/live/$u/$p/${i.id}.ts';
      case Kind.movie:
        return '$server/movie/$u/$p/${i.id}.${i.ext}';
      case Kind.series:
        return '$server/series/$u/$p/${i.id}.${i.ext}';
    }
  }
}

/// TMDB resim adresini istenen boyuta cevirir.
String hiRes(String url, [String size = 'w500']) => url.replaceFirstMapped(
    RegExp(r'(image\.tmdb\.org/t/p/)[^/]+/'), (m) => '${m[1]}$size/');
