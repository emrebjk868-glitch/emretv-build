import 'skeleton.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'posters.dart';
import 'store.dart';
import 'extras.dart';
import 'tmdb.dart';
import 'tv_theme.dart';

/// IPTV'deki film+dizi listesi (bir kez yüklenir) ve TMDB eşleştirme
class Library {
  static Future<List<Item>>? _f;
  static Future<List<Item>> all(Xtream x) {
    return _f ??= Future.wait([x.items(Kind.movie), x.items(Kind.series)])
        .then((l) => l.expand((e) => e).toList())
        .catchError((e) {
      _f = null;
      throw e;
    });
  }

  static String norm(String s) => s
      .replaceAll(RegExp(r'[\(\[][^\)\]]*[\)\]]'), '')
      .replaceAll('İ', 'i')
      .replaceAll('I', 'i')
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ş', 's')
      .replaceAll('ö', 'o')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp(r'[^a-z0-9]'), '');

  static Future<Item?> find(Xtream x, TItem t) async {
    final l = await all(x);
    final a = norm(t.title), b = norm(t.orig);
    final kind = t.tv ? Kind.series : Kind.movie;
    for (final i in l) {
      if (i.kind != kind) continue;
      final n = norm(i.title);
      if (n.isEmpty) continue;
      if (n == a || (b.isNotEmpty && n == b)) return i;
    }
    for (final i in l) {
      final n = norm(i.title);
      if (i.kind != kind || n.length < 6) continue;
      if ((a.length > 5 && (n.contains(a) || a.contains(n))) || (b.length > 5 && (n.contains(b) || b.contains(n)))) return i;
    }
    return null;
  }
}

void showTmdbDetail(BuildContext c, Xtream x, TItem t) =>
    showModalBottomSheet(
        context: c,
        isScrollControlled: true,
        builder: (_) => _TmdbSheet(x, t));

class _TmdbSheet extends StatefulWidget {
  final Xtream x;
  final TItem t;
  const _TmdbSheet(this.x, this.t);
  @override
  State<_TmdbSheet> createState() => _TmdbSheetState();
}

class _TmdbSheetState extends State<_TmdbSheet> {
  late final Future<Item?> match = Library.find(widget.x, widget.t);
  String msg = '';
  bool busy = false;

  Future<void> trailer() async {
    setState(() {
      busy = true;
      msg = '';
    });
    try {
      final k = await Store.tmdbKey();
      final u = k == null ? null : await Tmdb(k).trailer(widget.t.id, widget.t.tv);
      if (u == null) {
        msg = 'Fragman bulunamadı';
      } else {
        await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      msg = 'Fragman açılamadı';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return Padding(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text(t.title,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                  [
                    if (t.year.isNotEmpty) t.year,
                    if (t.rating > 0) '★ ${t.rating.toStringAsFixed(1)}',
                    t.tv ? 'Dizi' : 'Film'
                  ].join(' • '),
                  style: const TextStyle(color: Colors.white60)),
              const SizedBox(height: 12),
              Text(t.overview.isEmpty ? 'Özet yok.' : t.overview),
              const SizedBox(height: 16),
              FutureBuilder<Item?>(
                  future: match,
                  builder: (_, s) {
                    if (s.connectionState != ConnectionState.done) {
                      return const LinearProgressIndicator();
                    }
                    final m = s.data;
                    if (m != null) {
                      return SizedBox(
                          width: double.infinity,
                          child: _KeBtn(
 autofocus: true,
                              onPressed: () {
                                final nav = Navigator.of(context);
                                nav.pop();
                                nav.push(MaterialPageRoute(
                                    builder: (_) => DetailScreen(widget.x, m)));
                              },
                              icon: const Icon(Icons.play_arrow),
                              label: const Text('İzle')));
                    }
                    final why = s.hasError
                        ? 'Panel listesi yüklenemedi: ${s.error}'
                        : 'Panelde bulunamadı';
                    return Column(children: [
                      Text(why,
                          maxLines: 3,
                          style: const TextStyle(
                              color: Colors.white38, fontSize: 12)),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        child: _KeBtn(
 autofocus: true,
                            onPressed: busy ? null : trailer,
                            icon: const Icon(Icons.smart_display),
                            label: const Text('Fragman'))),
 ]);
                  }),
              if (msg.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(msg,
                        style: const TextStyle(color: Colors.white60))),
            ])));
  }
}

