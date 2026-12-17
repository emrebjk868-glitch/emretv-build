import shutil, time
from pathlib import Path

ROOT = Path.home() / "emretv-acik"
if not (ROOT / "lib" / "main_tv.dart").exists():
    ROOT = Path.cwd()
if not (ROOT / "lib" / "main_tv.dart").exists():
    raise SystemExit("HATA: lib/main_tv.dart bulunamadi.")

FILES = [
    "lib/main_tv.dart",
    "lib/tv_welcome.dart",
    "lib/tv_login.dart",
    "lib/tv_fancy.dart",
    "lib/tv_wide.dart",
    "lib/tv_live.dart",
]

def rep(text, old, new, label):
    if old in text:
        cnt = text.count(old)
        if cnt != 1:
            raise RuntimeError(f"[{label}] beklenen 1 eslesme, bulunan {cnt}")
        print(f"  OK: {label}")
        return text.replace(old, new, 1)
    if new in text:
        print(f"  ATLANDI (zaten uygulanmis): {label}")
        return text
    raise RuntimeError(f"[{label}] eslesme bulunamadi!")

updated = {}
for rel in FILES:
    p = ROOT / rel
    if not p.exists():
        raise SystemExit(f"HATA: {p} bulunamadi.")
    updated[rel] = p.read_text(encoding="utf-8")

# 1. lib/main_tv.dart
print(">> lib/main_tv.dart")
t = updated["lib/main_tv.dart"]

t = rep(
    t,
    """      decoration: const BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF3A1218), Color(0xFF14090B)])),""",
    """      decoration: BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [TvTheme.p.bgTop, TvTheme.p.bgEnd])),""",
    "main_tv: _img placeholder tema",
)

t = rep(
    t,
    """                        decoration: BoxDecoration(
                            color: f ? _red : const Color(0xFF1E1E28),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: f ? _red : Colors.white24)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('Tümünü Gör ›',
                              style: TextStyle(
                                  color: f ? Colors.white : Colors.white,
                                  fontSize: _s(c, 14),
                                  fontWeight: FontWeight.w700)),
                          Icon(Icons.chevron_right_rounded,
                              size: _s(c, 18),
                              color: f ? Colors.white : Colors.white),
                        ]))),""",
    """                        decoration: BoxDecoration(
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
                        ]))),""",
    "main_tv: TvRow cift ok ve tema",
)

HELPER_CODE = r"""class _HeroMeta {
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

class TvHero extends StatefulWidget {"""

t = rep(t, "class TvHero extends StatefulWidget {", HELPER_CODE, "main_tv: _HeroMetaCache + TvFeaturedRow")

t = rep(
    t,
    """  Future<void> _load() async {
    for (final item in List<Item>.of(widget.items)) {
      if (_cache.containsKey(item.key)) continue;
      var m = <String, String>{};
      try {
        m = await widget.x.info(item);
      } catch (_) {}
      var back = RegExp(r'https?://[^,\]\s]+')
              .firstMatch(m['backdrop_path'] ?? '')
              ?.group(0) ??
          '';
      if (back.isEmpty) {
        try {
          final k = await Store.tmdbKey();
          if (k != null) back = await Tmdb(k).backdropByTitle(item.title);
        } catch (_) {}
      }
      final y = RegExp(r'(19|20)\d{2}')
              .firstMatch(m['releasedate'] ?? m['release_date'] ?? '')
              ?.group(0) ??
          (Extras.year(item) > 0 ? '${Extras.year(item)}' : '');
      _cache[item.key] = _HeroInfo(
          hiRes(back, 'original'),
          m['plot'] ?? m['description'] ?? '',
          (m['genre'] ?? '').split(RegExp(r'[,/]')).first.trim(),
          y);
      if (!mounted) return;
      if (back.isNotEmpty) {
        precacheImage(
            ResizeImage(CachedNetworkImageProvider(hiRes(back, 'original')), width: 1920),
            context,
            onError: (_, __) {});
      }
      setState(() {});
    }
  }""",
    """  Future<void> _load() async {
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
  }""",
    "main_tv: TvHero _load",
)

t = rep(
    t,
    "  Widget _background(Item item, _HeroInfo h) {",
    "  Widget _background(Item item, _HeroMeta h) {",
    "main_tv: TvHero _background imza",
)

