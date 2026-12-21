import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'api.dart';
import 'store.dart';

const String _bgTaskPeriodic = 'emretv-eps';
const String _bgTaskTest = 'emretv-eps-test';
const String _chId = 'episodes';
const String _chName = 'Yeni bölümler';
const String _chDesc = 'Favori dizilerde yeni bölüm bildirimleri';

String _nowStr() {
  final d = DateTime.now();
  String p(int v) => v.toString().padLeft(2, '0');
  return '${p(d.day)}.${p(d.month)} ${p(d.hour)}:${p(d.minute)}';
}

int _nid(String id) {
  final p = int.tryParse(id);
  if (p != null) {
    final v = p & 0x7fffffff;
    return (v == 0 || v == 1 || v == 999999) ? 2 : v;
  }
  var h = 17;
  for (final u in id.codeUnits) {
    h = (h * 31 + u) & 0x7fffffff;
  }
  return (h == 0 || h == 1 || h == 999999) ? 2 : h;
}

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, input) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      Store.prefs = prefs;
      final runs = (prefs.getInt('bg_runs') ?? 0) + 1;
      await prefs.setInt('bg_runs', runs);
      await prefs.setString('bg_last_run', _nowStr());
      await prefs.setString('bg_last_task', task);
      final n = await Notifier.check(bg: true);
      if (task == _bgTaskTest) {
        await Notifier.showBgPing(n);
      }
      return true;
    } catch (e) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('bg_last_run', _nowStr());
        await prefs.setString('bg_last_err', '$e');
      } catch (_) {}
      return true;
    }
  });
}

class Notifier {
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _init = false;
  static Future<void>? _initFut;

  static Future<void> _setup() {
    if (_init) return Future.value();
    return _initFut ??= _doSetup();
  }

