import 'skeleton.dart';
import 'btns.dart';
import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'tmdb.dart';
import 'player.dart';
import 'store.dart';
import 'extras.dart';
import 'tv_fancy.dart';
import 'tv_theme.dart';
import 'tv_detail_nx.dart';

Future<void> openItem(BuildContext c, Xtream x, Item i) {
  final target = (i.kind == Kind.series && i.added == -1)
      ? (Store.parentSeries(i) ?? i)
      : i;
  final w = target.kind == Kind.live
      ? PlayerScreen(x.url(target), target)
      : DetailScreen(x, target);
  final Route<void> r =
      (UiX.mobile || UiX.tv) ? UiX.route(w) : MaterialPageRoute<void>(builder: (_) => w);
  return Navigator.push<void>(c, r);
}

class Poster extends StatelessWidget {
  final Item item;
  final VoidCallback onTap;
  const Poster(this.item, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) {
    final empty = ColoredBox(
        color: TvTheme.p.surface, child: Center(child: Icon(Icons.movie)));
    return FadeSlide(
        child: PressScale(
            onTap: onTap,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                      child: Container(
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: Colors.white.withOpacity(0.08),
                                  width: 0.8),
                              boxShadow: const [
                                BoxShadow(
                                    color: Color(0x66000000),
                                    blurRadius: 6,
                                    offset: Offset(0, 2))
                              ]),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(15),
                              child: Stack(fit: StackFit.expand, children: [
                                item.icon.isEmpty
                                    ? _TmdbFill(title: item.title, fallback: empty)
                                    : _RetryPosterImage(
                                        url: item.icon,
                                        title: item.title,
                                        fallback: empty),
                                if (item.score > 0)
                                  Positioned(
                                      top: 6,
                                      left: 6,
                                      child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                              color: TvTheme.p.accentDeep.withAlpha(0xE6),
                                              borderRadius:
                                                  BorderRadius.circular(8)),
                                          child: Text(
                                              item.score.toStringAsFixed(1),
                                              style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight:
                                                      FontWeight.w700)))),
                                Positioned.fill(
                                    child: IgnorePointer(
                                        child: Extras.overlay(item))),
                              ])))),
                  const SizedBox(height: 4),
                  Text(item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                  Text(item.details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(fontSize: 11, color: Colors.white54)),
                ])));
  }
}

class PosterGrid extends StatefulWidget {
  final Xtream x;
  final List<Item> items;
  final int sort0;
  const PosterGrid(this.x, this.items, {this.sort0 = 0, super.key});
  @override
  State<PosterGrid> createState() => _GridState();
}

class _GridState extends State<PosterGrid> {
  String q = '';
  late int sort = widget.sort0;
  bool good = false;
  static const names = ['Yeni', 'Puan', 'A-Z', 'Yıl'];
  @override
  Widget build(BuildContext context) {
    var l =
        widget.items.where((e) => e.name.toLowerCase().contains(q)).toList();
    if (good) l = l.where((e) => e.score >= 7).toList();
    if (sort == 0) l.sort((a, b) => b.added.compareTo(a.added));
    if (sort == 1) l.sort((a, b) => b.score.compareTo(a.score));
    if (sort == 2) l.sort((a, b) => a.title.compareTo(b.title));
    if (sort == 3) l.sort((a, b) => Extras.year(b).compareTo(Extras.year(a)));
    return Column(children: [
      Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
              decoration: const InputDecoration(
                  hintText: 'Ara', prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => q = v.toLowerCase()))),
      SizedBox(
          height: 40,
          child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (var i = 0; i < names.length; i++)
                  Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                          label: Text(names[i]),
                          selected: sort == i,
                          onSelected: (_) => setState(() => sort = i))),
                FilterChip(
                    label: const Text('Puan 7+'),
                    selected: good,
                    onSelected: (v) => setState(() => good = v)),
              ])),
      Expanded(
          child: GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 140,
                  childAspectRatio: 0.6,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 12),
              itemCount: l.length,
              itemBuilder: (_, i) =>
                  Poster(l[i], () => openItem(context, widget.x, l[i])))),
    ]);
  }
}

class NewScreen extends StatefulWidget {
  final Xtream x;
  const NewScreen(this.x, {super.key});
  @override
  State<NewScreen> createState() => _NewState();
}

class _NewState extends State<NewScreen> {
  final pc = PageController();
  Timer? auto, ref;
  int page = 0, heroCount = 0;

