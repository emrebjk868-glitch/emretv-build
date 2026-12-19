// EmreTV - Netflix tarzı canlı tam ekran film / dizi detay ekranı
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'store.dart';
import 'tmdb.dart';
import 'tv_theme.dart';
import 'api.dart';
import 'extras.dart';

final Map<String, String> _nxBackCache = {};
final Map<String, String> _nxLogoCache = {};

void _nxCapCache(Map<String, String> m, int max) {
  while (m.length > max) {
    m.remove(m.keys.first);
  }
}

String _nxUpgradeTmdb(String u, String size) {
  if (!u.contains('image.tmdb.org/t/p/')) return u;
  return u.replaceFirst(RegExp(r'/t/p/(?:w\d+|original)/'), '/t/p/$size/');
}

String _nxCleanQuery(String raw) {
  var q = raw.split(RegExp(r'\s*[-–]\s*S\d{1,2}\s*E\d{1,3}', caseSensitive: false)).first;
  q = q.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ');
  q = q.replaceAll(RegExp(r'^\s*[A-Za-z]{2,3}\s*[:\-]\s+'), '');
  return q.replaceAll(RegExp(r'\s+'), ' ').trim();
}

Future<String?> _nxTmdbKey() async {
  var k = await Store.tmdbKey();
  if (k == null || k.trim().isEmpty) {
    const e = String.fromEnvironment('TMDB_KEY');
    k = e.isEmpty ? null : e;
  }
  return k?.trim();
}

String _nxFmtPos(int s) {
  final h = s ~/ 3600;
  final m = (s ~/ 60) % 60;
  final sec = s % 60;
  return '$h:${'$m'.padLeft(2, '0')}:${'$sec'.padLeft(2, '0')}';
}

String _nxFmtLeft(int pos, int dur) {
  if (dur > pos && pos > 0) {
    final leftMin = ((dur - pos) / 60).ceil();
    if (leftMin >= 60) {
      final h = leftMin ~/ 60;
      final m = leftMin % 60;
      return m > 0 ? '$h sa. $m dk. kaldı' : '$h sa. kaldı';
    }
    return '$leftMin dk. kaldı';
  }
  return pos > 10 ? _nxFmtPos(pos) : '';
}

class TvNetflixDetail extends StatefulWidget {
  final Item item;
  final bool series, episode;
  final Future<Map<String, String>> info;
  final Future<Map<String, List<Item>>> seasons;
  final void Function(Item, bool) onPlay;
  final VoidCallback onTrailer;
  final Future<dynamic> Function() onFav;

  const TvNetflixDetail({
    required this.item,
    required this.series,
    required this.episode,
    required this.info,
    required this.seasons,
    required this.onPlay,
    required this.onTrailer,
    required this.onFav,
    super.key,
  });

  @override
  State<TvNetflixDetail> createState() => _TvNetflixDetailState();
}

class _TvNetflixDetailState extends State<TvNetflixDetail> {
  final ScrollController _sc = ScrollController();
  Map<String, List<Item>>? _sea;
  bool _seaErr = false;
  String? _sel;
  String _backUrl = '';
  String _logoUrl = '';
  bool _logoChecked = false;
  bool _favBusy = false;