class SearchScreen extends StatefulWidget {
  final Xtream x;
  const SearchScreen(this.x, {super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String? key;
  bool ready = false, busy = false;
  String err = '', q = '';
  List<TItem> res = [];
  Timer? deb;
  final tc = TextEditingController();

  @override
  void initState() {
    super.initState();
    Store.tmdbKey().then((k) {
      if (mounted) setState(() {
            key = k;
            ready = true;
          });
    });
  }

  @override
  void dispose() {
    deb?.cancel();
    super.dispose();
  }

  void changed(String v) {
    deb?.cancel();
    deb = Timer(const Duration(milliseconds: 400), () => run(v.trim()));
  }

  Future<void> run(String v) async {
    q = v;
    if (v.length < 2) {
      setState(() => res = []);
      return;
    }
    setState(() {
      busy = true;
      err = '';
    });
    try {
      final r = await Tmdb(key!).search(v);
      if (q == v) res = r;
    } catch (e) {
      err = '$e'.replaceFirst('Exception: ', '');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return const Scaffold(body: SkeletonGrid());
    }
    // TMDB anahtarı yoksa eski IPTV araması
    if (key == null) return IptvSearchScreen(widget.x);
    return Scaffold(
        appBar: AppBar(
            title: TextField(
                autofocus: true,
                controller: tc,
                decoration: const InputDecoration(
                    hintText: 'Film veya dizi ara', border: InputBorder.none),
                onSubmitted: Extras.addQuery,
                onChanged: changed)),
        body: busy
            ? const SkeletonGrid()
            : err.isNotEmpty
                ? Center(child: Text(err))
                : res.isEmpty
                    ? (q.length < 2
                        ? Extras.recentBox((s) {
                            tc.text = s;
                            run(s);
                          }, () => setState(() {}))
                        : const Center(child: Text('Sonuç yok')))
                    : ListView.builder(
                        itemCount: res.length,
                        itemBuilder: (_, i) {
                          final t = res[i];
                          return ListTile(
                              leading: SizedBox(
                                  width: 40,
                                  child: t.posterUrl.isEmpty
                                      ? const Icon(Icons.movie)
                                      : Image.network(t.posterUrl,
                                          cacheWidth: 120,
                                          errorBuilder: (_, __, ___) =>
                                              const Icon(Icons.movie))),
                              title: Text(t.title),
                              subtitle: Text([
                                if (t.year.isNotEmpty) t.year,
                                t.tv ? 'Dizi' : 'Film',
                                if (t.rating > 0)
                                  '★ ${t.rating.toStringAsFixed(1)}'
                              ].join(' • ')),
                              onTap: () {
                                Extras.addQuery(q);
                                showTmdbDetail(context, widget.x, t);
                              });
                        }));
  }
}

class DiscoverScreen extends StatefulWidget {
  final Xtream x;
  const DiscoverScreen(this.x, {super.key});
  @override
  State<DiscoverScreen> createState() => _DiscoverState();
}

class _DiscoverState extends State<DiscoverScreen> {
  String? key;
  bool ready = false;
  final ctrl = TextEditingController();
  late Future<List<List<TItem>>> data;

  @override
  void initState() {
    super.initState();
    init();
  }

  Future<void> init() async {
    key = await Store.tmdbKey();
    if (key != null) load();
    if (mounted) setState(() => ready = true);
  }

  void load() {
    final t = Tmdb(key!);
    data = Future.wait([t.nowPlaying(), t.popularMovies(), t.popularTv()]);
  }

  Future<void> save() async {
    final k = ctrl.text.trim();
    if (k.isEmpty) return;
    await Store.saveTmdbKey(k);
    ctrl.clear();
    key = k;
    load();
    if (mounted) setState(() {});
  }

  Future<void> reset() async {
    await Store.clearTmdbKey();
    key = null;
    if (mounted) setState(() {});
  }

  Widget card(TItem t) {
    const empty = ColoredBox(
        color: TvTheme.p.surface, child: Center(child: Icon(Icons.movie)));
    return _FocusFrame(
        onTap: () => showTmdbDetail(context, widget.x, t),
        child: SizedBox(
            width: 110,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox.expand(
                              child: t.posterUrl.isEmpty
                                  ? empty
                                  : Image.network(t.posterUrl,
                                      fit: BoxFit.cover,
                                      cacheWidth: 300,
                                      errorBuilder: (_, __, ___) => empty)))),
                  const SizedBox(height: 4),
                  Text(t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                  Text(
                      [
                        if (t.year.isNotEmpty) t.year,
                        if (t.rating > 0) '★ ${t.rating.toStringAsFixed(1)}'
                      ].join(' • '),
                      style: const TextStyle(
                          fontSize: 11, color: Colors.white54)),
                ])));
  }

  Widget row(String title, List<TItem> l) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold))),
        SizedBox(
            height: 220,
            child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: l.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) => card(l[i]))),
      ]);

  @override
  Widget build(BuildContext context) {
    if (!ready) return const SkeletonGrid();
    if (key == null) {
      return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                    'Keşfet için TMDB API anahtarını gir (themoviedb.org > Ayarlar > API).',
                    textAlign: TextAlign.center),
                const SizedBox(height: 16),
                TextField(
                    controller: ctrl,
                    obscureText: false,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => save(),
                    decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'TMDB API anahtarı')),
                const SizedBox(height: 12),
                FilledButton(onPressed: save, child: const Text('Kaydet')),
              ]));
    }
    return FutureBuilder<List<List<TItem>>>(
        future: data,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) {
            return const SkeletonGrid();
          }
          if (s.hasError) {
            return Center(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                  Text('${s.error}'.replaceFirst('Exception: ', '')),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: () => setState(load),
                      child: const Text('Tekrar dene')),
                  TextButton(
                      onPressed: reset, child: const Text('Anahtarı sil')),
                ]));
          }
          final d = s.data!;
          return ListView(children: [
            row('Vizyondakiler', d[0]),
            row('Popüler Filmler', d[1]),
            row('Popüler Diziler', d[2]),
            Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                    onPressed: reset,
                    child: const Text('API anahtarını değiştir'))),
          ]);
        });
  }
}


