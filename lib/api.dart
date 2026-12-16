import 'dart:async';
import 'dart:convert';
import 'dart:io';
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
  static final _cl = http.Client();
  static final Map<String, dynamic> _mem = {};
  static final Map<String, Future<dynamic>> _inf = {};
  static final Set<String> _rev = {};
  static const _ca = {'get_live_categories', 'get_vod_categories', 'get_series_categories', 'get_live_streams', 'get_vod_streams', 'get_series'};
  static Directory get _cd {
    final fl = Directory('${Directory.systemTemp.parent.path}/files');
    return Directory('${fl.existsSync() ? fl.path : Directory.systemTemp.path}/emretv_api_cache');
  }
  static Future<void> clearCache() async {
    _mem.clear(); _inf.clear();
    try { final d = _cd; if (await d.exists()) await d.delete(recursive: true); } catch (_) {}
  }
  final String server, user, pass;
  Xtream(String server, this.user, this.pass) : server = clean(server);
  static String clean(String s) {
    s = s.trim();
    if (!s.startsWith('http')) s = 'http://$s';
    return Uri.parse(s).origin;
  }
  Future<dynamic> _net(Uri u, String? k) async {
    final r = await _cl.get(u).timeout(const Duration(seconds: 60));
    if (r.statusCode != 200) throw Exception('Sunucu hatası ${r.statusCode}');
    final b = r.bodyBytes;
    final d = b.length > 120000 ? await compute(_decodeJson, b) : _decodeJson(b);
    if (k != null && d is List && d.isNotEmpty) {
      _mem[k] = d;
      try { final dir = _cd; await dir.create(recursive: true); await File('${dir.path}/$k.json').writeAsBytes(b, flush: false); } catch (_) {}
    }
    return d;
  }
  Future<dynamic> _get([Map<String, String> q = const {}]) async {
    final a = q['action'];
    final k = (a != null && _ca.contains(a)) ? '${server.hashCode}_${user.hashCode}_${a}_${q['category_id'] ?? 'all'}' : null;
    if (k != null && _mem.containsKey(k)) return _mem[k];
    final u = Uri.parse('$server/player_api.php').replace(queryParameters: {'username': user, 'password': pass, ...q});
    if (k != null) {
      try {
        final f = File('${_cd.path}/$k.json');
        if (await f.exists()) {
          final b = await f.readAsBytes();
          if (b.isNotEmpty) {
            final d = b.length > 120000 ? await compute(_decodeJson, b) : _decodeJson(b);
            if (d is List && d.isNotEmpty) {
              _mem[k] = d;
              if (_rev.add(k)) unawaited(_net(u, k).catchError((_) => null).whenComplete(() => _rev.remove(k)));
              return d;
            }
          }
        }
      } catch (_) {}
      return _inf[k] ??= _net(u, k).whenComplete(() => _inf.remove(k));
    }
    return _net(u, null);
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
  Future<Map<String, String>> info(Item i) async {
    final series = i.kind == Kind.series;
    final d = await _get({
      'action': series ? 'get_series_info' : 'get_vod_info',
      series ? 'series_id' : 'vod_id': i.id
    });
    final m = d is Map ? d['info'] : null;
    if (m is! Map) return {};
    return m.map((k, v) => MapEntry('$k', v == null ? '' : '$v'));
  }

  /// Sezon numarası -> bölümler
  Future<Map<String, List<Item>>> episodes(String seriesId) async {
    final d = await _get({'action': 'get_series_info', 'series_id': seriesId});
    final raw = d is Map ? d['episodes'] : null;
    final seasons = <String, dynamic>{};
    if (raw is Map) {
      raw.forEach((k, v) => seasons['$k'] = v);
    } else if (raw is List) {
      for (var i = 0; i < raw.length; i++) {
        seasons['${i + 1}'] = raw[i];
      }
    }
    final info = d is Map ? d['info'] : null;
    final cover = info is Map ? '${info['cover'] ?? ''}' : '';
    // added = -1: tek bölüm
    return seasons.map((s, list) => MapEntry(
        s,
        (list as List)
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