t = rep(
    t,
    """    final h = _cache[item.key] ?? const _HeroInfo();
    final badges = Extras.badges(item);""",
    """    final h = _HeroMetaCache.get(item.key) ?? const _HeroMeta();
    final rating = h.rating > 0 ? h.rating : item.score;
    final quality = h.quality.isNotEmpty ? h.quality : _findQuality(item, const {});
    final year = h.year.isNotEmpty ? h.year : (Extras.year(item) > 0 ? '${Extras.year(item)}' : '');""",
    "main_tv: TvHero build meta",
)

t = rep(
    t,
    """                        Row(children: [
                          if (h.year.isNotEmpty) _pill(h.year),
                          if (h.genre.isNotEmpty) _pill(h.genre),
                          if (item.score > 0)
                            _pill('★ ${item.score.toStringAsFixed(1)}'),
                          if (badges.isNotEmpty) _pill(badges.first),
                        ]),""",
    """                        Wrap(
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
                        ),""",
    "main_tv: TvHero pill satiri",
)

t = rep(
    t,
    """class TvHomePage extends StatefulWidget {
  final TvData d;
  const TvHomePage(this.d, {super.key});
  @override
  State<TvHomePage> createState() => _TvHomePageState();
}

class _TvHomePageState extends State<TvHomePage> {
  int _rev = 0;

  void _reload() {
    widget.d.reload();
    setState(() {
      _rev++;
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Listeler yenileniyor...'),
        duration: Duration(seconds: 2)));
  }""",
    """class TvHomePage extends StatefulWidget {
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
  }""",
    "main_tv: TvHomePage onReload",
)

t = rep(
    t,
    """            if (s.hasError || !s.hasData) {
              return _msg('İçerikler yüklenemedi. Güncelle butonuna bas.');
            }""",
    """            if (s.hasError || !s.hasData) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _msg('İçerikler yüklenemedi. Sağ üstteki Güncelle butonuna bas.'),
                  _tvBtn(context, 'Tekrar dene', Icons.refresh_rounded, _reload),
                ],
              );
            }""",
    "main_tv: TvHomePage hata durumu",
)

t = rep(
    t,
    """                if (top.isNotEmpty)
                  TvRow('En Beğenilenler', top, d.x,
                      onAll: () => _tvAll(c, d, Kind.movie, 1)),""",
    """                if (top.isNotEmpty)
                  TvFeaturedRow('Öne Çıkanlar', top, d.x,
                      onAll: () => _tvAll(c, d, Kind.movie, 1)),""",
    "main_tv: En Begenilenler -> One Cikanlar",
)

t = rep(
    t,
    """                Padding(
                    padding: EdgeInsets.fromLTRB(
                        _s(context, 40), _s(context, 24), 0, 0),
                    child: Row(children: [
                      _tvBtn(context, 'Güncelle', Icons.refresh_rounded,
                          _reload),
                    ])),
              ],
            );""",
    """              ],
            );""",
    "main_tv: alt Guncelle kaldir",
)

t = rep(
    t,
    """class _TvHomeState extends State<TvHome> {
  int tab = 0;
  Timer? _tabT;
  void _focusTab(int i) {
    _tabT?.cancel();
    if (tab == i) return;
    _tabT = Timer(const Duration(milliseconds: 450), () {
      if (mounted && tab != i) setState(() => tab = i);
    });
  }
  final ValueNotifier<bool> _open = ValueNotifier<bool>(false);
  late final TvData d = TvData(widget.x);""",
    """class _TvHomeState extends State<TvHome> {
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
  }""",
    "main_tv: _TvHomeState _reloadAll",
)

t = rep(
    t,
    """      case 2:
        return TvLive(d, key: const ValueKey(2));
      case 3:
        return TvGrid(d, Kind.movie, key: const ValueKey(3));
      case 4:
        return TvGrid(d, Kind.series, key: const ValueKey(4));
      case 5:
        return TvSearch(d, key: const ValueKey(5));
      case 6:
        return TvFav(d.x, key: const ValueKey(6));
      case 7:
        return TvSettings(d.x, key: const ValueKey(7));
      default:
        return TvHomePage(d, key: const ValueKey(0));""",
    """      case 2:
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
        return TvHomePage(d, onReload: _reloadAll, key: ValueKey('0_$_rev'));""",
    "main_tv: _pageAt ValueKey",
)

