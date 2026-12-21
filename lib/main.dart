import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'screens.dart';
import 'store.dart';
import 'tv_theme.dart';
import 'extras.dart';
import 'welcome.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  UiX.mobile = true;
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  Store.prefs = await SharedPreferences.getInstance();
  TvTheme.load(Store.prefs);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  {
    const sk = String.fromEnvironment('SUBDL_KEY');
    if (sk.isNotEmpty && (Store.prefs.getString('subdl_key') ?? '').isEmpty) {
      Store.prefs.setString('subdl_key', sk);
    }
  }
  final x = await Store.account();
  runApp(EmreApp(x));
}

class EmreApp extends StatelessWidget {
  final Xtream? x;
  const EmreApp(this.x, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = TvTheme.p;
    final scheme = ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: Brightness.dark,
    ).copyWith(
      primary: p.btn,
      onPrimary: p.onBtn,
      secondary: p.mark,
      surface: p.surface,
    );
    return MaterialApp(
      title: 'EmreTV',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        snackBarTheme: SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
            backgroundColor: p.snack,
            elevation: 0,
            insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
            shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(Radius.circular(18)),
                side: BorderSide(color: p.mark.withAlpha(0x40)))),
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: scheme,
        scaffoldBackgroundColor: p.bgEnd,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          foregroundColor: Colors.white,
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: p.surface,
          modalBackgroundColor: p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            side: BorderSide(color: p.mark.withAlpha(0x2E)),
          ),
        ),
        dialogTheme: DialogTheme(
          backgroundColor: p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: p.mark.withAlpha(0x2E)),
          ),
        ),
        progressIndicatorTheme: ProgressIndicatorThemeData(color: p.mark),
        listTileTheme: ListTileThemeData(iconColor: p.soft),
        dividerColor: p.glass,
      ),
      home: SplashGate(x == null ? const LoginScreen() : WelcomeScreen(x!)),
    );
  }
}
