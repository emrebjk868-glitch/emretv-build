import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'api.dart';
import 'store.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, input) async {
    try {
      await Notifier.check();
    } catch (_) {}
    return true;
  });
}

class Notifier {
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _init = false;

  static Future<void> _setup() async {
    if (_init) return;
    await _p.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat')));
    _init = true;
  }

  static Future<void> start() async {
    await _setup();
    await _p
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
    await Workmanager().registerPeriodicTask('emretv-eps', 'emretv-eps',
        frequency: const Duration(hours: 1),
        existingWorkPolicy: ExistingWorkPolicy.replace,
        constraints: Constraints(networkType: NetworkType.connected));
  }

  /// Favori dizilerde yeni bölüm var mı? Kaç dizi için bildirim atıldığını döner.
  static Future<int> check() async {
    Store.prefs = await SharedPreferences.getInstance();
    await Store.prefs.reload();
    final x = await Store.account();
    if (x == null) return 0;
    var n = 0;
    for (final s in Store.favorites().where((f) => f.kind == Kind.series)) {
      try {
        final eps = await x.episodes(s.id);
        final count = eps.values.fold<int>(0, (a, l) => a + l.length);
        final old = Store.prefs.getInt('epc_${s.id}');
        await Store.prefs.setInt('epc_${s.id}', count);
        if (old != null && count > old) {
          n++;
          await _show(s, count - old);
        }
      } catch (_) {}
    }
    return n;
  }

  static Future<void> baseline(Item s) async {
    if (s.kind != Kind.series) return;
    try {
      final x = await Store.account();
      if (x == null) return;
      final eps = await x.episodes(s.id);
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
              android: AndroidNotificationDetails('episodes', 'Yeni bölümler',
                  importance: Importance.high, priority: Priority.high)));
      return 'Test bildirimi gönderildi';
    } catch (e) {
      return 'Bildirim hatası: $e';
    }
  }

  static Future<void> _show(Item s, int add) async {
    await _setup();
    await _p.show(
        s.id.hashCode & 0x7fffffff,
        s.title,
        add == 1 ? 'Yeni bölüm eklendi' : '$add yeni bölüm eklendi',
        const NotificationDetails(
            android: AndroidNotificationDetails('episodes', 'Yeni bölümler',
                importance: Importance.high, priority: Priority.high)));
  }
}