t = rep(
    t,
    """        const Spacer(),
        const _TvClock(compact: true),
        SizedBox(width: _s(context, 12)),
        Icon(Icons.wifi_rounded, size: _s(context, 20), color: Colors.white70),
      ]));""",
    """        const Spacer(),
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
            ])));""",
    "main_tv: ust bar Guncelle",
)

t = rep(
    t,
    """  @override
  Widget build(BuildContext context) {
    final pages = RepaintBoundary(child: FocusTraversalGroup(child: _pages()));
    return Scaffold(
        backgroundColor: _bg,
        body: Container(
            decoration: _tvBgDeco,
            child: Column(children: [
              _topBar(context),
              Expanded(child: pages),
            ])));
  }""",
    """  @override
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
  }""",
    "main_tv: TvHome PopScope",
)

updated["lib/main_tv.dart"] = t

# 2. lib/tv_welcome.dart
print(">> lib/tv_welcome.dart")
t = updated["lib/tv_welcome.dart"]

t = rep(t, "          color: const Color(0xFF1A1014)),", "          color: TvTheme.p.surface),", "tv_welcome: tile bg")
t = rep(
    t,
    """                  gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: f
                          ? const [Color(0xF03A0A10), Color(0xF0B0121E)]
                          : const [Color(0xCC0B0B0E), Color(0xCC14141A)]),
                  borderRadius: BorderRadius.circular(40),
                  border: Border.all(
                      color: f
                          ? TvTheme.p.soft
                          : Colors.white24,
                      width: f ? 2.5 : 1.5),
                  boxShadow: [
                    BoxShadow(
                        color: Color(f ? 0xCCE50914 : 0x00000000),
                        blurRadius: f ? 16 : 8,
                        offset: const Offset(0, 6))
                  ]),""",
    """                  gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: f
                          ? [
                              TvTheme.p.accentDeep.withAlpha(0xF0),
                              TvTheme.p.accent.withAlpha(0xF0)
                            ]
                          : [
                              TvTheme.p.bg.withAlpha(0xCC),
                              TvTheme.p.surface.withAlpha(0xCC)
                            ]),
                  borderRadius: BorderRadius.circular(40),
                  border: Border.all(
                      color: f ? TvTheme.p.ring : Colors.white24,
                      width: f ? 2.5 : 1.5),
                  boxShadow: f
                      ? [
                          BoxShadow(
                              color: TvTheme.p.accent.withAlpha(0xAA),
                              blurRadius: 16,
                              offset: const Offset(0, 6))
                        ]
                      : null),""",
    "tv_welcome: _btn tema",
)
t = rep(
    t,
    """        const ColoredBox(color: Color(0xFF050204)),
        Positioned.fill(child: _wall(context)),
        const Positioned.fill(
            child: DecoratedBox(
                decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
              Color(0xF2050204),
              Color(0xCC050204),
              Color(0x33050204)
            ])))),""",
    """        ColoredBox(color: TvTheme.p.bgEnd),
        Positioned.fill(child: _wall(context)),
        Positioned.fill(
            child: DecoratedBox(
                decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
              TvTheme.p.bgEnd.withAlpha(0xF2),
              TvTheme.p.bgEnd.withAlpha(0xCC),
              TvTheme.p.bgEnd.withAlpha(0x33)
            ])))),""",
    "tv_welcome: bg gradyan",
)
t = rep(t, "                        color: TvTheme.p.accent.withAlpha(0xFF),", "                        color: _soft,", "tv_welcome: TV logo")
t = rep(
    t,
    """              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: f
                      ? const [Color(0xF03A0A10), Color(0xF0B0121E)]
                      : const [Color(0xCC0B0B0E), Color(0xCC14141A)]),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                  color: f ? TvTheme.p.soft : Colors.white24,
                  width: f ? 2.5 : 1.5)),""",
    """              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: f
                      ? [
                          danger
                              ? const Color(0xF06B141A)
                              : TvTheme.p.accentDeep.withAlpha(0xF0),
                          danger
                              ? const Color(0xF0B71C1C)
                              : TvTheme.p.accent.withAlpha(0xF0)
                        ]
                      : [
                          TvTheme.p.bg.withAlpha(0xCC),
                          TvTheme.p.surface.withAlpha(0xCC)
                        ]),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                  color: f
                      ? (danger ? const Color(0xFFFF6B5E) : TvTheme.p.ring)
                      : Colors.white24,
                  width: f ? 2.5 : 1.5)),""",
    "tv_welcome: dialog satir",
)
t = rep(t, "      backgroundColor: const Color(0xFF121214),", "      backgroundColor: TvTheme.p.surface,", "tv_welcome: dialog bg")
updated["lib/tv_welcome.dart"] = t

