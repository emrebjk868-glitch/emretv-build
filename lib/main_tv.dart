import 'player.dart';
import 'exo.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'discover.dart';
import 'posters.dart';
import 'screens.dart';
import 'store.dart';
import 'extras.dart';
import 'tmdb.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'notify.dart';
import 'tv_theme.dart';
part 'tv_live.dart';
part 'tv_login.dart';
part 'tv_extra.dart';
part 'tv_wide.dart';
part 'tv_img.dart';
part 'tv_welcome.dart';



Color get _bg => TvTheme.p.bg;
Color get _glow => TvTheme.p.ring;
Color get _red => TvTheme.p.accent;
Color get _mark => TvTheme.p.mark;
Color get _soft => TvTheme.p.soft;
Color get _glass => TvTheme.p.glass;
BoxDecoration get _tvBgDeco => TvTheme.bgDeco;

// TV ekran olcegi: 1280 genislige gore
double _s(BuildContext c, double v) => v * MediaQuery.of(c).size.width / 1280;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  UiX.tv = true;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 220 << 20;
  PaintingBinding.instance.imageCache.maximumSize = 500;
  Store.prefs = await SharedPreferences.getInstance();
  TvTheme.load(Store.prefs);
  {
    const sk = String.fromEnvironment('SUBDL_KEY');
    const gk = String.fromEnvironment('GROQ_KEY');
    if (sk.isNotEmpty && (Store.prefs.getString('subdl_key') ?? '').isEmpty) {
      await Store.prefs.setString('subdl_key', sk);
    }
    if (gk.isNotEmpty && (Store.prefs.getString('groq_key') ?? '').isEmpty) {
      await Store.prefs.setString('groq_key', gk);
    }
  }
  HardwareKeyboard.instance.addHandler(_kb);
  Future.delayed(const Duration(seconds: 6), () async {
    try {
      await Notifier.start();
      await Notifier.check();
    } catch (_) {}
  });
  runApp(TvApp(await Store.account()));
}

// Yazi alaninda OK'a basinca ekran klavyesini ac
bool _kb(KeyEvent e) {
  if (e is! KeyDownEvent) return false;
  if (e.logicalKey != LogicalKeyboardKey.select &&
      e.logicalKey != LogicalKeyboardKey.enter) {
    return false;
  }
  final n = FocusManager.instance.primaryFocus;
  final c = n?.context;
  if ((n?.debugLabel ?? '').contains('EditableText') ||
      (c != null && c.findAncestorWidgetOfExactType<EditableText>() != null)) {
    SystemChannels.textInput.invokeMethod('TextInput.show');
  }
  return false;
}

class TvApp extends StatefulWidget {
  final Xtream? x;
  const TvApp(this.x, {super.key});
  @override
  State<TvApp> createState() => _TvAppState();
}

class _TvAppState extends State<TvApp> {
  final nav = GlobalKey<NavigatorState>();
  Timer? t;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
      navigatorKey: nav,
      title: 'EmreTV',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
          useMaterial3: true,
          snackBarTheme: SnackBarThemeData(
              behavior: SnackBarBehavior.floating,
              backgroundColor: TvTheme.p.snack,
              elevation: 0,
              insetPadding: EdgeInsets.fromLTRB(120, 0, 120, 28),
              contentTextStyle: TextStyle(color: Colors.white, fontSize: 18),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(18)),
                  side: BorderSide(color: Color(0x33FFFFFF)))),
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
              seedColor: TvTheme.p.accent, brightness: Brightness.dark),
          scaffoldBackgroundColor: _bg,
          pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: _TvFade()}),
          focusColor: TvTheme.p.accent.withAlpha(0x55),
          filledButtonTheme: FilledButtonThemeData(style: tvFocusStyle),
          outlinedButtonTheme: OutlinedButtonThemeData(style: tvFocusStyle),
          textButtonTheme: TextButtonThemeData(style: tvFocusStyle),
          iconButtonTheme: IconButtonThemeData(style: tvFocusStyle)),
      home: SplashGate(
          widget.x == null ? const TvLogin() : TvWelcome(widget.x!),
          durationMs: 2200,
          delayMs: 0,
          lite: true));
}

// ---------------------------------------------------------------- veri

class TvData {
  final Xtream x;
  late Future<List<Item>> movies, series;
  late Future<List<List<Item>>> both;
  Future<List<Item>>? _live;
  final Map<String, Future<List<Item>>> _cache = {};
  final Map<int, Future<List<Category>>> _cats = {};

  TvData(this.x) {
    _init();
  }

  void _init() {
    movies = x.items(Kind.movie);
    series = x.items(Kind.series);
    both = Future.wait<List<Item>>([movies, series]);
  }

  List<Item>? _top, _nm, _ns;
  List<Item> topM(List<Item> l) => _top ??= Xtream.topOf(l);
  List<Item> newM(List<Item> l) => _nm ??= Xtream.newestOf(l);
  List<Item> newS(List<Item> l) => _ns ??= Xtream.newestOf(l);

  /// Guncelle: tum listeleri sunucudan yeniden cek
  void reload() {
    _top = _nm = _ns = null;
    _live = null;
    _cache.clear();
    _cats.clear();
    _init();
  }

  Future<List<Item>> get live => _live ??= x.items(Kind.live);

  Future<List<Item>> cat(Kind k, String id) =>
      _cache.putIfAbsent('${k.index}:$id', () => x.items(k, id));

  Future<List<Category>> cats(Kind k) =>
      _cats.putIfAbsent(k.index, () => x.categories(k));
}

// ---------------------------------------------------------------- ortak parcalar

Widget _msg(String t) => Center(
    child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(t,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60, fontSize: 18))));

Widget _img(BuildContext c, Item i, {bool wide = false, double w = 150}) {
  Widget ph() => Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [TvTheme.p.bgTop, TvTheme.p.bgEnd])),
      child: Text(i.name,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: _s(c, 12))));
  if (i.icon.isEmpty && i.kind == Kind.live) return ph();
  if (i.kind == Kind.live) {
    return Container(
        color: const Color(0xFF1A1C24),
        padding: const EdgeInsets.all(8),
        child: tvNet(i.icon,
            fit: BoxFit.contain,
            cacheWidth: 320,
            gaplessPlayback: true,
            loadingBuilder: (c, ch, p) => p == null ? ch : const ShimmerBox(),
            errorBuilder: (_, __, ___) => ph()));
  }
  final cw = (_s(c, wide ? 300 : w) * MediaQuery.of(c).devicePixelRatio * 1.2)
      .round()
      .clamp(260, 960).toInt();
  return _TvPosterImg(i, cw, ph, key: ValueKey(i.key));
}

final Expando<List<String>> _tvLow = Expando<List<String>>();

String _tvNorm(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 97 && r <= 122 || r >= 48 && r <= 57) {
      b.writeCharCode(r);
    } else if (r >= 65 && r <= 90) {
      b.writeCharCode(r + 32);
    } else {
      switch (r) {
        case 0x130: case 0x131: case 0xEE: case 0xCE: b.write('i'); break;
        case 0x11E: case 0x11F: b.write('g'); break;
        case 0xDC: case 0xFC: b.write('u'); break;
        case 0x15E: case 0x15F: b.write('s'); break;
        case 0xD6: case 0xF6: b.write('o'); break;
        case 0xC7: case 0xE7: b.write('c'); break;
        default: break;
      }
    }
  }
  return b.toString();
}

final Map<String, Future<String>> _tvPosterCache = {};

Future<String> _tvPosterFor(String title) {
  return _tvPosterCache.putIfAbsent(title, () async {
    try {
      final k = await Store.tmdbKey();
      if (k == null || k.isEmpty) return '';
      final year = RegExp(r'\((\d{4})\)').firstMatch(title)?.group(1);
      var q = title.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ');
      q = q.replaceAll(RegExp(r'^\s*[A-Za-z]{2,3}\s*[:\-]\s+'), '');
      q = q.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (q.length < 2) return '';
      final r = (await Tmdb(k).search(q))
          .where((t) => t.posterUrl.isNotEmpty)
          .toList();
      if (r.isEmpty) return '';
      if (year != null) {
        for (final t in r) {
          if (t.year == year) return t.posterUrl;
        }
      }
      return r.first.posterUrl;
    } catch (_) {
      return '';
    }
  });
}

class _TvPosterImg extends StatefulWidget {
  final Item item;
  final int cw;
  final Widget Function() ph;
  const _TvPosterImg(this.item, this.cw, this.ph, {super.key});
  @override
  State<_TvPosterImg> createState() => _TvPosterImgState();
}

