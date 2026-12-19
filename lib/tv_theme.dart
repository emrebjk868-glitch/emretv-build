// EmreTV - TV tema sistemi (9 tema). Secim 'tv_theme' anahtariyla saklanir.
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

  // 4) Sinema Moru
  static const cinemaPurple = TvPalette(
    id: 'sinema_moru',
    name: 'Sinema Moru',
    desc: 'Koyu mürdüm zemin, lila-mor vurgu',
    bg: Color(0xFF0E0A14),
    bgTop: Color(0xFF281642),
    bgMid: Color(0xFF110C18),
    bgEnd: Color(0xFF060409),
    surface: Color(0xFF1A1326),
    accent: Color(0xFFB47CFF),
    accentDeep: Color(0xFF6B3FA0),
    mark: Color(0xFFB47CFF),
    ring: Color(0xFFD0AEFF),
    soft: Color(0xFFCBB2FF),
    glass: Color(0xFF2A203B),
    hudA: Color(0xE0110B1A),
    hudB: Color(0xE0211433),
    snack: Color(0xF01A1326),
    btn: Color(0xFFB47CFF),
    onBtn: Color(0xFF0E0A14),
    btnRing: Color(0xFFFFFFFF),
    waveA: Color(0x80B47CFF),
    waveB: Color(0xFF532C85),
  );

  // 5) Kadife Bordo
  static const burgundy = TvPalette(
    id: 'kadife_bordo',
    name: 'Kadife Bordo',
    desc: 'Sıcak sinema salonu, bordo vurgu',
    bg: Color(0xFF12090B),
    bgTop: Color(0xFF331119),
    bgMid: Color(0xFF160B0E),
    bgEnd: Color(0xFF070304),
    surface: Color(0xFF201015),
    accent: Color(0xFFD94857),
    accentDeep: Color(0xFF8C2332),
    mark: Color(0xFFD94857),
    ring: Color(0xFFFF8A96),
    soft: Color(0xFFF28B95),
    glass: Color(0xFF331B22),
    hudA: Color(0xE0160A0D),
    hudB: Color(0xE029131A),
    snack: Color(0xF0201015),
    btn: Color(0xFFD94857),
    onBtn: Color(0xFFFFFFFF),
    btnRing: Color(0xFFFFFFFF),
    waveA: Color(0x80D94857),
    waveB: Color(0xFF7A1C2A),
  );

  // 6) Kehribar (VIP Salon)
  static const amber = TvPalette(
    id: 'kehribar',
    name: 'Kehribar',
    desc: 'Sıcak altın-amber, VIP salon havası',
    bg: Color(0xFF110E08),
    bgTop: Color(0xFF332610),
    bgMid: Color(0xFF15110A),
    bgEnd: Color(0xFF070503),
    surface: Color(0xFF1F1910),
    accent: Color(0xFFE8A838),
    accentDeep: Color(0xFF9C6914),
    mark: Color(0xFFE8A838),
    ring: Color(0xFFFFCF70),
    soft: Color(0xFFF3C66E),
    glass: Color(0xFF332919),
    hudA: Color(0xE0141008),
    hudB: Color(0xE0261E0F),
    snack: Color(0xF01F1910),
    btn: Color(0xFFE8A838),
    onBtn: Color(0xFF110E08),
    btnRing: Color(0xFFFFFFFF),
    waveA: Color(0x80E8A838),
    waveB: Color(0xFF8A5A0F),
  );

  // 7) Gece Zumrudu
  static const emerald = TvPalette(
    id: 'gece_zumrudu',
    name: 'Gece Zümrüdü',
    desc: 'Gözü yormayan koyu zümrüt-turkuaz',
    bg: Color(0xFF07110E),
    bgTop: Color(0xFF0D2E25),
    bgMid: Color(0xFF091612),
    bgEnd: Color(0xFF030806),
    surface: Color(0xFF10221C),
    accent: Color(0xFF2EC4A6),
    accentDeep: Color(0xFF14705E),
    mark: Color(0xFF2EC4A6),
    ring: Color(0xFF6CEAD0),
    soft: Color(0xFF6CE0C8),
    glass: Color(0xFF1A362D),
    hudA: Color(0xE0081410),
    hudB: Color(0xE00F261F),
    snack: Color(0xF010221C),
    btn: Color(0xFF2EC4A6),
    onBtn: Color(0xFF07110E),
    btnRing: Color(0xFFFFFFFF),
    waveA: Color(0x802EC4A6),
    waveB: Color(0xFF0F5E4E),
  );

  // 8) Turuncu (Canli ates turuncusu)
  static const orange = TvPalette(
    id: 'turuncu',
    name: 'Turuncu',
    desc: 'Canlı ateş turuncusu, koyu sıcak zemin',
    bg: Color(0xFF120B06),
    bgTop: Color(0xFF381A08),
    bgMid: Color(0xFF170D07),
    bgEnd: Color(0xFF080402),
    surface: Color(0xFF22130A),
    accent: Color(0xFFFF6D1F),
    accentDeep: Color(0xFFB83E06),
    mark: Color(0xFFFF7A29),
    ring: Color(0xFFFFAB70),
    soft: Color(0xFFFF9F60),
    glass: Color(0xFF362014),
    hudA: Color(0xE0160B05),
    hudB: Color(0xE02D1608),
    snack: Color(0xF022130A),
    btn: Color(0xFFFF6D1F),
    onBtn: Color(0xFF140902),
    btnRing: Color(0xFFFFFFFF),
    waveA: Color(0x80FF6D1F),
    waveB: Color(0xFF9E3405),
  );

  // 9) Kahverengi (Koyu espresso ve sicak karamel)
  static const brown = TvPalette(
    id: 'kahverengi',
    name: 'Kahverengi',
    desc: 'Koyu espresso ve sıcak karamel tonu',
    bg: Color(0xFF110C09),
    bgTop: Color(0xFF302016),
    bgMid: Color(0xFF160F0B),
    bgEnd: Color(0xFF070503),
    surface: Color(0xFF211711),
    accent: Color(0xFFB07850),
    accentDeep: Color(0xFF6B4226),
    mark: Color(0xFFC89268),
    ring: Color(0xFFE3B896),
    soft: Color(0xFFD6A882),
    glass: Color(0xFF33241B),
    hudA: Color(0xE0150E0A),
    hudB: Color(0xE0291B12),
    snack: Color(0xF0211711),
    btn: Color(0xFFC48B60),
    onBtn: Color(0xFF140C07),
    btnRing: Color(0xFFFFFFFF),
    waveA: Color(0x80B07850),
    waveB: Color(0xFF5C361D),
  );

  static const List<TvPalette> all = [
    obsidian,
    navy,
    anthracite,
    cinemaPurple,
    burgundy,
    amber,
    emerald,
      orange,
    brown,
];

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