  static Future<void> _doSetup() async {
    try {
      try {
        await _p.initialize(const InitializationSettings(
            android: AndroidInitializationSettings('ic_stat')));
      } catch (_) {
        await _p.initialize(const InitializationSettings(
            android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      }
      try {
        await _p
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.createNotificationChannel(const AndroidNotificationChannel(
                _chId, _chName,
                description: _chDesc, importance: Importance.high));
      } catch (_) {}
      _init = true;
    } finally {
      if (!_init) _initFut = null;
    }
  }

  /// On plandayken aktif hesap bilgisini arka plan yedegi olarak kaydeder
  /// (FlutterSecureStorage kilitli/arka plan isolate icinde hata verirse kullanilir).
  static Future<void> syncAccountBg() async {
    try {
      final x = await Store.account();
      if (x == null) return;
      final curId = Store.accId(x);
      final accs = await Store.accounts();
      for (final a in accs) {
        if ('${a['id']}' == curId) {
          final s = '${a['s'] ?? ''}';
          final u = '${a['u'] ?? ''}';
          final p = '${a['p'] ?? ''}';
          if (s.isNotEmpty && u.isNotEmpty) {
            await Store.prefs.setString(
                'bg_acc_fallback', jsonEncode({'s': s, 'u': u, 'p': p}));
          }
          break;
        }
      }
    } catch (_) {}
  }

  static Future<Xtream?> _resolveAccount({required bool bg}) async {
    try {
      final x = await Store.account();
      if (x != null) {
        if (!bg) await syncAccountBg();
        await Store.prefs.setString('bg_acc_src', 'secure');
        return x;
      }
    } catch (e) {
      await Store.prefs.setString('bg_last_err', 'secure: $e');
    }
    final raw = Store.prefs.getString('bg_acc_fallback');
    if (raw != null && raw.isNotEmpty) {
      try {
        final m = jsonDecode(raw);
        if (m is Map) {
          final s = '${m['s'] ?? ''}';
          final u = '${m['u'] ?? ''}';
          final p = '${m['p'] ?? ''}';
          if (s.isNotEmpty && u.isNotEmpty) {
            await Store.prefs.setString('bg_acc_src', 'fallback');
            return Xtream(s, u, p);
          }
        }
      } catch (_) {}
    }
    await Store.prefs.setString('bg_acc_src', 'none');
    return null;
  }

  static Future<void> start() async {
    try {
      Store.prefs = await SharedPreferences.getInstance();
      await _setup();
      await _p
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await syncAccountBg();
      await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
      if (Store.prefs.getInt('bg_pol_v') != 2) {
        try {
          await Workmanager().cancelByUniqueName(_bgTaskPeriodic);
        } catch (_) {}
        await Store.prefs.setInt('bg_pol_v', 2);
      }
      await Workmanager().registerPeriodicTask(
        _bgTaskPeriodic,
        _bgTaskPeriodic,
        frequency: const Duration(hours: 1),
        initialDelay: const Duration(minutes: 15),
        existingWorkPolicy: ExistingWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.connected),
      );
      await Store.prefs.remove('bg_start_err');
    } catch (e) {
      try {
        await Store.prefs.setString('bg_start_err', '$e');
      } catch (_) {}
      rethrow;
    }
  }

  static Future<String> scheduleTestTask() async {
    try {
      Store.prefs = await SharedPreferences.getInstance();
      await _setup();
      final a = _p.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await a?.requestNotificationsPermission();
      final on = await a?.areNotificationsEnabled();
      if (on == false) {
        return "Bildirim izni kapalı. Ayarlar > Uygulamalar > EmreTV > Bildirimler'i aç.";
      }
      await syncAccountBg();
      await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
      await Workmanager().registerOneOffTask(
        _bgTaskTest,
        _bgTaskTest,
        initialDelay: const Duration(seconds: 15),
        existingWorkPolicy: ExistingWorkPolicy.replace,
        constraints: Constraints(networkType: NetworkType.connected),
      );
      return 'Arka plan testi zamanlandı (~15 sn). Uygulamayı kapatıp bekle.';
    } catch (e) {
      return 'Test zamanlanamadı: $e';
    }
  }

  static String bgStatus() {
    try {
      final p = Store.prefs;
      final startErr = p.getString('bg_start_err');
      if (startErr != null && startErr.isNotEmpty) {
        return 'Kayıt hatası: $startErr';
      }
      final last = p.getString('bg_last_run');
      final runs = p.getInt('bg_runs') ?? 0;
      if (last == null || runs == 0) {
        return 'Arka plan henüz çalışmadı (saatte bir ayarlı). Xiaomi: Pil > Kısıtlama yok ve Arka plan otomatik başlatma açık olsun.';
      }
      final sc = p.getInt('bg_last_series') ?? 0;
      final src = p.getString('bg_acc_src') ?? '?';
      final err = p.getString('bg_last_err');
      final cnt = p.getInt('bg_last_cnt') ?? 0;
      final base = 'Son arka plan: $last ($runs kez, $sc dizi, $cnt yeni, $src)';
      return (err != null && err.isNotEmpty) ? '$base • Hata: $err' : base;
    } catch (_) {
      return 'Arka plan durumu okunamadı.';
    }
  }

  static Future<String> bgStatusFresh() async {
    try {
      await Store.prefs.reload();
    } catch (_) {}
    return bgStatus();
  }

  /// Favori dizilerde yeni bölüm var mı? Kaç dizi için bildirim atıldığını döner.
  static Future<int> check({bool bg = false}) async {
    Store.prefs = await SharedPreferences.getInstance();
    await Store.prefs.reload();
    final x = await _resolveAccount(bg: bg);
    if (x == null) {
      await Store.prefs.setInt('bg_last_series', 0);
      await Store.prefs.setInt('bg_last_cnt', -1);
      return 0;
    }
    final seriesFavs =
        Store.favorites().where((f) => f.kind == Kind.series).toList();
    var n = 0;
    String? lastErr;
    for (final s in seriesFavs) {
      try {
        final eps =
            await x.episodes(s.id).timeout(Duration(seconds: bg ? 15 : 30));
        final count = eps.values.fold<int>(0, (a, l) => a + l.length);
        final old = Store.prefs.getInt('epc_${s.id}');
        await Store.prefs.setInt('epc_${s.id}', count);
        if (old != null && count > old) {
          n++;
          await _show(s, count - old);
        }
      } catch (e) {
        lastErr = '${s.title}: $e';
      }
    }
    await Store.prefs.setInt('bg_last_series', seriesFavs.length);
    await Store.prefs.setInt('bg_last_cnt', n);
    if (bg) {
      await Store.prefs.setString('bg_last_ok', _nowStr());
      if (lastErr != null) {
        await Store.prefs.setString('bg_last_err', lastErr);
      } else {
        await Store.prefs.remove('bg_last_err');
      }
    }
    return n;
  }

  static Future<void> baseline(Item s) async {
    if (s.kind != Kind.series) return;
    try {
      final x = await Store.account();
      if (x == null) return;
      final eps = await x.episodes(s.id).timeout(const Duration(seconds: 20));
      final c = eps.values.fold<int>(0, (a, l) => a + l.length);
      if (Store.prefs.getInt('epc_${s.id}') == null) {
        await Store.prefs.setInt('epc_${s.id}', c);
      }
    } catch (_) {}
  }

  static Future<String> test() async {
    try {
      await _setup();
      final a = _p.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await a?.requestNotificationsPermission();
      final on = await a?.areNotificationsEnabled();
      if (on == false) {
        return "Bildirim izni kapalı. Telefon Ayarlar > Uygulamalar > EmreTV > Bildirimler'i aç.";
      }
      await _p.show(
          1,
          'EmreTV',
          'Test bildirimi: bildirimler çalışıyor',
          const NotificationDetails(
              android: AndroidNotificationDetails(_chId, _chName,
                  channelDescription: _chDesc,
                  importance: Importance.high,
                  priority: Priority.high)));
      return 'Test bildirimi gönderildi';
    } catch (e) {
      return 'Bildirim hatası: $e';
    }
  }

  static Future<void> showBgPing(int found) async {
    await _setup();
    final sc = Store.prefs.getInt('bg_last_series') ?? 0;
    final src = Store.prefs.getString('bg_acc_src') ?? '?';
    final err = Store.prefs.getString('bg_last_err');
    final body = err != null && err.isNotEmpty
        ? 'Çalıştı ($sc dizi, $src), hata: $err'
        : 'Çalıştı: $sc favori dizi tarandı, $found yeni ($src)';
    await _p.show(
        999999,
        'EmreTV Arka Plan Testi',
        body,
        const NotificationDetails(
            android: AndroidNotificationDetails(_chId, _chName,
                channelDescription: _chDesc,
                importance: Importance.high,
                priority: Priority.high)));
  }

  static Future<void> _show(Item s, int add) async {
    await _setup();
    await _p.show(
        _nid(s.id),
        s.title,
        add == 1 ? 'Yeni bölüm eklendi' : '$add yeni bölüm eklendi',
        const NotificationDetails(
            android: AndroidNotificationDetails(_chId, _chName,
                channelDescription: _chDesc,
                importance: Importance.high,
                priority: Priority.high)));
  }
}