class _TvPosterImgState extends State<_TvPosterImg> {
  int _try = 0;
  String _alt = '';
  bool _looked = false;

  String get _src => _alt.isNotEmpty ? _alt : widget.item.icon;

  @override
  void initState() {
    super.initState();
    if (widget.item.icon.isEmpty) _lookup();
  }

  void _lookup() {
    if (_looked) return;
    _looked = true;
    _tvPosterFor(widget.item.title).then((u) {
      if (mounted && u.isNotEmpty) setState(() => _alt = u);
    });
  }

  void _fail() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_alt.isEmpty && _try < 1 && widget.item.icon.isNotEmpty) {
        setState(() => _try++);
      } else {
        _lookup();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final src = _src;
    if (src.isEmpty) return widget.ph();
    return tvNet(hiRes(src, widget.cw > 480 ? 'w780' : 'w500'),
        key: ValueKey('$src#$_try'),
        fit: BoxFit.cover,
        cacheWidth: widget.cw,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        loadingBuilder: (c, ch, p) => p == null ? ch : const ShimmerBox(),
        errorBuilder: (_, __, ___) {
          _fail();
          return widget.ph();
        });
  }
}

class _TvSkeleton extends StatelessWidget {
  const _TvSkeleton();
  Widget _box(double w, double h) => SizedBox(
      width: w,
      height: h,
      child: ClipRRect(
          borderRadius: BorderRadius.circular(10), child: const ShimmerBox()));
  @override
  Widget build(BuildContext context) {
    return Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _box(double.infinity, 300),
          for (var r = 0; r < 2; r++) ...[
            const SizedBox(height: 22),
            Row(children: [
              for (var k = 0; k < 6; k++) ...[
                _box(130, 190),
                const SizedBox(width: 14),
              ]
            ]),
          ],
        ]));
  }
}

class TvTile extends StatefulWidget {
  final Widget Function(BuildContext, bool) builder;
  final VoidCallback onTap;
  final VoidCallback? onFocus;
  final VoidCallback? onLong;
  final bool autofocus;
  final bool bare;
  final double scale;
  final FocusNode? focusNode;
  final Color? glowColor;
  const TvTile(
      {super.key,
      this.bare = false,
      this.focusNode,
      required this.builder,
      required this.onTap,
      this.onFocus,
      this.autofocus = false,
      this.onLong,
      this.scale = 1.08, this.glowColor});
  @override
  State<TvTile> createState() => _TvTileState();
}

class _TvTileState extends State<TvTile> {
  bool f = false;
  bool _lg = false;
  bool _sel(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.select ||
      k == LogicalKeyboardKey.enter ||
      k == LogicalKeyboardKey.numpadEnter ||
      k == LogicalKeyboardKey.gameButtonA;

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onFocusChange: (v) {
          if (!mounted) return;
          setState(() => f = v);
          if (v) widget.onFocus?.call();
                  },
        onKeyEvent: (n, e) {
          if (widget.onLong != null && _sel(e.logicalKey)) {
            if (e is KeyDownEvent) {
              _lg = false;
            } else if (e is KeyRepeatEvent) {
              if (!_lg) {
                _lg = true;
                widget.onLong!();
              }
            } else if (e is KeyUpEvent && !_lg) {
              widget.onTap();
            }
            return KeyEventResult.handled;
          }
          if (e is KeyDownEvent &&
              (e.logicalKey == LogicalKeyboardKey.select ||
                  e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter || e.logicalKey == LogicalKeyboardKey.gameButtonA || e.logicalKey == LogicalKeyboardKey.space)) {
            widget.onTap();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: RepaintBoundary(child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedScale(
                scale: f ? widget.scale : 1,
                duration: const Duration(milliseconds: 130),
                child: Container(decoration: widget.bare ? null : BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: f ? _glow : Colors.transparent, width: f ? 2 : 0), boxShadow: f ? [BoxShadow(color: _glow.withAlpha(0x38), blurRadius: 10)] : null), child: widget.builder(context, f))))),
      );
}

class TvPoster extends StatelessWidget {
  final Item item;
  final Xtream x;
  final double? w;
  final FocusNode? focusNode;
  const TvPoster(this.item, this.x, {this.w, this.focusNode, super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
      width: w ?? _s(context, 150),
      child: TvTile(
          focusNode: focusNode,
          onTap: () async {
            await openItem(context, x, item);
            Refresh.tick.value++;
          },
          builder: (c, f) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AspectRatio(
                        aspectRatio: 2 / 3,
                        child: Container(
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.transparent, width: 3)),
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: Stack(fit: StackFit.expand, children: [
                                  _img(c, item),
                                  Positioned.fill(
                                      child: IgnorePointer(
                                          child: Extras.overlay(item))),
                                  if (item.kind != Kind.live && item.score > 0)
                                    Positioned(
                                        top: 6,
                                        left: 6,
                                        child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                                color: TvTheme.p.accentDeep.withAlpha(0xCC),
                                                borderRadius:
                                                    BorderRadius.circular(8)),
                                            child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.star_rounded, size: _s(context, 12), color: const Color(0xFFFFC107)), const SizedBox(width: 3), Text(
                                                item.score.toStringAsFixed(1),
                                                style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: _s(c, 12),
                                                    fontWeight:
                                                        FontWeight.w700))]))),
                                ])))),
                    const SizedBox(height: 6),
                    Text(item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: f ? Colors.white : Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: _s(c, 13))),
                    if (item.details.isNotEmpty)
                      Text(item.details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Colors.white54, fontSize: _s(c, 11))),
                  ])));
}

class TvRow extends StatelessWidget {
  final String title;
  final List<Item> items;
    final Xtream x;
  final VoidCallback? onAll;
  const TvRow(this.title, this.items, this.x, {this.onAll, super.key});

  @override
  Widget build(BuildContext context) =>
      TvRowNav(hasHead: onAll != null, builder: (context, head) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: EdgeInsets.fromLTRB(
                _s(context, 40), _s(context, 22), 0, 0),
            child: Row(children: [
              Container(width: 4, height: _s(context, 20), color: _mark),
              const SizedBox(width: 10),
              Text(title,
                  style: TextStyle(
                      color: Colors.white,
                                            fontSize: _s(context, 22),
                      fontWeight: FontWeight.w700)),
              if (onAll != null) ...[
                const SizedBox(width: 18),
                TvTile(
                    focusNode: head,
                    scale: 1.06,
                    onTap: onAll!,
                    builder: (c, f) => Container(
                        padding: EdgeInsets.symmetric(
                            horizontal: _s(c, 14), vertical: _s(c, 5)),
                        decoration: BoxDecoration(
                            color: f ? _red : TvTheme.p.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: f ? _glow : Colors.white24)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('Tümünü Gör',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: _s(c, 14),
                                  fontWeight: FontWeight.w700)),
                          Icon(Icons.chevron_right_rounded,
                              size: _s(c, 18),
                              color: Colors.white),
                        ]))),
              ],
            ])),
        TvRowCatcher(child: SizedBox(
            height: _s(context, 150) * 1.5 + _s(context, 82),
            child: ListView.builder(
                cacheExtent: _s(context, 600),
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(
                    horizontal: _s(context, 40), vertical: _s(context, 14)),
                itemCount: items.length,
                itemBuilder: (c, i) => Padding(
                    padding: const EdgeInsets.only(right: 18),
                    child: TvPoster(items[i], x))))),
      ]));
}

class _HeroInfo {
  final String backdrop, plot, genre, year;
  const _HeroInfo(
      [this.backdrop = '', this.plot = '', this.genre = '', this.year = '']);
}

class _HeroMeta {
  final String backdrop, plot, genre, year, duration, quality;
  final double rating;
  const _HeroMeta({
    this.backdrop = '',
    this.plot = '',
    this.genre = '',
    this.year = '',
    this.duration = '',
    this.quality = '',
    this.rating = 0,
  });
}

String _fmtDur(Map<String, String> m) {
  final raw = (m['duration'] ?? '').trim();
  if (raw.isNotEmpty) {
    final parts = raw.split(':');
    if (parts.length == 3) {
      final h = int.tryParse(parts[0]) ?? 0;
      final min = int.tryParse(parts[1]) ?? 0;
      final tot = h * 60 + min;
      if (tot > 0) return '$tot dk';
    } else if (parts.length == 2) {
      final min = int.tryParse(parts[0]) ?? 0;
      if (min > 0) return '$min dk';
    } else {
      final numMatch = RegExp(r'\d+').firstMatch(raw);
      if (numMatch != null) {
        final v = int.tryParse(numMatch.group(0)!) ?? 0;
        if (v > 0 && v < 600) return '$v dk';
      }
    }
  }
  final secs = int.tryParse((m['duration_secs'] ?? '').trim()) ?? 0;
  if (secs >= 60) return '${(secs / 60).round()} dk';
  final run = RegExp(r'\d+').firstMatch((m['episode_run_time'] ?? '').trim());
  if (run != null) {
    final v = int.tryParse(run.group(0)!) ?? 0;
    if (v > 0 && v < 600) return '$v dk';
  }
  return '';
}