  @override
  void initState() {
    super.initState();
    ref = Timer.periodic(const Duration(minutes: 10), (_) { if (mounted) refresh(); });
    auto = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!pc.hasClients || heroCount < 2) return;
      pc.animateToPage((page + 1) % heroCount,
          duration: const Duration(milliseconds: 500), curve: Curves.easeOut);
    });
  }

  @override
  void dispose() {
    auto?.cancel();
    ref?.cancel();
    pc.dispose();
    super.dispose();
  }

  Widget heroes(List<Item> l) {
    heroCount = l.length;
    final h = (MediaQuery.of(context).size.height * 0.54)
        .clamp(380.0, 480.0)
        .toDouble();
    return Column(children: [
      SizedBox(
          height: h,
          child: PageView.builder(
              controller: pc,
              itemCount: l.length,
              onPageChanged: (p) => setState(() => page = p),
              itemBuilder: (_, k) => hero(l[k], h))),
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var k = 0; k < l.length; k++)
          AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 3),
              width: k == page ? 16 : 5,
              height: 4,
              decoration: BoxDecoration(
                  color: k == page ? TvTheme.p.mark : Colors.white24,
                  borderRadius: BorderRadius.circular(2))),
      ]),
    ]);
  }

  late Future<List<Item>> allMovies = widget.x.items(Kind.movie);
  late Future<List<Item>> movies = allMovies.then(Xtream.newestOf);
  late Future<List<Item>> top = allMovies.then(Xtream.topOf);
  late Future<List<Item>> series = widget.x.newest(Kind.series);

  void refreshAll() {
    refresh();
    Refresh.tick.value++;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Canlı TV, film ve dizi listeleri yenileniyor'),
        duration: Duration(seconds: 2)));
  }

  void refresh() => setState(() {
        allMovies = widget.x.items(Kind.movie);
        movies = allMovies.then(Xtream.newestOf);
        top = allMovies.then(Xtream.topOf);
        series = widget.x.newest(Kind.series);
      });

  Future<void> open(Item i) async {
    await openItem(context, widget.x, i);
    if (mounted) setState(() {});
  }

  Future<void> remove(Item i) async {
    await Store.removeRecent(i);
    if (mounted) setState(() {});
  }

  Widget hero(Item i, [double h = 440]) => InkWell(
    onTap: () => open(i),
    child: SizedBox(
      height: h,
      width: double.infinity,
      child: Stack(fit: StackFit.expand, children: [
        heroBg(i.icon),
        Positioned(
            left: 16,
            right: 16,
            bottom: 22,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(i.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          letterSpacing: -0.2,
                          shadows: [
                            Shadow(
                                color: Color(0xAA000000),
                                blurRadius: 10,
                                offset: Offset(0, 2))
                          ])),
                  if (i.details.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(i.details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12.5, color: Colors.white70)),
                  ],
                  const SizedBox(height: 11),
                  heroBtn(onTap: () => open(i)),
                ])),
      ]),
    ));

  Widget strip(List<Item> l, {bool removable = false, bool big = false}) => SizedBox(
      height: big ? 262 : 210,
      child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          itemCount: l.length,
          itemBuilder: (_, i) => Container(
              width: big ? 160 : 128,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Stack(children: [
                Positioned.fill(child: Poster(l[i], () => open(l[i]))),
                if (removable)
                  Positioned(
                      top: 0,
                      right: 0,
                      child: IconButton(
                          tooltip: 'Listeden kaldır',
                          style: IconButton.styleFrom(
                              backgroundColor: Colors.black87),
                          iconSize: 18,
                          icon: const Icon(Icons.close),
                          onPressed: () => remove(l[i]))),
              ]))));

  Widget allLink(String t, Future<List<Item>> Function() f, int sort) =>
      TextButton(
          style: TextButton.styleFrom(
              foregroundColor: TvTheme.p.soft,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              textStyle: const TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w600)),
          onPressed: () => Navigator.push(
              context, UiX.route(AllScreen(widget.x, t, f(), sort))),
          child: const Text('Tümü'));

  Widget title(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 6),
      child: Row(children: [
        const AccentBar(h: 16),
        const SizedBox(width: 8),
        Text(t,
            style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1)),
      ]));

  Widget section(String t, Widget child, {Widget? action}) => Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      padding: const EdgeInsets.only(bottom: 8),
      decoration: const BoxDecoration(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: title(t)), if (action != null) action]),
        child,
      ]));

  Widget remote(Future<List<Item>> f) => FutureBuilder<List<Item>>(
      future: f,
      builder: (_, s) {
        if (s.connectionState != ConnectionState.done) {
          return const SkeletonStrip();
        }
        if (s.hasError) {
          return const ListTile(title: Text('Yüklenemedi. Güncelle\'ye bas.'));
        }
        return strip(s.data!);
      });

  @override
  Widget build(BuildContext context) {
    final recent = Store.recent();
    return RefreshIndicator(
        color: TvTheme.p.mark,
        onRefresh: () async {
          refreshAll();
          await Future.delayed(const Duration(milliseconds: 800));
        },
        child: ListView(padding: EdgeInsets.zero, children: [
      FutureBuilder<List<Item>>(
          future: movies,
          builder: (_, s) {
            final l =
                (s.data ?? <Item>[]).where((e) => e.icon.isNotEmpty).take(5).toList();
            return l.isEmpty ? const SizedBox() : heroes(l);
          }),
      section('En beğenilen 5 film', remote(top),
          action: Row(mainAxisSize: MainAxisSize.min, children: [
            allLink('En beğenilen filmler', () => allMovies, 1),
            IconButton(
              tooltip: 'Güncelle',
              style: IconButton.styleFrom(
                  minimumSize: const Size(34, 34),
                  padding: EdgeInsets.zero,
                  backgroundColor: Colors.white.withOpacity(0.08),
                  foregroundColor: TvTheme.p.soft,
                  side: const BorderSide(color: Colors.white12, width: 0.8)),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              onPressed: refreshAll)])),
      if (recent.isNotEmpty)
        section('İzlemeye devam et', strip(recent, removable: true, big: true),
            action: TextButton(
                onPressed: () async {
                  await Store.clearRecent();
                  if (mounted) setState(() {});
                },
                child: const Text('Tümünü sil'))),
      section('Yeni eklenen filmler', remote(movies),
          action: allLink('Yeni eklenen filmler', () => allMovies, 0)),
      section('Yeni eklenen / güncellenen diziler', remote(series),
          action: allLink('Diziler', () => widget.x.items(Kind.series), 0)),
      const SizedBox(height: 20),
    ]));
  }
}