class _FocusFrame extends StatefulWidget {
  final VoidCallback onTap;
  final Widget child;
  const _FocusFrame({required this.onTap, required this.child});
  @override
  State<_FocusFrame> createState() => _FocusFrameState();
}

class _FocusFrameState extends State<_FocusFrame> {
  bool f = false;
  @override
  Widget build(BuildContext context) => InkWell(
      onTap: widget.onTap,
      focusColor: Colors.transparent,
      highlightColor: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      onFocusChange: (v) {
        if (mounted) setState(() => f = v);
      },
      child: AnimatedScale(
          scale: f ? 1.06 : 1,
          duration: const Duration(milliseconds: 130),
          child: Container(
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: f ? TvTheme.p.accent : Colors.transparent,
                      width: f ? 2.5 : 0),
                  boxShadow: f
                      ? [
                          BoxShadow(
                              color: TvTheme.p.mark.withAlpha(0x99),
                              blurRadius: 14,
                              spreadRadius: 1)
                        ]
                      : null),
              child: widget.child)));
}


class _KeBtn extends StatefulWidget {
  final VoidCallback? onPressed;
  final Widget icon;
  final Widget label;
  final bool autofocus;
  const _KeBtn(
      {required this.onPressed,
      required this.icon,
      required this.label,
      this.autofocus = false});
  @override
  State<_KeBtn> createState() => _KeBtnState();
}

class _KeBtnState extends State<_KeBtn> {
  bool f = false;
  @override
  Widget build(BuildContext context) => Center(
      child: InkWell(
          autofocus: widget.autofocus,
          onTap: widget.onPressed,
          focusColor: Colors.transparent,
          highlightColor: Colors.transparent,
          borderRadius: BorderRadius.circular(30),
          onFocusChange: (v) {
            if (mounted) setState(() => f = v);
          },
          child: AnimatedScale(
              scale: f ? 1.06 : 1,
              duration: const Duration(milliseconds: 130),
              child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: f
                              ? [TvTheme.p.hudB.withAlpha(0xF0), TvTheme.p.accentDeep.withAlpha(0xF0)]
                              : const [Color(0xCC0B0B0E), Color(0xCC14141A)]),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(
                          color:
                              f ? TvTheme.p.mark : Colors.white24,
                          width: f ? 2.5 : 1.5),
                      boxShadow: [
                        BoxShadow(
                            color: (f ? (TvTheme.p.id == 'antrasit' ? TvTheme.p.mark.withAlpha(0x55) : TvTheme.p.accent.withAlpha(0xCC)) : const Color(0x00000000)),
                            blurRadius: f ? 16 : 8,
                            offset: const Offset(0, 6))
                      ]),
                  child: IconTheme(
                      data: const IconThemeData(color: Colors.white, size: 22),
                      child: DefaultTextStyle(
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            widget.icon,
                            const SizedBox(width: 8),
                            widget.label
                          ])))))));
}