String _findQuality(Item item, Map<String, String> m) {
  for (final b in Extras.badges(item)) {
    final u = b.toUpperCase();
    if (u.contains('4K') || u.contains('UHD') || u.contains('2160')) return '4K';
    if (u.contains('FHD') || u.contains('1080')) return 'FHD';
    if (u.contains('HD') || u.contains('720')) return 'HD';
  }
  final hay = '${item.title} ${m['name'] ?? ''} ${m['video'] ?? ''}'.toUpperCase();
  if (RegExp(r'\b(4K|UHD|2160P?)\b').hasMatch(hay)) return '4K';
  if (RegExp(r'\b(FHD|1080P?|FULL\s*HD)\b').hasMatch(hay)) return 'FHD';
  if (RegExp(r'\b(HD|720P?)\b').hasMatch(hay)) return 'HD';
  return '';
}

double _parseRating(Item item, Map<String, String> m) {
  if (item.score > 0 && item.score < 10) return item.score;
  final r = double.tryParse((m['rating'] ?? '').replaceAll(',', '.').trim()) ?? 0;
  if (r > 0 && r < 10) return r;
  final r5 = double.tryParse((m['rating_5based'] ?? '').replaceAll(',', '.').trim()) ?? 0;
  if (r5 > 0 && r5 <= 5) return r5 * 2;
  return 0;
}

class _HeroMetaCache {
  static final Map<String, _HeroMeta> _map = {};
  static _HeroMeta? get(String key) => _map[key];

  static Future<_HeroMeta> load(Xtream x, Item item, {bool withTmdb = true}) async {
    final existing = _map[item.key];
    if (existing != null) return existing;
    var m = <String, String>{};
    try {
      m = await x.info(item);
    } catch (_) {}
    var back = RegExp(r'https?://[^,\]\s]+')
            .firstMatch(m['backdrop_path'] ?? '')
            ?.group(0) ??
        '';
    if (back.isEmpty && withTmdb) {
      try {
        final k = await Store.tmdbKey();
        if (k != null) back = await Tmdb(k).backdropByTitle(item.title);
      } catch (_) {}
    }
    final y = RegExp(r'(19|20)\d{2}')
            .firstMatch(m['releasedate'] ?? m['release_date'] ?? '')
            ?.group(0) ??
        (Extras.year(item) > 0 ? '${Extras.year(item)}' : '');
    final meta = _HeroMeta(
      backdrop: hiRes(back, 'original'),
      plot: (m['plot'] ?? m['description'] ?? '').trim(),
      genre: (m['genre'] ?? '').split(RegExp(r'[,/]')).first.trim(),
      year: y,
      duration: _fmtDur(m),
      quality: _findQuality(item, m),
      rating: _parseRating(item, m),
    );
    _map[item.key] = meta;
    return meta;
  }
}

class TvFeaturedRow extends StatefulWidget {
  final String title;
  final List<Item> items;
  final Xtream x;
  final VoidCallback? onAll;
  const TvFeaturedRow(this.title, this.items, this.x, {this.onAll, super.key});
  @override
  State<TvFeaturedRow> createState() => _TvFeaturedRowState();
}

class _TvFeaturedRowState extends State<TvFeaturedRow> {
  @override
  void initState() {
    super.initState();
    _warm();
  }

  @override
  void didUpdateWidget(covariant TvFeaturedRow old) {
    super.didUpdateWidget(old);
    _warm();
  }

  Future<void> _warm() async {
    for (final it in widget.items.take(8)) {
      if (_HeroMetaCache.get(it.key) != null) continue;
      await _HeroMetaCache.load(widget.x, it, withTmdb: false);
      if (!mounted) return;
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.items.take(12).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    final cw = _s(context, 232);
    final ch = _s(context, 131);
    return Padding(
      padding: EdgeInsets.only(top: _s(context, 18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
                _s(context, 40), 0, _s(context, 40), _s(context, 10)),
            child: Row(children: [
              Container(width: 4, height: _s(context, 20), color: _mark),
              SizedBox(width: _s(context, 10)),
              Expanded(
                  child: Text(widget.title,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: _s(context, 20),
                          fontWeight: FontWeight.w800))),
              if (widget.onAll != null)
                TvTile(
                    bare: true,
                    scale: 1.04,
                    onTap: widget.onAll!,
                    builder: (c, f) => AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        padding: EdgeInsets.symmetric(
                            horizontal: _s(c, 12), vertical: _s(c, 5)),
                        decoration: BoxDecoration(
                            color: f ? _red : Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                                color: f ? _glow : Colors.white24)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('Tümünü Gör',
                              style: TextStyle(
                                  color: f ? Colors.white : Colors.white70,
                                  fontSize: _s(c, 13),
                                  fontWeight: FontWeight.w700)),
                          Icon(Icons.chevron_right_rounded,
                              size: _s(c, 17),
                              color: f ? Colors.white : Colors.white70),
                        ]))),
            ]),
          ),
          SizedBox(
            height: ch + _s(context, 52),
            child: TvRowNav(
              builder: (c0, _) => ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: _s(context, 40)),
                itemCount: list.length,
                separatorBuilder: (_, __) => SizedBox(width: _s(context, 14)),
                itemBuilder: (c, i) {
                  final it = list[i];
                  final m = _HeroMetaCache.get(it.key);
                  final img = (m != null && m.backdrop.isNotEmpty)
                      ? m.backdrop
                      : hiRes(it.icon, 'w780');
                  final rating = (m != null && m.rating > 0) ? m.rating : it.score;
                  final yr = (m != null && m.year.isNotEmpty)
                      ? m.year
                      : (Extras.year(it) > 0 ? '${Extras.year(it)}' : '');
                  final q = (m != null && m.quality.isNotEmpty)
                      ? m.quality
                      : _findQuality(it, const {});
                  final subParts = <String>[
                    if (yr.isNotEmpty) yr,
                    if (m != null && m.genre.isNotEmpty) m.genre,
                    if (q.isNotEmpty) q,
                  ];
                  return SizedBox(
                    width: cw,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TvTile(
                          bare: true,
                          scale: 1.04,
                          onTap: () async {
                            await openItem(context, widget.x, it);
                            Refresh.tick.value++;
                          },
                          builder: (c, f) => AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            width: cw,
                            height: ch,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: f ? _glow : Colors.white12,
                                  width: f ? 2.4 : 1),
                              boxShadow: f
                                  ? [
                                      BoxShadow(
                                          color: _glow.withAlpha(0x55),
                                          blurRadius: 14,
                                          spreadRadius: 1)
                                    ]
                                  : null,
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Stack(fit: StackFit.expand, children: [
                                tvNet(img,
                                    fit: BoxFit.cover,
                                    cacheWidth: 640,
                                    errorBuilder: (_, __, ___) => ColoredBox(
                                        color: TvTheme.p.surface,
                                        child: const Center(
                                            child: Icon(Icons.movie,
                                                color: Colors.white38)))),
                                DecoratedBox(
                                    decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                      Colors.transparent,
                                      Colors.black.withAlpha(f ? 0x99 : 0x55)
                                    ]))),
                                if (rating > 0)
                                  Positioned(
                                      left: 8,
                                      top: 8,
                                      child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 7, vertical: 3),
                                          decoration: BoxDecoration(
                                              color: const Color(0xCC0B0D12),
                                              borderRadius:
                                                  BorderRadius.circular(6)),
                                          child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.star_rounded,
                                                    size: 13,
                                                    color: Color(0xFFFFC857)),
                                                const SizedBox(width: 3),
                                                Text(
                                                    rating.toStringAsFixed(1),
                                                    style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700)),
                                              ]))),
                                if (f)
                                  Center(
                                    child: Container(
                                      padding: EdgeInsets.symmetric(
                                          horizontal: _s(c, 12),
                                          vertical: _s(c, 6)),
                                      decoration: BoxDecoration(
                                          color: TvTheme.p.btn,
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          boxShadow: [
                                            BoxShadow(
                                                color: Colors.black
                                                    .withAlpha(0x88),
                                                blurRadius: 8)
                                          ]),
                                      child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.play_arrow_rounded,
                                                size: _s(c, 16),
                                                color: TvTheme.p.onBtn),
                                            const SizedBox(width: 4),
                                            Text('ŞİMDİ İZLE',
                                                style: TextStyle(
                                                    color: TvTheme.p.onBtn,
                                                    fontSize: _s(c, 11),
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: 0.4)),
                                          ]),
                                    ),
                                  ),
                              ]),
                            ),
                          ),
                        ),
                        SizedBox(height: _s(context, 7)),
                        Text(it.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: _s(context, 13.5),
                                fontWeight: FontWeight.w800)),
                        if (subParts.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(subParts.join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: Colors.white60,
                                  fontSize: _s(context, 11.5),
                                  fontWeight: FontWeight.w500)),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroMeta {
  final String backdrop, plot, genre, year, duration, quality;
  final double rating;
  const _HeroMeta({
    this.backdrop = '',
    this.plot = '',
    this.genre = '',
    this.year = '',
    this.duration = '',
    this.quality = '',
    this.rating = 0,
  });
}

