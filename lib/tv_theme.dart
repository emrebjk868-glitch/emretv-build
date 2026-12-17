// EmreTV - TV tema sistemi (3 tema). Secim 'tv_theme' anahtariyla saklanir.
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TvPalette {
  final String id, name, desc;
  final Color bg, bgTop, bgMid, bgEnd, surface;
  final Color accent, accentDeep, mark, ring, soft, glass;
  final Color hudA, hudB, snack;
  final Color btn, onBtn, btnRing;
  final Color waveA, waveB;
  const TvPalette({
    required this.id,
    required this.name,
    required this.desc,
    required this.bg,
    required this.bgTop,
    required this.bgMid,
    required this.bgEnd,
    required this.surface,
    required this.accent,
    required this.accentDeep,
    required this.mark,
    required this.ring,
    required this.soft,
    required this.glass,
    required this.hudA,
    required this.hudB,
    required this.snack,
    required this.btn,
    required this.onBtn,
    required this.btnRing,
    required this.waveA,
    required this.waveB,
  });
}

class TvTheme {
  TvTheme._();

  // 1) Obsidyen + Kirmizi (varsayilan, eski gorunume en yakin)
  static const obsidian = TvPalette(
    id: 'obsidyen',
    name: 'Obsidyen + Kırmızı',
    desc: 'Koyu sinematik ton, kırmızı vurgu',
    bg: Color(0xFF0C0708),
    bgTop: Color(0xFF2B0A10),
    bgMid: Color(0xFF0F0A0C),
    bgEnd: Color(0xFF050506),
    surface: Color(0xFF1B0A10),
    accent: Color(0xFFE53935),
    accentDeep: Color(0xFFB71C1C),
    mark: Color(0xFFE53935),
    ring: Color(0xFFFF6B5E),
    soft: Color(0xFFFF6B6B),
    glass: Color(0xFF2B2127),
    hudA: Color(0xE0140609),
    hudB: Color(0xE0260A10),
    snack: Color(0xF01B0A10),
    btn: Color(0xFFE53935),
    onBtn: Color(0xFFFFFFFF),
    btnRing: Color(0xFFFFFFFF),
    waveA: Color(0x80D9304A),
    waveB: Color(0xFFB5142E),
  );

  // 2) Gece Lacivert + Buz Mavisi
  static const navy = TvPalette(
    id: 'lacivert',
    name: 'Gece Laciverti + Buz Mavisi',
    desc: 'Sakin ve ferah, buz mavisi vurgu',
    bg: Color(0xFF060B16),
    bgTop: Color(0xFF10244A),
    bgMid: Color(0xFF0A1428),
    bgEnd: Color(0xFF040711),
    surface: Color(0xFF0D1830),
    accent: Color(0xFF2B8FE0),
    accentDeep: Color(0xFF14477A),
    mark: Color(0xFF4FC3F7),
    ring: Color(0xFF7DD3FC),
    soft: Color(0xFF7DD3FC),
    glass: Color(0xFF1B3358),
    hudA: Color(0xE00A1426),
    hudB: Color(0xE0102244),
    snack: Color(0xF00D1830),
    btn: Color(0xFF2B8FE0),
    onBtn: Color(0xFFFFFFFF),
    btnRing: Color(0xFFFFFFFF),
    waveA: Color(0x8038BDF8),
    waveB: Color(0xFF0C4A6E),
  );

  // 3) Koyu Antrasit + Sade Beyaz
  static const anthracite = TvPalette(
    id: 'antrasit',
    name: 'Koyu Antrasit + Sade Beyaz',
    desc: 'Nötr duruş, beyaz çerçeveli odak',
    bg: Color(0xFF0E0F11),
    bgTop: Color(0xFF23252B),
    bgMid: Color(0xFF121316),
    bgEnd: Color(0xFF08090A),
    surface: Color(0xFF18191D),
    accent: Color(0xFF4A4E59),
    accentDeep: Color(0xFF2E3138),
    mark: Color(0xFFFFFFFF),
    ring: Color(0xFFFFFFFF),
    soft: Color(0xFFD1D5DB),
    glass: Color(0xFF2C2F36),
    hudA: Color(0xE0121316),
    hudB: Color(0xE01E2025),
    snack: Color(0xF018191D),
    btn: Color(0xFFFFFFFF),
    onBtn: Color(0xFF111111),
    btnRing: Color(0xFF8A8F99),
    waveA: Color(0x59FFFFFF),
    waveB: Color(0xFF3F444E),
  );

  static const List<TvPalette> all = [obsidian, navy, anthracite];

  static TvPalette p = obsidian;
  static SharedPreferences? _prefs;

  static String get id => p.id;

  static BoxDecoration get bgDeco => BoxDecoration(
      gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.bgTop, p.bgMid, p.bgEnd],
          stops: const [0.0, 0.5, 1.0]));

  static void load(SharedPreferences prefs) {
    _prefs = prefs;
    final s = prefs.getString('tv_theme');
    for (final t in all) {
      if (t.id == s) p = t;
    }
  }

  static Future<void> set(String id) async {
    for (final t in all) {
      if (t.id == id) p = t;
    }
    rebuildAll();
    try {
      await _prefs?.setString('tv_theme', p.id);
    } catch (_) {}
  }

  // Tum ekranlari (acik olanlar dahil) yeni renklerle yeniden cizer.
  static void rebuildAll() {
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }
}