class DetailScreen extends StatefulWidget {
  final Xtream x;
  final Item item;
  const DetailScreen(this.x, this.item, {super.key});
  @override
  State<DetailScreen> createState() => _DetailState();
}

class _DetailState extends State<DetailScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _resolveParentIfNeeded(); });
  }

  static Xtream? _serListX;
  static Future<List<Item>>? _serListFut;

  static Future<List<Item>> _allSeriesOf(Xtream x) async {
    if (!identical(_serListX, x) || _serListFut == null) {
      _serListX = x;
      _serListFut = x.items(Kind.series).timeout(const Duration(seconds: 12));
    }
    try {
      final list = await _serListFut!;
      if (list.isEmpty) _serListFut = null;
      return list;
    } catch (_) {
      _serListFut = null;
      return const [];
    }
  }

  static String _normSeriesKey(String t) {
    final b = StringBuffer();
    for (final r in t.runes) {
      if ((r >= 97 && r <= 122) || (r >= 48 && r <= 57)) {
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
          case 0xE2: case 0xC2: b.write('a'); break;
          case 0xFB: case 0xDB: b.write('u'); break;
        }
      }
    }
    return b.toString();
  }

  static String _stripMeta(String t) => t
      .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
      .replaceAll(RegExp(r'\s*\[[^\]]*\]'), '')
      .trim();

  static Set<String> _epShowKeys(Item ep) {
    final out = <String>{};
    final epRx = RegExp(r'\s*[-–—|:]?\s*[Ss]\d{1,2}\s*[Ee]\d{1,3}');
    final bolRx = RegExp(r'\s*[-–—|:]\s*\d+\s*\.?\s*B[oö]l[uü]m', caseSensitive: false);
    final t = ep.title.trim();
    if (t.isEmpty) return out;
    var part = t.split(epRx).first.trim();
    if (part == t) part = t.split(bolRx).first.trim();
    final k1 = _normSeriesKey(part);
    final k2 = _normSeriesKey(_stripMeta(part));
    if (k1.length >= 2) out.add(k1);
    if (k2.length >= 2) out.add(k2);
    return out;
  }

  Future<void> _resolveParentIfNeeded() async {
    if (!episode) return;
    final cached = Store.parentSeries(widget.item);
    if (cached != null) {
      _openResolvedSeries(cached);
      return;
    }
    final keys = _epShowKeys(widget.item);
    if (keys.isEmpty) return;
    final all = await _allSeriesOf(widget.x);
    if (!mounted || all.isEmpty) return;
    final exact = <Item>[];
    final loose = <Item>[];
    for (final c in all) {
      final kt = _normSeriesKey(c.title);
      final ks = _normSeriesKey(_stripMeta(c.title));
      if (keys.contains(kt) || keys.contains(ks)) {
        exact.add(c);
      } else {
        for (final k in keys) {
          if (k.length >= 4 && ((kt.isNotEmpty && kt.startsWith(k)) || (ks.isNotEmpty && ks.startsWith(k)))) {
            loose.add(c);
            break;
          }
        }
      }
    }
    final minK = keys.map((e) => e.length).reduce((a, b) => a < b ? a : b);
    loose.sort((a, b) => (_normSeriesKey(_stripMeta(a.title)).length - minK).abs().compareTo((_normSeriesKey(_stripMeta(b.title)).length - minK).abs()));
    final candidates = <Item>[...exact.take(8), ...loose.take(6)];
    Item? found;
    for (final c in candidates) {
      if (!mounted) return;
      try {
        final eps = await widget.x.episodes(c.id).timeout(const Duration(seconds: 6));
        if (eps.values.any((list) => list.any((e) => e.id == widget.item.id))) {
          found = c;
          break;
        }
      } catch (_) {}
    }
    if (found == null && exact.length == 1) found = exact.first;
    if (found == null) return;
    Store.setParentSeries(widget.item, found);
    if (!mounted) return;
    _openResolvedSeries(found);
  }

  void _openResolvedSeries(Item parent) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final w = DetailScreen(widget.x, parent);
    final Route<void> r = (UiX.mobile || UiX.tv)
        ? UiX.route(w)
        : MaterialPageRoute<void>(builder: (_) => w);
    Navigator.pushReplacement<void, void>(context, r);
  }

  bool get episode =>
      widget.item.kind == Kind.series && widget.item.added == -1;
  bool get series => widget.item.kind == Kind.series && !episode;
  late final Future<Map<String, String>> info = episode
      ? _epInfo()
      : widget.x.info(widget.item);
  late final Future<Map<String, List<Item>>> seasons =
      series ? widget.x.episodes(widget.item.id) : Future.value({});

  Future<Map<String, String>> _epInfo() async {
    try {
      final k = await Store.tmdbKey();
      if (k == null || k.isEmpty) return {};
      final name = widget.item.title
          .split(RegExp(r'\s*[-–]?\s*S\d{1,2}\s*E\d{1,3}', caseSensitive: false))
          .first
          .trim();
      if (name.isEmpty) return {};
      final r = await Tmdb(k).search(name);
      for (final t in r) {
        if (t.overview.trim().isNotEmpty) return {'plot': t.overview.trim()};
      }
    } catch (_) {}
    return {};
  }

  Future<List<Item>> similar() async {
    final cat = (await info)['category_id'] ?? '';
    if (cat.isEmpty) return const [];
    final l = await widget.x.items(Kind.series, cat);
    return l.where((e) => e.id != widget.item.id).take(30).toList();
  }

  Future<void> play(Item i, {bool restart = false, bool openTracks = false}) async {
    if (restart) Store.setPosition(i, 0);
    List<Item> q = const [];
    if (series) {
      Store.setParentSeries(i, widget.item);
      try {
        q = (await seasons).values.expand((e) => e).toList();
      } catch (_) {}
    }
    if (!mounted) return;
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                PlayerScreen(widget.x.url(i), i,
                queue: q,
                urlOf: widget.x.url,
                seriesTitle: series ? widget.item.title : null,
                openTracks: openTracks)));
    if (mounted) setState(() {});
  }

  Future<void> trailer() async {
    String m = '';
    try {
      final k = await Store.tmdbKey();
      if (k == null) {
        m = 'Fragman için Keşfet sekmesinde TMDB anahtarı gir';
      } else {
        final u = await Tmdb(k).trailerByTitle(
            widget.item.title, widget.item.kind == Kind.series);
        if (u == null) {
          m = 'Fragman bulunamadı';
        } else {
          await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
        }
      }
    } catch (_) {
      m = 'Fragman açılamadı';
    }
    if (m.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  String time(int s) =>
      '${s ~/ 3600}:${'${s ~/ 60 % 60}'.padLeft(2, '0')}:${'${s % 60}'.padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) =>
      UiX.mobile
          ? _mobileBuild(context)
          : (UiX.tv ? _tvFancyBuild(context) : _tvBuild(context));

  Widget _tvFancyBuild(BuildContext context) => TvNetflixDetail(
      item: widget.item,
      series: series,
      episode: episode,
      info: info,
      seasons: seasons,
      onPlay: (e, r) => play(e, restart: r),
      onTracks: (e) => play(e, openTracks: true),
      similar: similar,
      onOpen: (e) => openItem(context, widget.x, e),
      onTrailer: trailer,
      onFav: () => Store.toggle(widget.item));

  String _first4(String s) {
    final m = RegExp(r'(19|20)\d{2}').firstMatch(s);
    return m == null ? '' : m.group(0)!;
  }

  String _dur(Map<String, String> m) {
    final d = (m['duration'] ?? '').trim();
    final p = d.split(':');
    if (p.length == 3) {
      final h = int.tryParse(p[0]) ?? 0, mi = int.tryParse(p[1]) ?? 0;
      if (h > 0) return '$h sa $mi dk';
      if (mi > 0) return '$mi dk';
    }
    final r = int.tryParse(m['episode_run_time'] ?? '') ?? 0;
    return r > 0 ? '$r dk' : '';
  }

  String? _mobSel;
  String? _mobLastResume;
  Future<List<Item>>? _mobSimF;

  List<String> _mobSortedKeys(Map<String, List<Item>> m) {
    final k = m.keys.toList();
    k.sort((a, b) {
      final na = int.tryParse(a.trim());
      final nb = int.tryParse(b.trim());
      if (na != null && nb != null) return na.compareTo(nb);
      return a.compareTo(b);
    });
    return k;
  }

  Item? _mobResumeEp(Map<String, List<Item>> m) {
    final all = <Item>[for (final k in _mobSortedKeys(m)) ...m[k]!];
    if (all.isEmpty) return null;
    final byKey = {for (final e in all) e.key: e};
    for (final r in Store.recent()) {
      final e = byKey[r.key];
      if (e != null) return e;
    }
    Item? last;
    for (final e in all) {
      if (Store.position(e) > 10) last = e;
    }
    return last ?? all.first;
  }

  String _mobSeasonOf(Map<String, List<Item>> m, Item? ep) {
    final keys = _mobSortedKeys(m);
    if (keys.isEmpty) return '';
    if (ep != null) {
      for (final k in keys) {
        if (m[k]!.any((e) => e.key == ep.key)) return k;
      }
    }
    return keys.first;
  }

  String _mobEpLabel(Map<String, List<Item>> m, Item? ep) {
    if (ep == null) return '1. Bölümü oynat';
    final keys = _mobSortedKeys(m);
    for (final k in keys) {
      final n = m[k]!.indexWhere((e) => e.key == ep.key);
      if (n < 0) continue;
      if (k == keys.first && n == 0 && Store.position(ep) <= 10) {
        return '1. Bölümü oynat';
      }
      return 'Devam et  S$k:B${n + 1}';
    }
    return '1. Bölümü oynat';
  }

  Widget _mobAction(IconData icon, String label, VoidCallback onTap,
      {bool active = false}) {
    final c = active ? TvTheme.p.mark : Colors.white;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: active
                      ? TvTheme.p.mark.withOpacity(0.18)
                      : Colors.white.withOpacity(0.06),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: active
                        ? TvTheme.p.mark
                        : Colors.white.withOpacity(0.10),
                    width: 0.9,
                  ),
                ),
                child: Icon(icon, size: 19, color: c),
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? TvTheme.p.mark : Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mobileBuild(BuildContext context) {
    final i = widget.item;
    final pos = Store.position(i);
    final fav = Store.isFavorite(i);
    final mq = MediaQuery.of(context);
    final heroH = (mq.size.height * 0.42).clamp(260.0, 380.0).toDouble();
    final bgCol = TvTheme.p.bg;
    if (series) _mobSimF ??= similar();

    Widget plain(String t, {Color c = Colors.white70, double fs = 14}) =>
        Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(t, style: TextStyle(color: c, fontSize: fs, height: 1.4)));

    return Scaffold(
      backgroundColor: bgCol,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: FutureBuilder<Map<String, String>>(
        future: info,
        builder: (_, infoSnap) {
          final m = infoSnap.data ?? <String, String>{};
          final rawBack = RegExp(r'https?://[^,\]\s"]+')
                  .firstMatch(m['backdrop_path'] ?? '')
                  ?.group(0) ??
              '';
          final heroUrl = rawBack.isNotEmpty ? rawBack : i.icon;
          final yr = Extras.year(i) > 0
              ? '${Extras.year(i)}'
              : _first4('${m['releasedate'] ?? m['releaseDate'] ?? ''}');
          final dur = _dur(m);
          final g = (m['genre'] ?? '').split(RegExp(r'[,/]')).first.trim();
          final r = double.tryParse(m['rating'] ?? '') ?? i.score.toDouble();
          String v(String k) => m[k] ?? '';

          Widget buildHeader(Map<String, List<Item>>? sea) {
            final resumeEp = sea != null ? _mobResumeEp(sea) : null;
            final resumePos = resumeEp != null ? Store.position(resumeEp) : 0;
            final primaryTarget = series ? resumeEp : i;
            final primaryLabel = series
                ? _mobEpLabel(sea ?? const {}, resumeEp)
                : (pos > 10 ? 'Devam et (${time(pos)})' : 'İzle');
            final canRestart = series ? resumePos > 10 : pos > 10;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: heroH,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (heroUrl.isNotEmpty)
                        Image.network(
                          heroUrl,
                          fit: BoxFit.cover,
                          cacheWidth: 960,
                          alignment: const Alignment(0, -0.25),
                          gaplessPlayback: true,
                          errorBuilder: (_, __, ___) =>
                              DecoratedBox(decoration: TvTheme.bgDeco),
                        )
                      else
                        DecoratedBox(decoration: TvTheme.bgDeco),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.45, 0.85, 1.0],
                            colors: [
                              bgCol.withOpacity(0.35),
                              Colors.transparent,
                              bgCol.withOpacity(0.78),
                              bgCol,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        episode ? i.name : i.title,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (r > 0)
                            UiPill(r.toStringAsFixed(1), icon: Icons.star),
                          if (yr.isNotEmpty)
                            UiPill(yr, icon: Icons.calendar_today),
                          if (dur.isNotEmpty) UiPill(dur, icon: Icons.schedule),
                          if (g.isNotEmpty) UiPill(g),
                          for (final b in Extras.badges(i)) UiPill(b),
                        ],
                      ),
                      const SizedBox(height: 14),
                      izleBtn(
                        onPressed: () {
                          if (primaryTarget != null) play(primaryTarget);
                        },
                        label: Text(
                          primaryLabel,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        full: true,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (canRestart && primaryTarget != null)
                            _mobAction(
                              Icons.replay_rounded,
                              'Baştan',
                              () => play(primaryTarget, restart: true),
                            ),
                          if (!episode)
                            _mobAction(
                              Icons.play_circle_outline_rounded,
                              'Fragman',
                              trailer,
                            ),
                          if (series && resumeEp != null)
                            _mobAction(
                              Icons.subtitles_outlined,
                              'Ses & Alt',
                              () => play(resumeEp, openTracks: true),
                            ),
                          if (!episode)
                            _mobAction(
                              fav ? Icons.star_rounded : Icons.star_border_rounded,
                              fav ? 'Favoride' : 'Favori',
                              () async {
                                await Store.toggle(i);
                                if (mounted) setState(() {});
                              },
                              active: fav,
                            ),
                        ],
                      ),
                      if (v('plot').isNotEmpty) plain(v('plot')),
                      if (v('director').isNotEmpty)
                        plain('Yönetmen: ${v('director')}',
                            c: Colors.white54, fs: 13),
                      if (v('cast').isNotEmpty)
                        plain('Oyuncular: ${v('cast')}',
                            c: Colors.white54, fs: 13),
                    ],
                  ),
                ),
              ],
            );
          }

          if (!series) {
            return ListView(
              padding: EdgeInsets.only(bottom: mq.padding.bottom + 28),
              children: [buildHeader(null)],
            );
          }

          return FutureBuilder<Map<String, List<Item>>>(
            future: seasons,
            builder: (_, seaSnap) {
              final sea = seaSnap.data;
              List<String> keys = const [];
              String sel = '';
              List<Item> eps = const [];
              if (sea != null && sea.isNotEmpty) {
                keys = _mobSortedKeys(sea);
                final res = _mobResumeEp(sea);
                if (res != null && res.key != _mobLastResume) {
                  _mobLastResume = res.key;
                  _mobSel = _mobSeasonOf(sea, res);
                }
                if (_mobSel == null || !sea.containsKey(_mobSel)) {
                  _mobSel = _mobSeasonOf(sea, res);
                }
                sel = _mobSel!;
                eps = sea[sel] ?? const [];
              }

              return ListView(
                padding: EdgeInsets.only(bottom: mq.padding.bottom + 32),
                children: [
                  buildHeader(sea),
                  const SizedBox(height: 18),
                  if (seaSnap.hasError)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Text('Bölümler yüklenemedi'),
                    )
                  else if (sea == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: SkeletonGrid(),
                    )
                  else if (keys.isNotEmpty) ...[
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: keys.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final sk = keys[idx];
                          final active = sk == sel;
                          return ChoiceChip(
                            label: Text('Sezon $sk'),
                            selected: active,
                            selectedColor: TvTheme.p.mark.withOpacity(0.24),
                            backgroundColor: Colors.white.withOpacity(0.06),
                            side: BorderSide(
                              color: active ? TvTheme.p.mark : Colors.white12,
                            ),
                            labelStyle: TextStyle(
                              color: active ? TvTheme.p.mark : Colors.white70,
                              fontWeight: FontWeight.w700,
                            ),
                            onSelected: (_) => setState(() => _mobSel = sk),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (var n = 0; n < eps.length; n++)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => play(eps[n]),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.white10),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                    width: 112,
                                    height: 64,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        if (eps[n].icon.isNotEmpty)
                                          Image.network(
                                            eps[n].icon,
                                            fit: BoxFit.cover,
                                            cacheWidth: 320,
                                            errorBuilder: (_, __, ___) =>
                                                ColoredBox(color: TvTheme.p.surface),
                                          )
                                        else
                                          ColoredBox(color: TvTheme.p.surface),
                                        const Center(
                                          child: Icon(
                                            Icons.play_circle_fill_rounded,
                                            color: Colors.white70,
                                            size: 28,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        eps[n].name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      if (Store.position(eps[n]) > 10)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 4),
                                          child: Text(
                                            'Kaldığın yer: ${time(Store.position(eps[n]))}',
                                            style: TextStyle(
                                              color: TvTheme.p.mark,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                  FutureBuilder<List<Item>>(
                    future: _mobSimF,
                    builder: (_, simSnap) {
                      final sim = simSnap.data ?? const <Item>[];
                      if (sim.isEmpty) return const SizedBox();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.fromLTRB(16, 16, 16, 10),
                            child: Text(
                              'Benzer içerikler',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          SizedBox(
                            height: 185,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: sim.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 10),
                              itemBuilder: (_, idx) => SizedBox(
                                width: 118,
                                child: Poster(
                                  sim[idx],
                                  () => openItem(context, widget.x, sim[idx]),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _tvBuild(BuildContext context) {
    final i = widget.item;
    final pos = Store.position(i);
    final fav = Store.isFavorite(i);
    return Scaffold(
        appBar: AppBar(title: Text(i.name), actions: [
          if (!episode)
            IconButton(
                icon: Icon(fav ? Icons.star : Icons.star_border),
                onPressed: () async {
                  await Store.toggle(i);
                  if (mounted) setState(() {});
                })
        ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (i.icon.isNotEmpty)
            Center(
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.network(i.icon,
                        height: 320,
                        cacheWidth: 480,
                        errorBuilder: (_, __, ___) => const SizedBox()))),
          const SizedBox(height: 16),
          if (!series) ...[
            izleBtn(onPressed: () => play(i), label: Text(pos > 10 ? 'Devam et (${time(pos)})' : 'İzle'), full: false),
            if (pos > 10)
              TextButton(
                  onPressed: () => play(i, restart: true),
                  child: const Text('Baştan başlat')),
          ],
          if (!episode)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: fragBtn(onPressed: trailer, label: const Text('Fragman'), full: false)),
          FutureBuilder<Map<String, String>>(
              future: info,
              builder: (_, s) {
                final m = s.data ?? {};
                Widget row(String label, String key) =>
                    (m[key] ?? '').isEmpty
                        ? const SizedBox()
                        : Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text('$label${m[key]}'));
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      row('⭐ ', 'rating'),
                      row('Tür: ', 'genre'),
                      row('', 'plot'),
                      row('Yönetmen: ', 'director'),
                      row('Oyuncular: ', 'cast'),
                    ]);
              }),
          if (series)
            FutureBuilder<Map<String, List<Item>>>(
                future: seasons,
                builder: (_, s) {
                  if (s.hasError) return const Text('Bölümler yüklenemedi');
                  if (!s.hasData) {
                    return const SkeletonGrid();
                  }
                  return Column(children: [
                    for (final season in s.data!.entries)
                      ExpansionTile(
                          title: Text('Sezon ${season.key}'),
                          children: [
                            for (final e in season.value)
                              ListTile(
                                  title: Text(e.name),
                                  leading: const Icon(Icons.play_arrow),
                                  subtitle: Store.position(e) > 10
                                      ? Text(
                                          'Kaldığın yer: ${time(Store.position(e))}')
                                      : null,
                                  onTap: () => play(e))
                          ])
                  ]);
                }),
        ]));
  }
}

class IptvSearchScreen extends StatefulWidget {
  final Xtream x;
  const IptvSearchScreen(this.x, {super.key});
  @override
  State<IptvSearchScreen> createState() => _GlobalSearchState();
}

class _GlobalSearchState extends State<IptvSearchScreen> {
  late final Future<List<Item>> all = Future.wait(
          [for (final k in Kind.values) widget.x.items(k)])
      .then((l) => l.expand((e) => e).toList());
  String q = '';

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                  hintText: 'Kanal, film veya dizi ara',
                  border: InputBorder.none),
              onChanged: (v) => setState(() => q = v.trim().toLowerCase()))),
      body: FutureBuilder<List<Item>>(
          future: all,
          builder: (_, s) {
            if (s.hasError) return const Center(child: Text('Yüklenemedi'));
            if (!s.hasData) {
              return const SkeletonGrid();
            }
            if (q.length < 2) {
              return const Center(child: Text('En az 2 harf yaz'));
            }
            final l = s.data!
                .where((e) => e.name.toLowerCase().contains(q))
                .take(200)
                .toList();
            return ListView.builder(
                itemCount: l.length,
                itemBuilder: (_, i) => ListTile(
                    leading: Icon(const [
                      Icons.live_tv,
                      Icons.movie,
                      Icons.video_library
                    ][l[i].kind.index]),
                    title: Text(l[i].title),
                    subtitle:
                        l[i].details.isEmpty ? null : Text(l[i].details),
                    onTap: () => openItem(context, widget.x, l[i])));
          }));
}

class _RetryPosterImage extends StatefulWidget {
  final String url, title; final Widget fallback;
  const _RetryPosterImage({required this.url, required this.title, required this.fallback});
  @override State<_RetryPosterImage> createState() => _RetryPosterImageState();
}
class _RetryPosterImageState extends State<_RetryPosterImage> {
  int _attempt = 0; bool _failed = false;
  @override void didUpdateWidget(covariant _RetryPosterImage oldWidget) { super.didUpdateWidget(oldWidget); if (oldWidget.url != widget.url) { _attempt = 0; _failed = false; } }
  @override Widget build(BuildContext context) {
    if (_failed) return _TmdbFill(title: widget.title, fallback: widget.fallback);
    return Image.network(widget.url, key: ValueKey("${widget.url}#$_attempt"), fit: BoxFit.cover, cacheWidth: 360, loadingBuilder: (c, ch, p) => p == null ? ch : const ShimmerBox(), errorBuilder: (_, __, ___) {
      if (_attempt < 1) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _attempt += 1); }); return widget.fallback; }
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _failed = true); });
      return _TmdbFill(title: widget.title, fallback: widget.fallback);
    });
  }
}
class _PosterFallback extends StatelessWidget {
  final String title; final Widget fallback;
  const _PosterFallback({required this.title, required this.fallback});
  @override Widget build(BuildContext context) {
    if (title.trim().isEmpty) return fallback;
    return Container(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [TvTheme.p.bgTop, TvTheme.p.surface])), padding: const EdgeInsets.all(10), alignment: Alignment.center, child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.movie_outlined, color: Colors.white38, size: 36), const SizedBox(height: 8), Text(title, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12))]));
  }
}