String _fmtDur(Map<String, String> m) {
  final raw = (m['duration'] ?? '').trim();
  if (raw.isNotEmpty) {
    final parts = raw.split(':');
    if (parts.length == 3) {
      final h = int.tryParse(parts[0]) ?? 0;
      final min = int.tryParse(parts[1]) ?? 0;
      final tot = h * 60 + min;
      if (tot > 0) return '$tot dk';
    } else if (parts.length == 2) {
      final min = int.tryParse(parts[0]) ?? 0;
      if (min > 0) return '$min dk';
    } else {
      final numMatch = RegExp(r'\d+').firstMatch(raw);
      if (numMatch != null) {
        final v = int.tryParse(numMatch.group(0)!) ?? 0;
        if (v > 0 && v < 600) return '$v dk';
      }
    }
  }
  final secs = int.tryParse((m['duration_secs'] ?? '').trim()) ?? 0;
  if (secs >= 60) return '${(secs / 60).round()} dk';
  final run = RegExp(r'\d+').firstMatch((m['episode_run_time'] ?? '').trim());
  if (run != null) {
    final v = int.tryParse(run.group(0)!) ?? 0;
    if (v > 0 && v < 600) return '$v dk';
  }
  return '';
}

String _findQuality(Item item, Map<String, String> m) {
  for (final b in Extras.badges(item)) {
    final u = b.toUpperCase();
    if (u.contains('4K') || u.contains('UHD') || u.contains('2160')) return '4K';
    if (u.contains('FHD') || u.contains('1080')) return 'FHD';
    if (u.contains('HD') || u.contains('720')) return 'HD';
  }
  final hay = '${item.title} ${m['name'] ?? ''} ${m['video'] ?? ''}'.toUpperCase();
  if (RegExp(r'\b(4K|UHD|2160P?)\b').hasMatch(hay)) return '4K';
  if (RegExp(r'\b(FHD|1080P?|FULL\s*HD)\b').hasMatch(hay)) return 'FHD';
  if (RegExp(r'\b(HD|720P?)\b').hasMatch(hay)) return 'HD';
  return '';
}

double _parseRating(Item item, Map<String, String> m) {
  if (item.score > 0 && item.score < 10) return item.score;
  final r = double.tryParse((m['rating'] ?? '').replaceAll(',', '.').trim()) ?? 0;
  if (r > 0 && r < 10) return r;
  final r5 = double.tryParse((m['rating_5based'] ?? '').replaceAll(',', '.').trim()) ?? 0;
  if (r5 > 0 && r5 <= 5) return r5 * 2;
  return 0;
}

class _HeroMetaCache {
  static final Map<String, _HeroMeta> _map = {};
  static _HeroMeta? get(String key) => _map[key];

  static Future<_HeroMeta> load(Xtream x, Item item, {bool withTmdb = true}) async {
    final existing = _map[item.key];
    if (existing != null) return existing;
    var m = <String, String>{};
    try {
      m = await x.info(item);
    } catch (_) {}
    var back = RegExp(r'https?://[^,\]\s]+')
            .firstMatch(m['backdrop_path'] ?? '')
            ?.group(0) ??
        '';
    if (back.isEmpty && withTmdb) {
      try {
        final k = await Store.tmdbKey();
        if (k != null) back = await Tmdb(k).backdropByTitle(item.title);
      } catch (_) {}
    }
    final y = RegExp(r'(19|20)\d{2}')
            .firstMatch(m['releasedate'] ?? m['release_date'] ?? '')
            ?.group(0) ??
        (Extras.year(item) > 0 ? '${Extras.year(item)}' : '');
    final meta = _HeroMeta(
      backdrop: hiRes(back, 'original'),
      plot: (m['plot'] ?? m['description'] ?? '').trim(),
      genre: (m['genre'] ?? '').split(RegExp(r'[,/]')).first.trim(),
      year: y,
      duration: _fmtDur(m),
      quality: _findQuality(item, m),
      rating: _parseRating(item, m),
    );
    _map[item.key] = meta;
    return meta;
  }
}

class TvFeaturedRow extends StatefulWidget {
  final String title;
  final List<Item> items;
  final Xtream x;
  final VoidCallback? onAll;
  const TvFeaturedRow(this.title, this.items, this.x, {this.onAll, super.key});
  @override
  State<TvFeaturedRow> createState() => _TvFeaturedRowState();
}

class _TvFeaturedRowState extends State<TvFeaturedRow> {
  @override
  void initState() {
    super.initState();
    _warm();
  }

  @override
  void didUpdateWidget(covariant TvFeaturedRow old) {
    super.didUpdateWidget(old);
    _warm();
  }

