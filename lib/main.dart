import 'package:flutter/material.dart';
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
  Store.prefs = await SharedPreferences.getInstance();
  TvTheme.load(Store.prefs);
  final x = await Store.account();
  runApp(EmreApp(x));
}

class EmreApp extends StatelessWidget {
  final Xtream? x;
  const EmreApp(this.x, {super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
      title: 'EmreTV',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        snackBarTheme: const SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
            backgroundColor: Color(0xF01B0A10),
            elevation: 0,
            insetPadding: EdgeInsets.fromLTRB(60, 0, 60, 24),
            contentTextStyle: TextStyle(color: Colors.white, fontSize: 14),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(18)),
                side: BorderSide(color: Color(0x33FFFFFF)))),
          useMaterial3: true,
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFFD32F2F), brightness: Brightness.dark),
          scaffoldBackgroundColor: Colors.black),
      home: SplashGate(x == null ? const LoginScreen() : WelcomeScreen(x!)));
}