# 3. lib/tv_login.dart
print(">> lib/tv_login.dart")
t = updated["lib/tv_login.dart"]
t = rep(t, "                        color: TvTheme.p.accent, width: 2)))));", "                        color: TvTheme.p.ring, width: 2)))));", "tv_login: input odak")
t = rep(
    t,
    """  @override
  Widget build(BuildContext context) => Scaffold(
      body: Center(""",
    """  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: _bg,
      body: Container(
          decoration: _tvBgDeco,
          child: Center(""",
    "tv_login: bg acilis",
)
t = rep(
    t,
    """                  Text('TV',
                      style: TextStyle(
                          color: _red,
                          fontSize: _s(context, 44),
                          fontWeight: FontWeight.w800)),""",
    """                  Text('TV',
                      style: TextStyle(
                          color: _soft,
                          fontSize: _s(context, 44),
                          fontWeight: FontWeight.w800)),""",
    "tv_login: TV logo",
)
t = rep(
    t,
    """                            gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: f
                                    ? const [Color(0xF03A0A10), Color(0xF0B0121E)]
                                    : const [Color(0xCC0B0B0E), Color(0xCC14141A)]),
                            borderRadius: BorderRadius.circular(40),
                            border: Border.all(
                                color: f ? TvTheme.p.soft : Colors.white24,
                                width: f ? 2.5 : 1.5),
                            boxShadow: [
                              BoxShadow(
                                  color: Color(f ? 0xCCE50914 : 0x00000000),
                                  blurRadius: f ? 16 : 8,
                                  offset: const Offset(0, 6))
                            ]),""",
    """                            gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: f
                                    ? [
                                        TvTheme.p.accentDeep.withAlpha(0xF0),
                                        TvTheme.p.accent.withAlpha(0xF0)
                                      ]
                                    : [
                                        TvTheme.p.bg.withAlpha(0xCC),
                                        TvTheme.p.surface.withAlpha(0xCC)
                                      ]),
                            borderRadius: BorderRadius.circular(40),
                            border: Border.all(
                                color: f ? TvTheme.p.ring : Colors.white24,
                                width: f ? 2.5 : 1.5),
                            boxShadow: f
                                ? [
                                    BoxShadow(
                                        color: TvTheme.p.accent.withAlpha(0xAA),
                                        blurRadius: 16,
                                        offset: const Offset(0, 6))
                                  ]
                                : null),""",
    "tv_login: giris butonu",
)
t = rep(t, """              ])))));""", """              ]))))));""", "tv_login: bg kapanis")
updated["lib/tv_login.dart"] = t