  Future<void> _warm() async {
    for (final it in widget.items.take(8)) {
      if (_HeroMetaCache.get(it.key) != null) continue;
      await _HeroMetaCache.load(widget.x, it, withTmdb: false);
      if (!mounted) return;
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.items.take(12).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    final cw = _s(context, 232);
    final ch = _s(context, 131);
    return Padding(
      padding: EdgeInsets.only(top: _s(context, 18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
                _s(context, 40), 0, _s(context, 40), _s(context, 10)),
            child: Row(children: [
              Container(width: 4, height: _s(context, 20), color: _mark),
              SizedBox(width: _s(context, 10)),
              Expanded(
                  child: Text(widget.title,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: _s(context, 20),
                          fontWeight: FontWeight.w800))),
              if (widget.onAll != null)
                TvTile(
                    bare: true,
                    scale: 1.04,
                    onTap: widget.onAll!,
                    builder: (c, f) => AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        padding: EdgeInsets.symmetric(
                            horizontal: _s(c, 12), vertical: _s(c, 5)),
                        decoration: BoxDecoration(
                            color: f ? _red : Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                                color: f ? _glow : Colors.white24)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('Tümünü Gör',
                              style: TextStyle(
                                  color: f ? Colors.white : Colors.white70,
                                  fontSize: _s(c, 13),
                                  fontWeight: FontWeight.w700)),
                          Icon(Icons.chevron_right_rounded,
                              size: _s(c, 17),
                              color: f ? Colors.white : Colors.white70),
                        ]))),
            ]),
          ),
          SizedBox(
            height: ch + _s(context, 52),
            child: TvRowNav(
              builder: (c0, _) => ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: _s(context, 40)),
                itemCount: list.length,
                separatorBuilder: (_, __) => SizedBox(width: _s(context, 14)),
                itemBuilder: (c, i) {
                  final it = list[i];
                  final m = _HeroMetaCache.get(it.key);
                  final img = (m != null && m.backdrop.isNotEmpty)
                      ? m.backdrop
                      : hiRes(it.icon, 'w780');
                  final rating = (m != null && m.rating > 0) ? m.rating : it.score;
                  final yr = (m != null && m.year.isNotEmpty)
                      ? m.year
                      : (Extras.year(it) > 0 ? '${Extras.year(it)}' : '');
                  final q = (m != null && m.quality.isNotEmpty)
                      ? m.quality
                      : _findQuality(it, const {});
                  final subParts = <String>[
                    if (yr.isNotEmpty) yr,
                    if (m != null && m.genre.isNotEmpty) m.genre,
                    if (q.isNotEmpty) q,
                  ];
                  return SizedBox(
                    width: cw,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TvTile(
                          bare: true,
                          scale: 1.04,
                          onTap: () async {
                            await openItem(context, widget.x, it);
                            Refresh.tick.value++;
                          },
                          builder: (c, f) => AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            width: cw,
                            height: ch,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: f ? _glow : Colors.white12,
                                  width: f ? 2.4 : 1),
                              boxShadow: f
                                  ? [
                                      BoxShadow(
                                          color: _glow.withAlpha(0x55),
                                          blurRadius: 14,
                                          spreadRadius: 1)
                                    ]
                                  : null,
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Stack(fit: StackFit.expand, children: [
                                tvNet(img,
                                    fit: BoxFit.cover,
                                    cacheWidth: 640,
                                    errorBuilder: (_, __, ___) => ColoredBox(
                                        color: TvTheme.p.surface,
                                        child: const Center(
                                            child: Icon(Icons.movie,
                                                color: Colors.white38)))),
                                DecoratedBox(
                                    decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                      Colors.transparent,
                                      Colors.black.withAlpha(f ? 0x99 : 0x55)
                                    ]))),
                                if (rating > 0)
                                  Positioned(
                                      left: 8,
                                      top: 8,
                                      child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 7, vertical: 3),
                                          decoration: BoxDecoration(
                                              color: const Color(0xCC0B0D12),
                                              borderRadius:
                                                  BorderRadius.circular(6)),
                                          child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.star_rounded,
                                                    size: 13,
                                                    color: Color(0xFFFFC857)),
                                                const SizedBox(width: 3),
                                                Text(
                                                    rating.toStringAsFixed(1),
                                                    style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700)),
                                              ]))),
                                if (f)
                                  Center(
                                    child: Container(
                                      padding: EdgeInsets.symmetric(
                                          horizontal: _s(c, 12),
                                          vertical: _s(c, 6)),
                                      decoration: BoxDecoration(
                                          color: TvTheme.p.btn,
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          boxShadow: [
                                            BoxShadow(
                                                color: Colors.black
                                                    .withAlpha(0x88),
                                                blurRadius: 8)
                                          ]),
                                      child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.play_arrow_rounded,
                                                size: _s(c, 16),
                                                color: TvTheme.p.onBtn),
                                            const SizedBox(width: 4),
                                            Text('ŞİMDİ İZLE',
                                                style: TextStyle(
                                                    color: TvTheme.p.onBtn,
                                                    fontSize: _s(c, 11),
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: 0.4)),
                                          ]),
                                    ),
                                  ),
                              ]),
                            ),
                          ),
                        ),
                        SizedBox(height: _s(context, 7)),
                        Text(it.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: _s(context, 13.5),
                                fontWeight: FontWeight.w800)),
                        if (subParts.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(subParts.join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: Colors.white60,
                                  fontSize: _s(context, 11.5),
                                  fontWeight: FontWeight.w500)),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TvHero extends StatefulWidget {
  final List<Item> items;
  final Xtream x;
  final VoidCallback onReload;
  const TvHero(this.items, this.x, {required this.onReload, super.key});
  @override
  State<TvHero> createState() => _TvHeroState();
}

class _TvHeroState extends State<TvHero> {
  static final Map<String, _HeroInfo> _cache = {};
  int _idx = 0;
  bool _focused = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && !_focused && _visible()) _step(1);
    });
  }

  @override
  void didUpdateWidget(covariant TvHero old) {
    super.didUpdateWidget(old);
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    for (final item in List<Item>.of(widget.items)) {
      if (_HeroMetaCache.get(item.key) != null) continue;
      final meta = await _HeroMetaCache.load(widget.x, item);
      if (!mounted) return;
      if (meta.backdrop.isNotEmpty) {
        precacheImage(
            ResizeImage(CachedNetworkImageProvider(meta.backdrop), width: 1920),
            context,
            onError: (_, __) {});
      }
      setState(() {});
    }
  }

  bool _visible() {
    if (!TickerMode.of(context)) return false;
    final ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) return false;
    return ro.localToGlobal(Offset.zero).dy + ro.size.height > 0;
  }

  void _step(int d) {
    if (widget.items.isEmpty) return;
    setState(() => _idx = (_idx + d) % widget.items.length);
  }

  Future<void> _play(Item item) async {
    await Navigator.push(
        context, UiX.route(PlayerScreen(widget.x.url(item), item)));
    Refresh.tick.value++;
  }

  Future<void> _detail(Item item) async {
    await openItem(context, widget.x, item);
    Refresh.tick.value++;
  }

  void _showTop() => Scrollable.ensureVisible(context,
      duration: const Duration(milliseconds: 220), alignment: 0);

  Widget _button(String label, IconData icon, bool primary,
          VoidCallback onTap) =>
      TvTile(
          bare: true,
          scale: 1.05,
          onTap: onTap,
          onFocus: _showTop,
          builder: (c, f) {
            final p = TvTheme.p;
            final fg = primary ? p.onBtn : Colors.white;
            return AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: EdgeInsets.symmetric(
                    horizontal: _s(c, 24), vertical: _s(c, 11)),
                decoration: BoxDecoration(
                    color: primary
                        ? p.btn
                        : p.glass.withAlpha(f ? 0xF2 : 0xB8),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                        color: f
                            ? (primary ? p.btnRing : p.ring)
                            : (primary ? Colors.transparent : Colors.white24),
                        width: f ? 2.2 : 1.2),
                    boxShadow: (f && primary)
                        ? [BoxShadow(color: p.ring.withAlpha(0x47), blurRadius: 12)]
                        : null),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: _s(c, 20), color: fg),
                  SizedBox(width: _s(c, 8)),
                  Text(label,
                      style: TextStyle(
                          color: fg,
                          fontSize: _s(c, 15),
                          fontWeight: FontWeight.w700)),
                ]));
          });

  Widget _pill(String t) => Container(
      margin: EdgeInsets.only(right: _s(context, 8)),
      padding: EdgeInsets.symmetric(
          horizontal: _s(context, 12), vertical: _s(context, 4)),
      decoration: BoxDecoration(
          color: Colors.white12,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24)),
      child: Text(t,
          style: TextStyle(
              color: Colors.white,
              fontSize: _s(context, 12),
              fontWeight: FontWeight.w700)));

  Widget _background(Item item, _HeroMeta h) {
    // Genis gorsel yoksa posteri esnetme: sagda tam haliyle goster
    Widget poster() => item.icon.isEmpty
        ? const SizedBox.expand()
        : Align(
            alignment: Alignment.centerRight,
            child: Padding(
                padding: EdgeInsets.only(right: _s(context, 90)),
                child: tvNet(hiRes(item.icon, 'w780'),
                    fit: BoxFit.contain,
                    cacheWidth: 780,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, __, ___) => const SizedBox())));
    if (h.backdrop.isEmpty) return SizedBox.expand(child: poster());
    return tvNet(h.backdrop,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        width: double.infinity,
        height: double.infinity,
        cacheWidth: 1920,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => poster());
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final n = _idx % widget.items.length;
    final item = widget.items[n];
    final h = _HeroMetaCache.get(item.key) ?? const _HeroMeta();
    final rating = h.rating > 0 ? h.rating : item.score;
    final quality = h.quality.isNotEmpty ? h.quality : _findQuality(item, const {});
    final year = h.year.isNotEmpty ? h.year : (Extras.year(item) > 0 ? '${Extras.year(item)}' : '');
    return TvRowNav(builder: (c0, _) => SizedBox(
            height: _s(context, 360),
            child: Stack(fit: StackFit.expand, children: [
              ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.white, Colors.white, Color(0x00FFFFFF)],
                      stops: [0.0, 0.42, 1.0]).createShader(r),
                  child: Stack(fit: StackFit.expand, children: [
                    AnimatedSwitcher(
                        duration: const Duration(milliseconds: 550),
                        child: KeyedSubtree(
                      key: ValueKey(item.key),
                      child: _background(item, h))),
                    const DecoratedBox(
                        decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [
                Color(0xE6000000),
                Color(0x99000000),
                Color(0x00000000)
              ], stops: [
                      0,
                      0.38,
                      0.75
                    ]))),
                  ])),
              Positioned(
                  left: _s(context, 40),
                  top: _s(context, 56),
                  width: _s(context, 560),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('YENİ EKLENEN FİLMLER',
                            style: TextStyle(
                                color: TvTheme.p.soft,
                                fontSize: _s(context, 13),
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1)),
                        SizedBox(height: _s(context, 8)),
                        Text(item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: _s(context, 38),
                                fontWeight: FontWeight.w900,
                                height: 1.1)),
                        SizedBox(height: _s(context, 12)),
                        Wrap(
                          spacing: 0,
                          runSpacing: _s(context, 6),
                          children: [
                            if (year.isNotEmpty) _pill(year),
                            if (h.genre.isNotEmpty) _pill(h.genre),
                            if (h.duration.isNotEmpty) _pill(h.duration),
                            if (rating > 0)
                              _pill('★ ${rating.toStringAsFixed(1)}'),
                            if (quality.isNotEmpty) _pill(quality),
                          ],
                        ),
                        SizedBox(height: _s(context, 12)),
                        SizedBox(
                            height: _s(context, 46),
                            child: Text(h.plot,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: _s(context, 15)))),
                        SizedBox(height: _s(context, 16)),
                        Row(children: [
                          _button('Şimdi izle', Icons.play_arrow_rounded, true,
                              () => _play(item)),
                          SizedBox(width: _s(context, 14)),
                          Focus(
                              canRequestFocus: false,
                              skipTraversal: true,
                              onKeyEvent: (node, e) {
                                if (e is KeyDownEvent &&
                                    e.logicalKey ==
                                        LogicalKeyboardKey.arrowRight) {
                                  _step(1);
                                  return KeyEventResult.handled;
                                }
                                return KeyEventResult.ignored;
                              },
                              child: _button('Daha fazla bilgi',
                                  Icons.info_outline_rounded, false,
                                  () => _detail(item))),
                        ]),
                      ])),
              Positioned(
                  left: 0,
                  right: 0,
                  bottom: _s(context, 12),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < widget.items.length; i++)
                          Container(
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              width: _s(context, i == n ? 28 : 8),
                              height: _s(context, 8),
                              decoration: BoxDecoration(
                                  color: i == n ? _mark : Colors.white30,
                                  borderRadius: BorderRadius.circular(8)))
                      ])),
              
            ])));
  }
}