  @override
  void initState() {
    super.initState();
    final k = widget.item.key;
    final cb = _nxBackCache[k];
    if (cb != null) _backUrl = cb;
    final cl = _nxLogoCache[k];
    if (cl != null) {
      _logoUrl = cl;
      _logoChecked = true;
    }

    _resolveBackdrop();
    if (!_logoChecked) _resolveLogo();

    if (widget.series) {
      widget.seasons.then((m) {
        if (!mounted) return;
        final keys = _sortedKeys(m);
        setState(() {
          _sea = m;
          _sel = keys.isEmpty ? null : keys.first;
        });
      }).catchError((_) {
        if (mounted) setState(() => _seaErr = true);
      });
    }
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  Future<void> _resolveBackdrop() async {
    final key = widget.item.key;
    var url = _nxBackCache[key] ?? '';
    if (url.isEmpty) {
      try {
        final m = await widget.info;
        final raw = RegExp(r'https?://[^,\]\s"]+')
            .firstMatch(m['backdrop_path'] ?? '')
            ?.group(0) ?? '';
        if (raw.isNotEmpty) {
          url = _nxUpgradeTmdb(raw, 'w1280');
        }
      } catch (_) {}
    }
    if (url.isEmpty && !widget.series && !widget.episode) {
      try {
        final tk = await _nxTmdbKey();
        if (tk != null && tk.isNotEmpty) {
          final b = await Tmdb(tk)
              .backdropByTitle(widget.item.title)
              .timeout(const Duration(seconds: 6));
          if (b.isNotEmpty) url = _nxUpgradeTmdb(b, 'w1280');
        }
      } catch (_) {}
    }
    if (url.isNotEmpty) {
      _nxBackCache[key] = url;
      _nxCapCache(_nxBackCache, 120);
      if (mounted && _backUrl != url) {
        setState(() => _backUrl = url);
      }
    }
  }

  Future<void> _resolveLogo() async {
    final key = widget.item.key;
    try {
      final tk = await _nxTmdbKey();
      final q = _nxCleanQuery(widget.item.title);
      if (tk != null && tk.isNotEmpty && q.length > 1) {
        final u = await Tmdb(tk)
            .logoByTitle(q, widget.series || widget.episode)
            .timeout(const Duration(seconds: 6));
        final found = (u ?? '').trim();
        _nxLogoCache[key] = found;
        _nxCapCache(_nxLogoCache, 120);
        if (mounted) {
          setState(() {
            _logoUrl = found;
            _logoChecked = true;
          });
        }
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _logoChecked = true);
  }

  List<String> _sortedKeys(Map<String, List<Item>> m) {
    final k = m.keys.toList();
    k.sort((a, b) {
      final x = int.tryParse(a), y = int.tryParse(b);
      if (x != null && y != null) return x.compareTo(y);
      return a.compareTo(b);
    });
    return k;
  }

  String _first4(String s) {
    final m = RegExp(r'(19|20)\d{2}').firstMatch(s);
    return m == null ? '' : m.group(0)!;
  }

  String _durLabel(Map<String, String> m) {
    final p = (m['duration'] ?? '').trim().split(':');
    if (p.length == 3) {
      final h = int.tryParse(p[0]) ?? 0;
      final mi = int.tryParse(p[1]) ?? 0;
      if (h > 0) return mi > 0 ? '$h sa $mi dk' : '$h sa';
      if (mi > 0) return '$mi dk';
    }
    final r = int.tryParse(m['episode_run_time'] ?? '') ?? 0;
    return r > 0 ? '$r dk' : '';
  }

  Item? _resumeEp() {
    final m = _sea;
    if (m == null) return null;
    Item? first, last;
    for (final k in _sortedKeys(m)) {
      for (final e in m[k]!) {
        first ??= e;
        if (Store.position(e) > 10) last = e;
      }
    }
    return last ?? first;
  }

  double _progOf(Item it) {
    final pos = Store.position(it);
    final dur = Store.duration(it);
    if (dur > 0 && pos > 0) return (pos / dur).clamp(0.0, 1.0);
    final ex = Extras.progress(it);
    return ex > 0 ? ex.clamp(0.0, 1.0) : 0.0;
  }

  void _scrollTop() {
    if (_sc.hasClients && _sc.offset > 0) {
      _sc.animateTo(
        0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.item;
    final p = TvTheme.p;
    final mq = MediaQuery.of(context);
    final w = mq.size.width;
    final h = mq.size.height;
    double s(double v) => v * w / 1280.0;

    final heroH = widget.series ? h * 0.78 : h;
    final bgUrl = _backUrl.isNotEmpty ? _backUrl : i.icon;
    final isBackdrop = _backUrl.isNotEmpty;

    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1) Keskin tam ekran backdrop (çamurlu perde ve ağır blur yok)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: h,
            child: RepaintBoundary(
              child: bgUrl.isEmpty
                  ? DecoratedBox(decoration: TvTheme.bgDeco)
                  : Image.network(
                      bgUrl,
                      fit: BoxFit.cover,
                      alignment: isBackdrop
                          ? const Alignment(0.35, -0.15)
                          : const Alignment(0.65, -0.20),
                      cacheWidth: isBackdrop ? 1280 : 720,
                      filterQuality: FilterQuality.medium,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) {
                        if (isBackdrop && i.icon.isNotEmpty) {
                          return Image.network(
                            i.icon,
                            fit: BoxFit.cover,
                            alignment: const Alignment(0.65, -0.20),
                            cacheWidth: 720,
                            errorBuilder: (_, __, ___) =>
                                DecoratedBox(decoration: TvTheme.bgDeco),
                          );
                        }
                        return DecoratedBox(decoration: TvTheme.bgDeco);
                      },
                    ),
            ),
          ),

          // 2) Sadece sol yazı sütununa hedefli yumuşak karartma (sağ taraf canlı kalır)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: const [0.0, 0.34, 0.58, 0.85],
                    colors: [
                      p.bg.withAlpha(0xFA),
                      p.bg.withAlpha(0xDC),
                      p.bg.withAlpha(0x48),
                      const Color(0x00000000),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 3) Alt ve üst kenar yumuşak geçişleri
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    stops: widget.series
                        ? const [0.0, 0.24, 0.52, 0.88, 1.0]
                        : const [0.0, 0.16, 0.42, 0.88, 1.0],
                    colors: [
                      p.bg.withAlpha(0xFC),
                      p.bg.withAlpha(widget.series ? 0xD0 : 0x99),
                      const Color(0x00000000),
                      const Color(0x00000000),
                      p.bg.withAlpha(0x5A),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 4) İçerik alanı
          Positioned.fill(
            child: SingleChildScrollView(
              controller: _sc,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: w,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: heroH),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          s(56),
                          s(28),
                          s(56),
                          widget.series ? s(22) : s(52),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Üst satır: sade geri butonu
                            _NxCircleBtn(
                              icon: Icons.arrow_back_rounded,
                              size: s(42),
                              iconSize: s(22),
                              onTap: () => Navigator.maybePop(context),
                              onFocus: _scrollTop,
                            ),
                            SizedBox(height: widget.series ? s(26) : s(48)),
                            // Alt-sol hero bloğu (dikey afiş kutusu yok)
                            _buildHeroInfo(context, i, s, p),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (widget.series) _buildSeasonsSection(context, i, s, p),
                  SizedBox(height: widget.series ? s(40) : 0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroInfo(
    BuildContext context,
    Item i,
    double Function(double) s,
    TvPalette p,
  ) {
    final target = widget.series ? (_resumeEp() ?? i) : i;
    final pos = Store.position(target);
    final durSec = Store.duration(target);
    final hasResume = pos > 10;
    final prog = _progOf(target);
    final fav = Store.isFavorite(i);
    final kindLabel = widget.episode
        ? 'BÖLÜM'
        : (widget.series ? 'DİZİ' : 'FİLM');

    final primaryText = widget.series
        ? (hasResume ? 'Devam et' : 'İzle')
        : (hasResume ? 'Devam et (${_nxFmtPos(pos)})' : 'İzle');

    VoidCallback? primaryAction;
    if (widget.series) {
      final ep = _resumeEp();
      primaryAction = ep == null ? null : () => widget.onPlay(ep, false);
    } else {
      primaryAction = () => widget.onPlay(i, false);
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: s(640)),
      child: FutureBuilder<Map<String, String>>(
        future: widget.info,
        builder: (_, sn) {
          final m = sn.data ?? const <String, String>{};
          final yrInt = Extras.year(i);
          final year = yrInt > 0
              ? '$yrInt'
              : _first4('${m['releasedate'] ?? m['releaseDate'] ?? ''}');
          final durTxt = _durLabel(m);
          final genres = (m['genre'] ?? '')
              .split(RegExp(r'[,/]'))
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .take(3)
              .toList();
          var score = i.score.toDouble();
          if (score <= 0) {
            final r = double.tryParse(m['rating'] ?? '') ?? 0;
            if (r > 0 && r <= 10) score = r;
          }
          final plot = (m['plot'] ?? '').trim();
          final dir = (m['director'] ?? '').trim();
          final castShort = (m['cast'] ?? '')
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .take(3)
              .join(', ');
          final creditsParts = <String>[
            if (dir.isNotEmpty) 'Yönetmen: $dir',
            if (castShort.isNotEmpty) 'Oyuncular: $castShort',
          ];
          final badges = Extras.badges(i).take(3).toList();
          final leftInfo = _nxFmtLeft(pos, durSec);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Sade EmreTV tür etiketi (Netflix N logosu yok)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: s(4),
                    height: s(14),
                    decoration: BoxDecoration(
                      color: p.mark,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  SizedBox(width: s(8)),
                  Text(
                    'EmreTV  •  $kindLabel',
                    style: TextStyle(
                      color: Colors.white.withAlpha(0xD8),
                      fontSize: s(12.5),
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                    ),
                  ),
                ],
              ),
              SizedBox(height: s(12)),

              // Başlık logosu (TMDB) veya büyük sinematik başlık
              if (_logoUrl.isNotEmpty)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: widget.series ? s(104) : s(124),
                    maxWidth: s(470),
                  ),
                  child: Image.network(
                    _logoUrl,
                    fit: BoxFit.contain,
                    alignment: Alignment.centerLeft,
                    cacheWidth: 520,
                    gaplessPlayback: true,
                    errorBuilder: (_, __, ___) => _titleText(widget.episode ? i.name : i.title, s),
                  ),
                )
              else
                _titleText(widget.episode ? i.name : i.title, s),

              SizedBox(height: s(14)),

              // Tek satır meta + şeffaf cam tür etiketleri
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: s(8),
                runSpacing: s(8),
                children: [
                  if (score > 0) ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star_rounded, color: p.mark, size: s(18)),
                        SizedBox(width: s(4)),
                        Text(
                          score.toStringAsFixed(1),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: s(15),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    _dot(s),
                  ],
                  if (year.isNotEmpty) ...[
                    Text(
                      year,
                      style: TextStyle(
                        color: Colors.white.withAlpha(0xE0),
                        fontSize: s(14.5),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (durTxt.isNotEmpty) _dot(s),
                  ],
                  if (durTxt.isNotEmpty)
                    Text(
                      durTxt,
                      style: TextStyle(
                        color: Colors.white.withAlpha(0xE0),
                        fontSize: s(14.5),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  for (final g in genres) _glassChip(g, s, p),
                  for (final b in badges) _glassChip(b, s, p, highlight: true),
                ],
              ),

              if (plot.isNotEmpty) ...[
                SizedBox(height: s(14)),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: s(560)),
                  child: Text(
                    plot,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withAlpha(0xDE),
                      fontSize: s(15),
                      height: 1.42,
                      shadows: const [
                        Shadow(color: Color(0xAA000000), blurRadius: 8),
                      ],
                    ),
                  ),
                ),
              ],

              if (creditsParts.isNotEmpty) ...[
                SizedBox(height: s(10)),
                Text(
                  creditsParts.join('   •   '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withAlpha(0x9E),
                    fontSize: s(12.5),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],

              if (hasResume || prog > 0) ...[
                SizedBox(height: s(16)),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: s(380)),
                  child: Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: prog > 0 ? prog : 0.04,
                            minHeight: s(4),
                            color: p.mark,
                            backgroundColor: Colors.white.withAlpha(0x38),
                          ),
                        ),
                      ),
                      if (leftInfo.isNotEmpty) ...[
                        SizedBox(width: s(12)),
                        Text(
                          leftInfo,
                          style: TextStyle(
                            color: p.soft,
                            fontSize: s(12.5),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              SizedBox(height: s(20)),

              // Tema uyumlu hap buton satırı
              Wrap(
                spacing: s(12),
                runSpacing: s(10),
                children: [
                  _NxBtn(
                    label: primaryText,
                    icon: Icons.play_arrow_rounded,
                    primary: true,
                    autofocus: true,
                    s: s,
                    onTap: primaryAction,
                    onFocus: _scrollTop,
                  ),
                  if (hasResume)
                    _NxBtn(
                      label: 'Baştan başlat',
                      icon: Icons.replay_rounded,
                      s: s,
                      onTap: widget.series
                          ? (primaryAction == null
                              ? null
                              : () {
                                  final ep = _resumeEp();
                                  if (ep != null) widget.onPlay(ep, true);
                                })
                          : () => widget.onPlay(i, true),
                      onFocus: _scrollTop,
                    ),
                  if (!widget.episode)
                    _NxBtn(
                      label: 'Fragman',
                      icon: Icons.smart_display_outlined,
                      s: s,
                      onTap: widget.onTrailer,
                      onFocus: _scrollTop,
                    ),
                  if (!widget.episode)
                    _NxBtn(
                      label: fav ? 'Favoride' : 'Favori',
                      icon: fav ? Icons.star_rounded : Icons.star_border_rounded,
                      iconColor: fav ? p.mark : null,
                      s: s,
                      onTap: _favBusy
                          ? null
                          : () async {
                              _favBusy = true;
                              try {
                                await widget.onFav();
                              } finally {
                                _favBusy = false;
                                if (mounted) setState(() {});
                              }
                            },
                      onFocus: _scrollTop,
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _titleText(String text, double Function(double) s) => Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: Colors.white,
          fontSize: s(42),
          fontWeight: FontWeight.w900,
          height: 1.06,
          letterSpacing: -0.5,
          shadows: const [
            Shadow(color: Color(0xBB000000), blurRadius: 16, offset: Offset(0, 3)),
          ],
        ),
      );

  Widget _dot(double Function(double) s) => Text(
        '•',
        style: TextStyle(color: Colors.white38, fontSize: s(14)),
      );

  Widget _glassChip(
    String label,
    double Function(double) s,
    TvPalette p, {
    bool highlight = false,
  }) =>
      Container(
        padding: EdgeInsets.symmetric(horizontal: s(11), vertical: s(4)),
        decoration: BoxDecoration(
          color: highlight
              ? p.accentDeep.withAlpha(0x88)
              : Colors.white.withAlpha(0x1C),
          borderRadius: BorderRadius.circular(s(14)),
          border: Border.all(
            color: highlight
                ? p.mark.withAlpha(0x88)
                : Colors.white.withAlpha(0x30),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: highlight ? p.soft : Colors.white.withAlpha(0xEA),
            fontSize: s(12),
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Widget _buildSeasonsSection(
    BuildContext context,
    Item seriesItem,
    double Function(double) s,
    TvPalette p,
  ) {
    if (_seaErr) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: s(56), vertical: s(20)),
        child: Text(
          'Bölümler yüklenemedi.',
          style: TextStyle(color: Colors.white60, fontSize: s(15)),
        ),
      );
    }
    final sea = _sea;
    if (sea == null) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: s(56), vertical: s(24)),
        child: Row(
          children: [
            SizedBox(
              width: s(18),
              height: s(18),
              child: CircularProgressIndicator(strokeWidth: 2, color: p.mark),
            ),
            SizedBox(width: s(12)),
            Text(
              'Bölümler yükleniyor...',
              style: TextStyle(color: Colors.white60, fontSize: s(14)),
            ),
          ],
        ),
      );
    }
    final keys = _sortedKeys(sea);
    if (keys.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: s(56), vertical: s(20)),
        child: Text(
          'Bu dizide bölüm bulunamadı.',
          style: TextStyle(color: Colors.white60, fontSize: s(15)),
        ),
      );
    }
    final cur = _sel != null && sea.containsKey(_sel) ? _sel! : keys.first;
    final eps = sea[cur] ?? const <Item>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: s(56)),
          child: Row(
            children: [
              Container(width: 4, height: s(18), color: p.mark),
              SizedBox(width: s(10)),
              Text(
                'Bölümler',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: s(19),
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(width: s(20)),
              Expanded(
                child: SizedBox(
                  height: s(38),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: keys.length,
                    separatorBuilder: (_, __) => SizedBox(width: s(8)),
                    itemBuilder: (_, idx) {
                      final sk = keys[idx];
                      final active = sk == cur;
                      return _NxSeasonTab(
                        label: 'Sezon $sk',
                        active: active,
                        s: s,
                        onTap: () => setState(() => _sel = sk),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: s(16)),
        SizedBox(
          height: s(208),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            cacheExtent: s(600),
            padding: EdgeInsets.symmetric(horizontal: s(56), vertical: s(4)),
            itemCount: eps.length,
            separatorBuilder: (_, __) => SizedBox(width: s(14)),
            itemBuilder: (_, idx) {
              final ep = eps[idx];
              final epPos = Store.position(ep);
              final epDur = Store.duration(ep);
              final epProg = _progOf(ep);
              final thumb = ep.icon.isNotEmpty
                  ? ep.icon
                  : (_backUrl.isNotEmpty ? _backUrl : seriesItem.icon);
              return _NxEpCard(
                item: ep,
                thumb: thumb,
                prog: epProg,
                sub: _nxFmtLeft(epPos, epDur),
                s: s,
                onTap: () => widget.onPlay(ep, false),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _NxCircleBtn extends StatefulWidget {
  final IconData icon;
  final double size;
  final double iconSize;
  final VoidCallback onTap;
  final VoidCallback? onFocus;
  const _NxCircleBtn({
    required this.icon,
    required this.size,
    required this.iconSize,
    required this.onTap,
    this.onFocus,
  });

  @override
  State<_NxCircleBtn> createState() => _NxCircleBtnState();
}

class _NxCircleBtnState extends State<_NxCircleBtn> {
  bool _f = false;

  @override
  Widget build(BuildContext context) {
    final p = TvTheme.p;
    return Focus(
      onFocusChange: (v) {
        if (mounted) setState(() => _f = v);
        if (v) widget.onFocus?.call();
      },
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent &&
            (e.logicalKey == LogicalKeyboardKey.select ||
                e.logicalKey == LogicalKeyboardKey.enter ||
                e.logicalKey == LogicalKeyboardKey.gameButtonA)) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _f ? 1.12 : 1.0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _f ? p.btn : p.hudA.withAlpha(0xB8),
              border: Border.all(
                color: _f ? p.btnRing : Colors.white.withAlpha(0x38),
                width: _f ? 1.8 : 1.0,
              ),
              boxShadow: _f
                  ? [BoxShadow(color: p.accent.withAlpha(0x88), blurRadius: 14)]
                  : null,
            ),
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: _f ? p.onBtn : Colors.white.withAlpha(0xE8),
            ),
          ),
        ),
      ),
    );
  }
}

class _NxBtn extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color? iconColor;
  final bool primary;
  final bool autofocus;
  final double Function(double) s;
  final VoidCallback? onTap;
  final VoidCallback? onFocus;
  const _NxBtn({
    required this.label,
    required this.icon,
    required this.s,
    this.iconColor,
    this.primary = false,
    this.autofocus = false,
    this.onTap,
    this.onFocus,
  });

  @override
  State<_NxBtn> createState() => _NxBtnState();
}

class _NxBtnState extends State<_NxBtn> {
  bool _f = false;

  @override
  Widget build(BuildContext context) {
    final p = TvTheme.p;
    final s = widget.s;
    final disabled = widget.onTap == null;
    final isSolid = widget.primary && (_f || !disabled);
    final bg = _f
        ? (widget.primary ? p.btn : p.hudB.withAlpha(0xEE))
        : (widget.primary
            ? p.btn.withAlpha(disabled ? 0x55 : 0xCC)
            : Colors.white.withAlpha(0x1E));
    final fg = isSolid ? p.onBtn : Colors.white.withAlpha(disabled ? 0x66 : 0xF0);
    final borderColor = _f
        ? (widget.primary ? p.btnRing : p.ring)
        : (widget.primary
            ? p.mark.withAlpha(0x90)
            : Colors.white.withAlpha(0x36));

    return Focus(
      autofocus: widget.autofocus,
      onFocusChange: (v) {
        if (mounted) setState(() => _f = v);
        if (v) widget.onFocus?.call();
      },
      onKeyEvent: (_, e) {
        if (!disabled &&
            e is KeyDownEvent &&
            (e.logicalKey == LogicalKeyboardKey.select ||
                e.logicalKey == LogicalKeyboardKey.enter ||
                e.logicalKey == LogicalKeyboardKey.gameButtonA)) {
          widget.onTap?.call();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _f ? 1.06 : 1.0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: EdgeInsets.symmetric(horizontal: s(22), vertical: s(12)),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(s(28)),
              border: Border.all(color: borderColor, width: _f ? 2.0 : 1.1),
              boxShadow: _f
                  ? [
                      BoxShadow(
                        color: p.accent.withAlpha(0x88),
                        blurRadius: 20,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  widget.icon,
                  size: s(20),
                  color: (!_f && widget.iconColor != null)
                      ? widget.iconColor
                      : fg,
                ),
                SizedBox(width: s(8)),
                Text(
                  widget.label,
                  style: TextStyle(
                    color: fg,
                    fontSize: s(15),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NxSeasonTab extends StatefulWidget {
  final String label;
  final bool active;
  final double Function(double) s;
  final VoidCallback onTap;
  const _NxSeasonTab({
    required this.label,
    required this.active,
    required this.s,
    required this.onTap,
  });

  @override
  State<_NxSeasonTab> createState() => _NxSeasonTabState();
}

class _NxSeasonTabState extends State<_NxSeasonTab> {
  bool _f = false;

  @override
  Widget build(BuildContext context) {
    final p = TvTheme.p;
    final s = widget.s;
    final bg = widget.active
        ? p.btn
        : (_f ? p.hudB.withAlpha(0xEC) : Colors.white.withAlpha(0x16));
    final fg = widget.active ? p.onBtn : Colors.white.withAlpha(0xEC);

    return Focus(
      onFocusChange: (v) {
        if (mounted) setState(() => _f = v);
        if (v) {
          Scrollable.ensureVisible(
            context,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: 0.15,
          );
        }
      },
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent &&
            (e.logicalKey == LogicalKeyboardKey.select ||
                e.logicalKey == LogicalKeyboardKey.enter ||
                e.logicalKey == LogicalKeyboardKey.gameButtonA)) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(horizontal: s(16), vertical: s(7)),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(s(20)),
            border: Border.all(
              color: _f
                  ? p.ring
                  : (widget.active ? p.mark : Colors.white.withAlpha(0x28)),
              width: _f ? 2.0 : 1.0,
            ),
            boxShadow: _f
                ? [BoxShadow(color: p.accent.withAlpha(0x70), blurRadius: 12)]
                : null,
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: fg,
              fontSize: s(13.5),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _NxEpCard extends StatefulWidget {
  final Item item;
  final String thumb;
  final double prog;
  final String sub;
  final double Function(double) s;
  final VoidCallback onTap;
  const _NxEpCard({
    required this.item,
    required this.thumb,
    required this.prog,
    required this.sub,
    required this.s,
    required this.onTap,
  });

  @override
  State<_NxEpCard> createState() => _NxEpCardState();
}

class _NxEpCardState extends State<_NxEpCard> {
  bool _f = false;

  @override
  Widget build(BuildContext context) {
    final p = TvTheme.p;
    final s = widget.s;
    final cw = s(248);
    final ch = cw * 9 / 16;

    return Focus(
      onFocusChange: (v) {
        if (mounted) setState(() => _f = v);
        if (v) {
          Scrollable.ensureVisible(
            context,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: 0.2,
          );
        }
      },
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent &&
            (e.logicalKey == LogicalKeyboardKey.select ||
                e.logicalKey == LogicalKeyboardKey.enter ||
                e.logicalKey == LogicalKeyboardKey.gameButtonA)) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
          width: cw,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: _f ? 1.04 : 1.0,
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                child: Container(
                  width: cw,
                  height: ch,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(s(10)),
                    border: Border.all(
                      color: _f ? p.ring : Colors.white.withAlpha(0x22),
                      width: _f ? 2.2 : 1.0,
                    ),
                    boxShadow: _f
                        ? [
                            BoxShadow(
                              color: p.accent.withAlpha(0x75),
                              blurRadius: 16,
                            ),
                          ]
                        : null,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(s(8.5)),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (widget.thumb.isNotEmpty)
                          Image.network(
                            widget.thumb,
                            fit: BoxFit.cover,
                            cacheWidth: 420,
                            gaplessPlayback: true,
                            errorBuilder: (_, __, ___) =>
                                ColoredBox(color: p.surface),
                          )
                        else
                          ColoredBox(color: p.surface),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x00000000), Color(0xAA000000)],
                            ),
                          ),
                        ),
                        Center(
                          child: Icon(
                            Icons.play_circle_fill_rounded,
                            size: s(38),
                            color: _f ? p.btn : Colors.white.withAlpha(0xB8),
                          ),
                        ),
                        if (widget.prog > 0)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: LinearProgressIndicator(
                              value: widget.prog,
                              minHeight: s(3.5),
                              color: p.mark,
                              backgroundColor: Colors.white24,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(height: s(7)),
              Text(
                widget.item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _f ? Colors.white : Colors.white.withAlpha(0xDE),
                  fontSize: s(13.5),
                  fontWeight: _f ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
              if (widget.sub.isNotEmpty)
                Text(
                  widget.sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.soft,
                    fontSize: s(11.5),
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