# 4. lib/tv_fancy.dart
print(">> lib/tv_fancy.dart")
t = updated["lib/tv_fancy.dart"]
t = rep(
    t,
    """BoxDecoration _fxLamp(bool f, double r,
        {bool strong = false, bool mark = false, bool flat = false}) =>
    BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: f
                ? const [Color(0xF03A0A10), Color(0xF0B0121E)]
                : flat
                    ? const [Color(0x14FFFFFF), Color(0x14FFFFFF)]
                    : const [Color(0xCC0B0B0E), Color(0xCC14141A)]),
        borderRadius: BorderRadius.circular(r),
        border: Border.all(
            color: f
                ? TvTheme.p.soft
                : flat
                    ? Colors.transparent
                    : mark
                        ? TvTheme.p.accent.withAlpha(0x99)
                        : strong
                            ? Colors.white38
                            : Colors.white24,
            width: f ? 2.5 : 1.5),
        boxShadow: f
            ? [
                BoxShadow(
                    color: TvTheme.p.accent.withAlpha(0xCC),
                    blurRadius: 16,
                    offset: Offset(0, 6))
              ]
            : null);
const Color _fxBg = Color(0xFF0E0506);""",
    """BoxDecoration _fxLamp(bool f, double r,
        {bool strong = false, bool mark = false, bool flat = false}) =>
    BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: f
                ? [
                    TvTheme.p.accentDeep.withAlpha(0xF0),
                    TvTheme.p.accent.withAlpha(0xF0)
                  ]
                : flat
                    ? const [Color(0x14FFFFFF), Color(0x14FFFFFF)]
                    : [
                        TvTheme.p.bg.withAlpha(0xCC),
                        TvTheme.p.surface.withAlpha(0xCC)
                      ]),
        borderRadius: BorderRadius.circular(r),
        border: Border.all(
            color: f
                ? TvTheme.p.ring
                : flat
                    ? Colors.transparent
                    : mark
                        ? TvTheme.p.mark.withAlpha(0xCC)
                        : strong
                            ? Colors.white38
                            : Colors.white24,
            width: f ? 2.5 : 1.5),
        boxShadow: f
            ? [
                BoxShadow(
                    color: TvTheme.p.accent.withAlpha(0xAA),
                    blurRadius: 16,
                    offset: const Offset(0, 6))
              ]
            : null);
Color get _fxBg => TvTheme.p.bg;""",
    "tv_fancy: _fxLamp ve _fxBg",
)
t = rep(
    t,
    """          const Positioned.fill(
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [Color(0xF20B0B0F), Color(0xB80B0B0F)])))),""",
    """          Positioned.fill(
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                TvTheme.p.bg.withAlpha(0xF2),
                TvTheme.p.bg.withAlpha(0xB8)
              ])))),""",
    "tv_fancy: detay gradyan",
)
t = rep(
    t,
    """                  ? const ColoredBox(
                      color: Color(0xFF1A1C24),
                      child: Center(child: Icon(Icons.movie, size: 48)))""",
    """                  ? ColoredBox(
                      color: TvTheme.p.surface,
                      child: const Center(child: Icon(Icons.movie, size: 48)))""",
    "tv_fancy: poster yedek 1",
)
t = rep(
    t,
    """                      errorBuilder: (_, __, ___) => const ColoredBox(
                          color: Color(0xFF1A1C24),
                          child: Center(child: Icon(Icons.movie, size: 48)))))));""",
    """                      errorBuilder: (_, __, ___) => ColoredBox(
                          color: TvTheme.p.surface,
                          child: const Center(child: Icon(Icons.movie, size: 48)))))));""",
    "tv_fancy: poster yedek 2",
)
updated["lib/tv_fancy.dart"] = t

# 5. lib/tv_wide.dart
print(">> lib/tv_wide.dart")
t = updated["lib/tv_wide.dart"]
t = rep(
    t,
    "                        Container(width: 4, height: _s(context, 20), color: _red),",
    "                        Container(width: 4, height: _s(context, 20), color: _mark),",
    "tv_wide: cizgi _mark",
)
t = rep(
    t,
    """        .where((s) =>
            s.mounted &&
            s.node.context != null &&
            s.node.traversalDescendants.isNotEmpty)""",
    """        .where((s) =>
            s.mounted &&
            s.node.context != null &&
            TickerMode.of(s.node.context!) &&
            s.node.traversalDescendants.isNotEmpty)""",
    "tv_wide: gizli sekme korumasi",
)
updated["lib/tv_wide.dart"] = t

# 6. lib/tv_live.dart
print(">> lib/tv_live.dart")
t = updated["lib/tv_live.dart"]
t = rep(
    t,
    """                            border: Border.all(
                                color: f ? _red : Colors.transparent,
                                width: 2)),""",
    """                            border: Border.all(
                                color: f ? _glow : Colors.transparent,
                                width: 2)),""",
    "tv_live: onizleme cerceve",
)
t = rep(
    t,
    """    return Scaffold(
        backgroundColor: Colors.black,
        body: Focus(""",
    """    return PopScope(
        canPop: !_drawer,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _drawer && mounted) {
            setState(() => _drawer = false);
          }
        },
        child: Scaffold(
            backgroundColor: Colors.black,
            body: Focus(""",
    "tv_live: PopScope acilis",
)
t = rep(
    t,
    """            ])));
  }
}

class _TiviClock extends StatefulWidget {""",
    """            ]))));
  }
}

class _TiviClock extends StatefulWidget {""",
    "tv_live: PopScope kapanis",
)
updated["lib/tv_live.dart"] = t

bak = ROOT.parent / f"emretv_tam_yedek_{time.strftime('%Y%m%d_%H%M%S')}"
bak.mkdir(parents=True, exist_ok=True)
for rel, content in updated.items():
    src = ROOT / rel
    dst = bak / rel
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, dst)
    src.write_text(content, encoding="utf-8")

print(f"\nTAMAM! Yedek: {bak}")