void _tvAll(BuildContext c, TvData d, Kind k, int sort) =>
    Navigator.push<void>(
        c,
        UiX.route(Scaffold(
            backgroundColor: _bg,
            body: SafeArea(child: TvGrid(d, k, sort0: sort)))));

class TvHomePage extends StatefulWidget {
  final TvData d;
  final VoidCallback? onReload;
  const TvHomePage(this.d, {this.onReload, super.key});
  @override
  State<TvHomePage> createState() => _TvHomePageState();
}

class _TvHomePageState extends State<TvHomePage> {
  int _rev = 0;

  void _reload() {
    if (widget.onReload != null) {
      widget.onReload!();
      return;
    }
    widget.d.reload();
    setState(() {
      _rev++;
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Listeler yenileniyor...'),
        duration: Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    return ListView(
      key: ValueKey(_rev),
      cacheExtent: 1200,
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        FutureBuilder<List<List<Item>>>(
          future: d.both,
          builder: (c, s) {
            if (s.connectionState != ConnectionState.done) {
              return const _TvSkeleton();
            }
            if (s.hasError || !s.hasData) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _msg('İçerikler yüklenemedi. Sağ üstteki Güncelle butonuna bas.'),
                  _tvBtn(context, 'Tekrar dene', Icons.refresh_rounded, _reload),
                ],
              );
            }
            final movies = s.data![0];
            final series = s.data![1];
            final top = d.topM(movies);
            final newMovies = d.newM(movies);
            final newSeries = d.newS(series);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (top.isNotEmpty || newMovies.isNotEmpty)
  TvHero(
                      (newMovies.isNotEmpty ? newMovies : top)
                          .where((m) => m.icon.isNotEmpty)
                          .take(5)
                          .toList(),
                      d.x,
                      onReload: _reload),
                if (Store.recent().where((i) => i.kind != Kind.live).isNotEmpty)
                  TvWideRow(
                      'İzlemeye devam et',
                      Store.recent()
                          .where((i) => i.kind != Kind.live)
                          .toList(),
                      d.x),
                if (top.isNotEmpty)
                  TvFeaturedRow('Öne Çıkanlar', top, d.x,
                      onAll: () => _tvAll(c, d, Kind.movie, 1)),
                if (newMovies.isNotEmpty)
                  TvRow('Yeni Filmler', newMovies, d.x,
                      onAll: () => _tvAll(c, d, Kind.movie, 0)),
                if (newSeries.isNotEmpty)
                  TvRow('Yeni Diziler', newSeries, d.x,
                      onAll: () => _tvAll(c, d, Kind.series, 0)),
              ],
            );
          },
        ),
      ],
    );
  }
}
class TvGrid extends StatefulWidget {
  final TvData d;
  final Kind kind;
  final int sort0;
  const TvGrid(this.d, this.kind, {this.sort0 = 0, super.key});
  @override
  State<TvGrid> createState() => _TvGridState();
}

class _TvGridState extends State<TvGrid> {
  List<Category> cats = [];
  Category? cat; // null = Tümü
    late int sort = widget.sort0;
  bool good = false, edit = false;
  static const sorts = ['Yeni', 'Puan', 'A-Z', 'Yıl'];

  @override
  void initState() {
    super.initState();
    widget.d.cats(widget.kind).then((l) {
      if (!mounted) return;
      setState(() => cats = l);
    }).catchError((_) {});
  }

  Future<void> _toggleEdit() async {
    if (!edit && !await askPin(context)) return;
    if (!mounted) return;
    setState(() {
      edit = !edit;
      if (!edit &&
          cat != null &&
          Store.hidden(widget.kind).contains(cat!.id)) {
        cat = null;
      }
    });
  }

  Future<List<Item>> get _items => cat == null
      ? (widget.kind == Kind.movie ? widget.d.movies : widget.d.series)
      : widget.d.cat(widget.kind, cat!.id);

  @override
  Widget build(BuildContext context) {
    final hid = Store.hidden(widget.kind);
    final shown =
        edit ? cats : cats.where((c) => !hid.contains(c.id)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: EdgeInsets.fromLTRB(
              _s(context, 40), _s(context, 24), 0, _s(context, 10)),
          child: Text(widget.kind == Kind.movie ? 'Filmler' : 'Diziler',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: _s(context, 28),
                  fontWeight: FontWeight.w800))),
      SizedBox(
          height: _s(context, 56),
          child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(
                  horizontal: _s(context, 40), vertical: 6),
              children: [
                _tvChip(context, edit ? 'Bitti' : 'Düzenle', _toggleEdit,
                    icon: edit ? Icons.check_rounded : Icons.tune_rounded),
                if (!edit)
                  _tvChip(context, 'Tümü', () => setState(() => cat = null),
                      on: cat == null),
                for (final k in shown)
                  _tvChip(
                      context,
                      k.name,
                      edit
                          ? () async {
                              await Store.setHidden(
                                  widget.kind, k.id, !hid.contains(k.id));
                              if (mounted) setState(() {});
                            }
                          : () => setState(() => cat = k),
                      on: !edit && cat?.id == k.id,
                      dim: edit && hid.contains(k.id),
                      icon: edit && hid.contains(k.id)
                          ? Icons.visibility_off_rounded
                          : null),
              ])),
      SizedBox(
          height: _s(context, 52),
          child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(
                  horizontal: _s(context, 40), vertical: 4),
              children: [
                for (var i = 0; i < sorts.length; i++)
                  _tvChip(context, sorts[i], () => setState(() => sort = i),
                      on: sort == i,
                      icon: i == 0 ? Icons.swap_vert_rounded : null),
                _tvChip(context, 'Puan 7+', () => setState(() => good = !good),
                    on: good, icon: Icons.star_rounded),
              ])),
      Expanded(
          child: FutureBuilder<List<Item>>(
              future: _items,
              builder: (c, s) {
                if (s.hasError) return _msg('Yüklenemedi.');
                if (!s.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                var l = List<Item>.of(s.data!);
                if (good) l = l.where((e) => e.score >= 7).toList();
                if (sort == 0) l.sort((a, b) => b.added.compareTo(a.added));
                if (sort == 1) l.sort((a, b) => b.score.compareTo(a.score));
                if (sort == 2) l.sort((a, b) => a.title.compareTo(b.title));
                if (sort == 3) {
                  l.sort((a, b) => Extras.year(b).compareTo(Extras.year(a)));
                }
                if (l.isEmpty) return _msg('Bu listede içerik yok.');
                return GridView.builder(
                    key: ValueKey('$sort$good${cat?.id}'),
                    padding: EdgeInsets.fromLTRB(
                        _s(c, 40), _s(c, 12), _s(c, 40), 40),
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: _s(c, 190),
                        mainAxisSpacing: 16,
                        crossAxisSpacing: 16,
                        childAspectRatio: 190 / (190 * 1.5 + 52)),
                    itemCount: l.length,
                    itemBuilder: (c, i) =>
                        TvPoster(l[i], widget.d.x, w: double.infinity));
              })),
    ]);
  }
}

