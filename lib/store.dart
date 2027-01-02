import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'notify.dart';

class Store {
  static const _secure = FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true));
  static late SharedPreferences prefs;

  static Future<Xtream?> account() async {
    try {
      final s = await _secure.read(key: 'account');
      if (s == null) return null;
      final j = jsonDecode(s);
      return Xtream(j['s'], j['u'], j['p']);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _saveRaw(Xtream x) => _secure.write(
      key: 'account',
      value: jsonEncode({'s': x.server, 'u': x.user, 'p': x.pass}));

  static Future<String?> tmdbKey() async {
    try {
      final v = await _secure.read(key: 'tmdb');
      if (v != null && v.isNotEmpty) return v;
    } catch (_) {}
    final p = prefs.getString('tmdb_plain');
    if (p != null && p.isNotEmpty) return p;
    const e = String.fromEnvironment('TMDB_KEY');
    return e.isNotEmpty ? e : null;
  }

  static Future<void> saveTmdbKey(String k) async {
    await prefs.setString('tmdb_plain', k);
    try {
      await _secure.write(key: 'tmdb', value: k);
    } catch (_) {}
  }

  static Future<void> clearTmdbKey() async {
    await prefs.remove('tmdb_plain');
    try {
      await _secure.delete(key: 'tmdb');
    } catch (_) {}
  }

  static Future<void> _logoutRaw() async {
    await _secure.delete(key: 'account');
    await prefs.clear();
  }

  static List<String>? _favRaw, _recRaw;
  static List<Item>? _favC, _recC;

  static bool _same(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static List<Item> favorites() {
    final raw = prefs.getStringList('fav') ?? <String>[];
    if (_favC == null || !_same(raw, _favRaw!)) {
      _favC = raw.map((s) => Item.fromJson(jsonDecode(s))).toList();
      _favRaw = List.of(raw);
    }
    return List.of(_favC!);
  }

  static bool isFavorite(Item i) => favorites().any((f) => f.key == i.key);

  static Future<void> toggle(Item i) async {
    final l = favorites();
    final had = l.any((f) => f.key == i.key);
    l.removeWhere((f) => f.key == i.key);
    if (!had) l.add(i);
    await prefs.setStringList(
        'fav', l.map((f) => jsonEncode(f.toJson())).toList());
    if (!had) Notifier.baseline(i);
  }

  static Future<void> moveFav(int a, int b) async {
    final l = favorites();
    if (a < 0 || a >= l.length) return;
    final it = l.removeAt(a);
    l.insert(b.clamp(0, l.length).toInt(), it);
    await prefs.setStringList(
        'fav', l.map((f) => jsonEncode(f.toJson())).toList());
  }

  static int position(Item i) => prefs.getInt('pos_${i.key}') ?? 0;
  static int duration(Item i) => prefs.getInt('dur_${i.key}') ?? 0;
  static void setPosition(Item i, int sec, [int dur = 0]) {
    if (dur > 0) prefs.setInt('dur_${i.key}', dur);
    prefs.setInt('pos_${i.key}', sec);
    final l = recent()..removeWhere((r) => r.key == i.key);
    if (sec > 0) l.insert(0, i);
    prefs.setStringList(
        'recent', l.take(100).map((r) => jsonEncode(r.toJson())).toList());
  }

  static void touch(Item i) {
    final l = recent()..removeWhere((r) => r.key == i.key);
    l.insert(0, i);
    prefs.setStringList(
        'recent', l.take(100).map((r) => jsonEncode(r.toJson())).toList());
  }

  static Future<void> removeRecent(Item i) async {
    final l = recent()..removeWhere((r) => r.key == i.key);
    await prefs.remove('pos_${i.key}');
    await prefs.remove('dur_${i.key}');
    final encoded = l.map((r) => jsonEncode(r.toJson())).toList();
    await prefs.setStringList('recent', encoded);
    _recC = l;
    _recRaw = encoded;
  }

  static Future<void> clearRecent() async {
    for (final i in recent()) {
      await prefs.remove('pos_${i.key}');
      await prefs.remove('dur_${i.key}');
    }
    await prefs.setStringList('recent', <String>[]);
    _recC = <Item>[];
    _recRaw = <String>[];
  }

  static List<Item> recent() {
    final raw = prefs.getStringList('recent') ?? <String>[];
    if (_recC == null || !_same(raw, _recRaw!)) {
      _recC = raw.map((s) => Item.fromJson(jsonDecode(s))).toList();
      _recRaw = List.of(raw);
    }
    return List.of(_recC!);
  }

  static Set<String> hidden(Kind k) =>
      (prefs.getStringList('hid_${k.name}') ?? []).toSet();
  static Future<void> setHidden(Kind k, String id, bool h) async {
    final s = hidden(k);
    h ? s.add(id) : s.remove(id);
    await prefs.setStringList('hid_${k.name}', s.toList());
  }

  static String pin() => prefs.getString('pin') ?? '';
  static Future<void> setPin(String p) =>
      p.isEmpty ? prefs.remove('pin') : prefs.setString('pin', p);

  // Bolum -> Ana dizi eslemesi (Devam Et'ten acinca tum bolumler gelsin)
  static void setParentSeries(Item ep, Item parent) {
    if (ep.kind != Kind.series || parent.kind != Kind.series || parent.added == -1) return;
    prefs.setString('pser_${ep.key}', jsonEncode(parent.toJson()));
  }

  static Item? parentSeries(Item ep) {
    final s = prefs.getString('pser_${ep.key}');
    if (s == null) return null;
    try {
      return Item.fromJson(jsonDecode(s));
    } catch (_) {
      return null;
    }
  }

  static Item? lastLive() {
    final s = prefs.getString('lastlive');
    if (s == null) return null;
    try {
      return Item.fromJson(jsonDecode(s));
    } catch (_) {
      return null;
    }
  }

  static Future<void> setLastLive(Item i) =>
      prefs.setString('lastlive', jsonEncode(i.toJson()));

  // ---- COKLU_HESAP ----
  static const _perKeys = ['fav', 'recent', 'lastlive'];
  static const _perPfx = ['pos_', 'dur_', 'hid_'];
  static bool _isPer(String k) =>
      _perKeys.contains(k) || _perPfx.any((p) => k.startsWith(p));

  static String accId(Xtream x) => '${x.server}|${x.user}';

  static Future<List<Map<String, dynamic>>> _readAccs() async {
    try {
      final s = await _secure.read(key: 'accounts');
      if (s == null) return <Map<String, dynamic>>[];
      return (jsonDecode(s) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> _writeAccs(List<Map<String, dynamic>> l) =>
      _secure.write(key: 'accounts', value: jsonEncode(l));

  static Future<String?> _activeId() async {
    try {
      return await _secure.read(key: 'active_acc');
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> accounts() async {
    var l = await _readAccs();
    if (l.isEmpty) {
      final x = await account();
      if (x != null) {
        l = <Map<String, dynamic>>[
          {'id': accId(x), 's': x.server, 'u': x.user, 'p': x.pass}
        ];
        await _writeAccs(l);
        await _secure.write(key: 'active_acc', value: accId(x));
      }
    }
    return l;
  }

  static Future<void> _stash(String id) async {
    final m = <String, dynamic>{};
    for (final k in prefs.getKeys().where(_isPer).toList()) {
      m[k] = prefs.get(k);
      await prefs.remove(k);
    }
    await prefs.setString('accdata_$id', jsonEncode(m));
  }

  static Future<void> _restore(String id) async {
    final s = prefs.getString('accdata_$id');
    if (s == null) return;
    try {
      final m = Map<String, dynamic>.from(jsonDecode(s) as Map);
      for (final e in m.entries) {
        final v = e.value;
        if (v is List) {
          await prefs.setStringList(e.key, v.map((x) => '$x').toList());
        } else if (v is bool) {
          await prefs.setBool(e.key, v);
        } else if (v is int) {
          await prefs.setInt(e.key, v);
        } else if (v is double) {
          await prefs.setDouble(e.key, v);
        } else if (v is String) {
          await prefs.setString(e.key, v);
        }
      }
    } catch (_) {}
    await prefs.remove('accdata_$id');
  }

  static Future<void> save(Xtream x) async {
    final l = await accounts();
    final id = accId(x);
    final cur = await _activeId();
    final i = l.indexWhere((a) => a['id'] == id);
    if (cur != null && cur != id) {
      await _stash(cur);
      if (i >= 0) await _restore(id);
    }
    final rec = <String, dynamic>{
      'id': id,
      's': x.server,
      'u': x.user,
      'p': x.pass
    };
    if (i >= 0) {
      l[i] = rec;
    } else {
      l.add(rec);
    }
    await _writeAccs(l);
    await _secure.write(key: 'active_acc', value: id);
    await _saveRaw(x);
  }

  static Future<void> switchTo(String id) async {
    final l = await accounts();
    final i = l.indexWhere((a) => a['id'] == id);
    if (i < 0) return;
    final cur = await _activeId();
    if (cur == id) return;
    if (cur != null) await _stash(cur);
    await _restore(id);
    await _secure.write(key: 'active_acc', value: id);
    await _saveRaw(Xtream(l[i]['s'], l[i]['u'], l[i]['p']));
  }

  static Future<Xtream?> removeAccount(String id) async {
    final l = await accounts();
    final cur = await _activeId();
    l.removeWhere((a) => a['id'] == id);
    await prefs.remove('accdata_$id');
    if (cur == id) {
      for (final k in prefs.getKeys().where(_isPer).toList()) {
        await prefs.remove(k);
      }
      if (l.isEmpty) {
        await _secure.delete(key: 'accounts');
        await _secure.delete(key: 'active_acc');
        await _logoutRaw();
        return null;
      }
      await _writeAccs(l);
      final n = l.first;
      await _restore(n['id']);
      await _secure.write(key: 'active_acc', value: n['id']);
      final x = Xtream(n['s'], n['u'], n['p']);
      await _saveRaw(x);
      return x;
    }
    await _writeAccs(l);
    return await account();
  }

  static Future<void> logout() async {
    final cur = await _activeId();
    if (cur == null) {
      await _logoutRaw();
      return;
    }
    await removeAccount(cur);
  }
}