const int _tmdbPosterCacheMax = 120;
final Map<String, Future<String>> _tmdbPosterCache = {};

Future<String> _tmdbPosterFor(String title) {
  final hit = _tmdbPosterCache.remove(title);
  if (hit != null) {
    _tmdbPosterCache[title] = hit;
    return hit;
  }
  final Future<String> fut = (() async {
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
  })();
  _tmdbPosterCache[title] = fut;
  while (_tmdbPosterCache.length > _tmdbPosterCacheMax) {
    _tmdbPosterCache.remove(_tmdbPosterCache.keys.first);
  }
  return fut;
}

class _TmdbFill extends StatefulWidget {
  final String title;
  final Widget fallback;
  const _TmdbFill({required this.title, required this.fallback});
  @override
  State<_TmdbFill> createState() => _TmdbFillState();
}

class _TmdbFillState extends State<_TmdbFill> {
  String _url = '';
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _TmdbFill o) {
    super.didUpdateWidget(o);
    if (o.title != widget.title) {
      _url = '';
      _load();
    }
  }

  Future<void> _load() async {
    final t = widget.title;
    final u = await _tmdbPosterFor(t);
    if (mounted && t == widget.title && u.isNotEmpty) setState(() => _url = u);
  }

  @override
  Widget build(BuildContext context) {
    final fb = _PosterFallback(title: widget.title, fallback: widget.fallback);
    if (_url.isEmpty) return fb;
    return Image.network(_url,
        fit: BoxFit.cover, cacheWidth: 360, errorBuilder: (_, __, ___) => fb);
  }
}