// ---------------------------------------------------------------- arama

class TvSearch extends StatefulWidget {
  final TvData d;
  const TvSearch(this.d, {super.key});
  @override
  State<TvSearch> createState() => _TvSearchState();
}

class _TvSearchState extends State<TvSearch> {
  final c = TextEditingController();
  Timer? t;
  List<Item> res = [];
  List<TItem> tmdb = [];
  bool busy = false;
  final first = FocusNode(debugLabel: 'tv-search-first');
  late final field = FocusNode(onKeyEvent: (n, e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    if (!busy && res.isNotEmpty && first.parent != null) {
      first.requestFocus();
    } else {
      n.focusInDirection(TraversalDirection.down);
    }
    return KeyEventResult.handled;
  });

  Future<void> _submit(String v) async {
    t?.cancel();
    await _run(v);
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && res.isNotEmpty && first.parent != null) {
        first.requestFocus();
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    first.dispose();
    field.dispose();
    t?.cancel();
    c.dispose();
    super.dispose();
  }

  Future<void> _run(String raw) async {
    final q = _tvNorm(raw);
    if (q.length < 2) {
      if (mounted) setState(() {
        res = [];
        tmdb = [];
      });
      return;
    }
    if (mounted) setState(() => busy = true);
    try {
      final all = await Future.wait<List<Item>>(
          [widget.d.movies, widget.d.series, widget.d.live]);
      final out = <Item>[];
      for (final l in all) {
        final low = _tvLow[l] ??= [for (final i in l) _tvNorm(i.name)];
        for (var k = 0; k < l.length; k++) {
          if (low[k].contains(q)) out.add(l[k]);
          if (out.length >= 60) break;
        }
      }
      var tm = <TItem>[];
      if (out.isEmpty) {
        try {
          final k = await Store.tmdbKey();
          if (k != null && k.isNotEmpty) {
            tm = (await Tmdb(k).search(raw.trim()))
                .where((t) => t.posterUrl.isNotEmpty)
                .take(30)
                .toList();
          }
        } catch (_) {}
      }
      if (!mounted || _tvNorm(c.text) != q) return;
      setState(() {
        res = out;
        tmdb = tm;
        busy = false;
      });
      if (out.isNotEmpty) Extras.addQuery(raw);
    } catch (_) {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _tmdbGrid(BuildContext context) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
                padding: EdgeInsets.fromLTRB(
                    _s(context, 40), _s(context, 8), _s(context, 40), 4),
                child: Text('Listende yok. TMDB sonuçları (Fragman / detay):',
                    style: TextStyle(
                        color: Colors.white60, fontSize: _s(context, 15)))),
            Expanded(
                child: GridView.builder(
                    padding: EdgeInsets.fromLTRB(
                        _s(context, 40), _s(context, 12), _s(context, 40), 40),
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: _s(context, 190),
                        mainAxisSpacing: 16,
                        crossAxisSpacing: 16,
                        childAspectRatio: 190 / (190 * 1.5 + 52)),
                    itemCount: tmdb.length,
                    itemBuilder: (ctx, i) {
                      final t = tmdb[i];
                      return TvTile(bare: true, 
                          focusNode: i == 0 ? first : null,
                          scale: 1.06,
                          onTap: () => showTmdbDetail(ctx, widget.d.x, t),
                          builder: (c2, f) => Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                        child: Container(
                                            decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                    color: f ? TvTheme.p.ring : Colors.transparent,
                                                    width: 2)),
                                            child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                child: SizedBox.expand(
                                                    child: tvNet(
                                                        t.posterUrl,
                                                        fit: BoxFit.cover,
                                                        cacheWidth: 380,
                                                        errorBuilder: (_, __,
                                                                ___) =>
                                                            const ColoredBox(
                                                                color: Color(
                                                                    0xFF1A1C24))))))),
                                    const SizedBox(height: 6),
                                    Text(t.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontSize: _s(c2, 14),
                                            fontWeight: FontWeight.w600)),
                                    Text(
                                        [
                                          if (t.year.isNotEmpty) t.year,
                                          if (t.rating > 0)
                                            '★ ${t.rating.toStringAsFixed(1)}'
                                        ].join(' • '),
                                        style: TextStyle(
                                            color: Colors.white54,
                                            fontSize: _s(c2, 12))),
                                  ]));
                    })),
          ]);

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: EdgeInsets.fromLTRB(_s(context, 40), _s(context, 28),
                _s(context, 40), _s(context, 12)),
            child: TextField(
                focusNode: field,
                controller: c,
                style: TextStyle(fontSize: _s(context, 20)),
                textInputAction: TextInputAction.search,
                onChanged: (v) {
                  t?.cancel();
                  t = Timer(const Duration(milliseconds: 130), () => _run(v));
                },
                onEditingComplete: () =>
                    SystemChannels.textInput.invokeMethod('TextInput.hide'),
                onSubmitted: _submit,
                decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: 'Film, dizi veya kanal ara (OK ile klavyeyi aç)',
                    filled: true,
                    fillColor: const Color(0x14FFFFFF),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            BorderSide(color: TvTheme.p.ring, width: 2))))),
        Expanded(
            child: busy
                ? const Center(child: CircularProgressIndicator())
                : res.isEmpty
                    ? (c.text.trim().length < 2
                        ? Extras.recentBox((q) {
                            c.text = q;
                            _run(q);
                          }, () {
                            if (mounted) setState(() {});
                          })
                        : tmdb.isNotEmpty
                            ? _tmdbGrid(context)
                            : _msg('Sonuç bulunamadı.'))
                    : GridView.builder(
                        padding: EdgeInsets.fromLTRB(_s(context, 40),
                            _s(context, 12), _s(context, 40), 40),
                        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: _s(context, 190),
                            mainAxisSpacing: 16,
                            crossAxisSpacing: 16,
                            childAspectRatio: 190 / (190 * 1.5 + 52)),
                        itemCount: res.length,
                        itemBuilder: (ctx, i) => TvPoster(res[i], widget.d.x,
                            focusNode: i == 0 ? first : null,
                            w: double.infinity))),
      ]);
}

// ---------------------------------------------------------------- favoriler

class TvFav extends StatelessWidget {
  final Xtream x;
  const TvFav(this.x, {super.key});

  @override
  Widget build(BuildContext context) {
    final fav = Store.favorites();
    final rec = Store.recent();
    if (fav.isEmpty && rec.isEmpty) {
      return _msg(
          'Henüz favori ya da izleme geçmişi yok. Canlı TV’de kanalın sağındaki yıldıza bas.');
    }
    return ListView(
        padding: const EdgeInsets.only(top: 20, bottom: 40),
        children: [
          if (fav.isNotEmpty) ...[
            Padding(
                padding: EdgeInsets.fromLTRB(_s(context, 40), 0, 0, 0),
                child: Row(children: [
                  _tvBtn(context, 'Favorileri sırala', Icons.swap_vert_rounded,
                      () async {
                    await Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const TvFavOrder()));
                    Refresh.tick.value++;
                  }),
                ])),
            TvRow('Favoriler', fav, x),
          ],
          if (rec.isNotEmpty) ...[
            TvRow('Son izlenenler', rec, x),
            Padding(
                padding: EdgeInsets.fromLTRB(_s(context, 40), 0, 0, 0),
                child: Row(children: [
                  _tvBtn(context, 'Geçmişi temizle',
                      Icons.delete_outline_rounded, () async {
                    await Store.clearRecent();
                    Refresh.tick.value++;
                  }),
                ])),
          ],
        ]);
  }
}

// ---------------------------------------------------------------- kabuk

class TvHome extends StatefulWidget {
  final Xtream x;
  const TvHome(this.x, {super.key});
  @override
  State<TvHome> createState() => _TvHomeState();
}

class _TvHomeState extends State<TvHome> {
  int tab = 0;
  int _rev = 0;
  bool _reloading = false;
  DateTime? _lastBack;
  Timer? _tabT;
  void _focusTab(int i) {
    _tabT?.cancel();
    if (tab == i) return;
    _tabT = Timer(const Duration(milliseconds: 450), () {
      if (mounted && tab != i) setState(() => tab = i);
    });
  }
  late final TvData d = TvData(widget.x);

  void _reloadAll() {
    if (_reloading) return;
    d.reload();
    setState(() {
      _reloading = true;
      _rev++;
      _kept.remove(0);
      _kept.remove(2);
      _kept.remove(3);
      _kept.remove(4);
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Listeler yenileniyor...'),
        duration: Duration(seconds: 2)));
    d.both.then((_) {}, onError: (_) {}).whenComplete(() {
      if (mounted) setState(() => _reloading = false);
    });
  }

  void _rf() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    Refresh.tick.addListener(_rf);
  }

  @override
  void dispose() {
    Refresh.tick.removeListener(_rf);
    _tabT?.cancel();
    super.dispose();
  }
  static const _icons = [
    Icons.home_rounded,
    Icons.explore_rounded,
    Icons.live_tv_rounded,
    Icons.movie_rounded,
    Icons.video_library_rounded,
    Icons.search_rounded,
    Icons.star_rounded,
    Icons.settings_rounded
  ];
  static const _names = [
    'Ana Sayfa',
    'Keşfet',
    'Canlı TV',
    'Filmler',
    'Diziler',
    'Ara',
    'Favoriler',
    'Ayarlar'
  ];

  final Map<int, Widget> _kept = {};
  static const _keep = {0, 1, 2, 3, 4};

  Widget _pages() {
    TvLive.active.value = tab == 2;
    if (!_keep.contains(tab)) return _page();
    _kept[tab] ??= _pageAt(tab);
    return Stack(children: [
      for (final e in _kept.entries)
        Offstage(
            offstage: e.key != tab,
            child: TickerMode(
                enabled: e.key == tab,
                child: ExcludeFocus(excluding: e.key != tab, child: e.value)))
    ]);
  }

  Widget _page() => _pageAt(tab);

  Widget _pageAt(int t) {
    switch (t) {
      case 1:
        return DiscoverScreen(d.x, key: const ValueKey(1));
      case 2:
        return TvLive(d, key: ValueKey('2_$_rev'));
      case 3:
        return TvGrid(d, Kind.movie, key: ValueKey('3_$_rev'));
      case 4:
        return TvGrid(d, Kind.series, key: ValueKey('4_$_rev'));
      case 5:
        return TvSearch(d, key: const ValueKey(5));
      case 6:
        return TvFav(d.x, key: const ValueKey(6));
      case 7:
        return TvSettings(d.x, key: const ValueKey(7));
      default:
        return TvHomePage(d, onReload: _reloadAll, key: ValueKey('0_$_rev'));
    }
  }

  static const _order = [0, 2, 3, 4, 1, 5, 6, 7];

  Widget _logo(BuildContext context) => Image.asset('assets/logo.png',
      height: _s(context, 30),
      errorBuilder: (_, __, ___) => const SizedBox());

  Widget _brand(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        _logo(context),
        SizedBox(width: _s(context, 10)),
        Text('Emre',
            style: TextStyle(
                color: Colors.white,
                fontSize: _s(context, 23),
                fontWeight: FontWeight.w800)),
        Text('TV',
            style: TextStyle(
                color: _soft,
                fontSize: _s(context, 23),
                fontWeight: FontWeight.w800)),
      ]);

  Widget _navItem(BuildContext context, int i) {
    final label = (i == 6 || i == 7) ? null : _names[i];
    return Padding(
        padding: EdgeInsets.only(right: _s(context, 4)),
        child: TvTile(
            bare: true,
            scale: 1.04,
            onTap: () {
              _tabT?.cancel();
              setState(() => tab = i);
            },
            onFocus: () => _focusTab(i),
            builder: (c, f) {
              final on = tab == i;
              final fg = (on || f) ? Colors.white : const Color(0xB3FFFFFF);
              return Container(
                  padding: EdgeInsets.symmetric(
                      horizontal: _s(c, 13), vertical: _s(c, 6)),
                  decoration: BoxDecoration(
                      color: f ? _glass : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: f ? _glow.withAlpha(0xA6) : Colors.transparent,
                          width: 1.5)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      if (label == null || i == 5)
                        Icon(_icons[i], size: _s(c, 20), color: fg),
                      if (label != null && i == 5) SizedBox(width: _s(c, 6)),
                      if (label != null)
                        Text(label,
                            style: TextStyle(
                                color: fg,
                                fontSize: _s(c, 16),
                                fontWeight:
                                    on ? FontWeight.w700 : FontWeight.w400)),
                    ]),
                    SizedBox(height: _s(c, 3)),
                    AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        height: 3,
                        width: on ? _s(c, 30) : 0,
                        decoration: BoxDecoration(
                            color: _mark,
                            borderRadius: BorderRadius.circular(2))),
                  ]));
            }));
  }

  Widget _topBar(BuildContext context) => Container(
      margin: EdgeInsets.fromLTRB(
          _s(context, 28), _s(context, 10), _s(context, 28), 0),
      padding: EdgeInsets.symmetric(
          horizontal: _s(context, 20), vertical: _s(context, 4)),
      decoration: BoxDecoration(
          color: TvTheme.p.surface.withAlpha(0xE0),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white12)),
      child: Row(children: [
        _brand(context),
        SizedBox(width: _s(context, 26)),
        for (final i in _order) _navItem(context, i),
        const Spacer(),
        _reloadBtn(context),
        SizedBox(width: _s(context, 12)),
        Icon(Icons.wifi_rounded, size: _s(context, 20), color: Colors.white70),
        SizedBox(width: _s(context, 12)),
        const _TvClock(compact: true),
      ]));

  Widget _reloadBtn(BuildContext context) => TvTile(
        bare: true,
        scale: 1.04,
        onFocus: () => _tabT?.cancel(),
        onTap: _reloadAll,
        builder: (c, f) => AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: EdgeInsets.symmetric(
                horizontal: _s(c, f ? 12 : 9), vertical: _s(c, 7)),
            decoration: BoxDecoration(
                color: f ? _glass : const Color(0x14FFFFFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: f ? _glow.withAlpha(0xA6) : Colors.white12,
                    width: f ? 1.5 : 1)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _reloading
                  ? SizedBox(
                      width: _s(c, 18),
                      height: _s(c, 18),
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: _mark))
                  : Icon(Icons.refresh_rounded,
                      size: _s(c, 20),
                      color: f ? Colors.white : Colors.white70),
              AnimatedSize(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  child: f
                      ? Padding(
                          padding: EdgeInsets.only(left: _s(c, 6)),
                          child: Text(_reloading ? 'Yenileniyor' : 'Güncelle',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: _s(c, 14),
                                  fontWeight: FontWeight.w700)))
                      : const SizedBox.shrink()),
            ])));

  @override
  Widget build(BuildContext context) {
    final pages = RepaintBoundary(child: FocusTraversalGroup(child: _pages()));
    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (tab != 0) {
            _tabT?.cancel();
            setState(() => tab = 0);
            return;
          }
          final now = DateTime.now();
          if (_lastBack != null &&
              now.difference(_lastBack!) < const Duration(seconds: 2)) {
            SystemNavigator.pop();
            return;
          }
          _lastBack = now;
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Çıkmak için tekrar geri bas'),
              duration: Duration(seconds: 2)));
        },
        child: Scaffold(
            backgroundColor: _bg,
            body: Container(
                decoration: _tvBgDeco,
                child: Column(children: [
                  _topBar(context),
                  Expanded(child: pages),
                ]))));
  }
}


class _TvClock extends StatefulWidget {
  final bool compact;
  const _TvClock({this.compact = false});
  @override
  State<_TvClock> createState() => _TvClockState();
}

class _TvClockState extends State<_TvClock> {
  Timer? _t;
  DateTime _n = DateTime.now();
  static const _gun = [
    'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'
  ];
  static const _ay = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
    'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'
  ];

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 15), (_) {
      final n = DateTime.now();
      if (mounted && n.minute != _n.minute) setState(() => _n = n);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String two(int v) => v < 10 ? '0$v' : '$v';
    if (widget.compact) {
      return Text('${two(_n.hour)}:${two(_n.minute)}',
          style: TextStyle(
              color: Colors.white70,
              fontSize: _s(context, 14),
              fontWeight: FontWeight.w500));
    }
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${two(_n.hour)}:${two(_n.minute)}',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: _s(context, 30),
                  fontWeight: FontWeight.w300,
                  letterSpacing: 1)),
          Text('${_gun[_n.weekday - 1]}, ${_n.day} ${_ay[_n.month - 1]}',
              style: TextStyle(
                  color: Colors.white70, fontSize: _s(context, 13))),
        ]);
  }
}


class _TvFade extends PageTransitionsBuilder {
  const _TvFade();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context,
          Animation<double> animation, Animation<double> secondary, Widget child) =>
      child;
}
