import re, sys, shutil, pathlib

L = pathlib.Path('lib')
errs = []
files = {}

def load(n):
    if n not in files:
        files[n] = (L / n).read_text(encoding='utf-8')
    return files[n]

def ws(p):
    return r'\s*'.join(re.escape(t) for t in p.split())

def sub1(n, old, new, what=''):
    s = load(n)
    m = list(re.finditer(ws(old), s))
    if len(m) != 1:
        errs.append(f'{n}: {len(m)} eslesme -> {what or old[:50]!r}')
        return
    files[n] = s[:m[0].start()] + new + s[m[0].end():]

def between(n, start, end, new, what=''):
    s = load(n)
    a = list(re.finditer(ws(start), s))
    if len(a) != 1:
        errs.append(f'{n}: baslangic {len(a)} eslesme -> {what or start[:50]!r}')
        return
    b = re.compile(ws(end)).search(s, a[0].end())
    if not b:
        errs.append(f'{n}: bitis yok -> {what or end[:50]!r}')
        return
    files[n] = s[:a[0].start()] + new + s[b.start():]

for need in ('ui_extra.dart', 'ui_extra2.dart'):
    if not (L / need).exists():
        sys.exit(f'lib/{need} yok. Once zip dosyasini ac.')
if "export 'ui_extra2.dart'" in load('extras.dart'):
    sys.exit('Yama zaten uygulanmis')

# ---------------- extras.dart: eski SplashGate cikar, exportlar ekle
X = 'extras.dart'
s = load(X)
a = s.find('class SplashGate')
if a >= 0:
    s = s[:a].rstrip() + '\n'
imp = "import 'store.dart';\n"
if s.count(imp) != 1:
    errs.append('extras.dart: import satiri beklenen yapida degil')
else:
    ex = ''
    if "export 'ui_extra.dart';" not in s:
        ex += "export 'ui_extra.dart';\n"
    ex += "export 'ui_extra2.dart';\n"
    s = s.replace(imp, imp + ex, 1)
files[X] = s

# ---------------- main.dart: mobil bayragi
sub1('main.dart', "Store.prefs = await SharedPreferences.getInstance();",
     "UiX.mobile = true;\n  Store.prefs = await SharedPreferences.getInstance();")

# ---------------- posters.dart
P = 'posters.dart'
sub1(P, "import 'dart:async';", "import 'dart:async';\nimport 'dart:ui' show ImageFilter;")
sub1(P, "return Navigator.push(c, MaterialPageRoute(builder: (_) => w));",
 "final Route<void> r =\n      UiX.mobile ? UiX.route(w) : MaterialPageRoute<void>(builder: (_) => w);\n  return Navigator.push<void>(c, r);", 'openItem')

between(P, "class Poster extends StatelessWidget {", "class PosterGrid extends StatefulWidget {",
r"""class Poster extends StatelessWidget {
  final Item item;
  final VoidCallback onTap;
  const Poster(this.item, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) {
    const empty = ColoredBox(
        color: Color(0xFF1A1C24), child: Center(child: Icon(Icons.movie)));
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
                              border: Border.all(color: Colors.white10),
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
                                    ? _PosterFallback(
                                        title: item.title, fallback: empty)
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
                                              color: const Color(0xE6B71C1C),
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

""", 'Poster sinifi')

sub1(P, "final List<Item> items;\n  const PosterGrid(this.x, this.items, {super.key});",
 "final List<Item> items;\n  final int sort0;\n  const PosterGrid(this.x, this.items, {this.sort0 = 0, super.key});", 'PosterGrid ctor')
sub1(P, "String q = '';\n  int sort = 0;\n  bool good = false;",
 "String q = '';\n  late int sort = widget.sort0;\n  bool good = false;", 'PosterGrid sort')

# ana ekran: buyuk "devam et" kartlari, Tumu baglantilari, iskelet
sub1(P, "Widget strip(List<Item> l, {bool removable = false}) => SizedBox(\n      height: 210,",
 "Widget strip(List<Item> l, {bool removable = false, bool big = false}) => SizedBox(\n      height: big ? 262 : 210,", 'strip imza')
sub1(P, "width: 128,\n              padding: const EdgeInsets.symmetric(horizontal: 4),\n              child: Stack(children: [",
 "width: big ? 160 : 128,\n              padding: const EdgeInsets.symmetric(horizontal: 4),\n              child: Stack(children: [", 'strip genislik')
sub1(P, "return const SizedBox(\n              height: 210, child: Center(child: CircularProgressIndicator()));",
 "return const SkeletonStrip();", 'iskelet')
sub1(P, "Widget title(String t) => Padding(",
 """Widget allLink(String t, Future<List<Item>> Function() f, int sort) =>
      TextButton(
          onPressed: () => Navigator.push(
              context, UiX.route(AllScreen(widget.x, t, f(), sort))),
          child: const Text('Tümü'));

  Widget title(String t) => Padding(""", 'allLink')
sub1(P, "action: IconButton(\n              tooltip: 'Güncelle',",
 "action: Row(mainAxisSize: MainAxisSize.min, children: [\n            allLink('En beğenilen filmler', () => allMovies, 1),\n            IconButton(\n              tooltip: 'Güncelle',", 'top action')
sub1(P, "onPressed: refreshAll)),\n      if (recent.isNotEmpty)",
 "onPressed: refreshAll)])),\n      if (recent.isNotEmpty)", 'top action kapanis')
sub1(P, "section('İzlemeye devam et', strip(recent, removable: true),",
 "section('İzlemeye devam et', strip(recent, removable: true, big: true),", 'devam et')
sub1(P, "section('Yeni eklenen filmler', remote(movies)),",
 "section('Yeni eklenen filmler', remote(movies),\n          action: allLink('Yeni eklenen filmler', () => allMovies, 0)),", 'filmler')
sub1(P, "section('Yeni eklenen / güncellenen diziler', remote(series)),",
 "section('Yeni eklenen / güncellenen diziler', remote(series),\n          action: allLink('Diziler', () => widget.x.items(Kind.series), 0)),", 'diziler')

# poster resmi iskeleti
sub1(P, "cacheWidth: 360, errorBuilder: (_, __, ___) {",
 "cacheWidth: 360, loadingBuilder: (c, ch, p) => p == null ? ch : const ShimmerBox(), errorBuilder: (_, __, ___) {", 'resim iskeleti')

# detay sayfasi: mobilde yeni tasarim, TV eskisini kullanir
sub1(P, "@override\n  Widget build(BuildContext context) {\n    final i = widget.item;\n    final pos = Store.position(i);\n    final fav = Store.isFavorite(i);\n    return Scaffold(\n        appBar: AppBar(title: Text(i.name), actions: [",
r"""@override
  Widget build(BuildContext context) =>
      UiX.mobile ? _mobileBuild(context) : _tvBuild(context);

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

  Widget _mobileBuild(BuildContext context) {
    final i = widget.item;
    final pos = Store.position(i);
    final fav = Store.isFavorite(i);
    final mq = MediaQuery.of(context);
    final posterH = (mq.size.height * 0.38).clamp(200.0, 340.0).toDouble();
    Widget plain(String t, {Color c = Colors.white70, double fs = 14}) =>
        Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(t, style: TextStyle(color: c, fontSize: fs, height: 1.4)));
    return Scaffold(
        backgroundColor: Colors.black,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            actions: [
              if (!episode)
                IconButton(
                    icon: Icon(fav ? Icons.star : Icons.star_border),
                    onPressed: () async {
                      await Store.toggle(i);
                      if (mounted) setState(() {});
                    })
            ]),
        body: Stack(children: [
          if (i.icon.isNotEmpty)
            Positioned.fill(
                child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                    child: Image.network(i.icon,
                        fit: BoxFit.cover,
                        cacheWidth: 240,
                        errorBuilder: (_, __, ___) => const SizedBox()))),
          Positioned.fill(
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withOpacity(0.30),
                            Colors.black.withOpacity(0.80),
                            Colors.black
                          ],
                          stops: const [0.0, 0.55, 1.0])))),
          ListView(
              padding: EdgeInsets.fromLTRB(
                  18, mq.padding.top + kToolbarHeight + 4, 18, 32),
              children: [
                if (i.icon.isNotEmpty)
                  Center(
                      child: Container(
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: const [
                                BoxShadow(
                                    color: Color(0x66E53935),
                                    blurRadius: 28,
                                    offset: Offset(0, 8))
                              ]),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: Image.network(i.icon,
                                  height: posterH,
                                  errorBuilder: (_, __, ___) =>
                                      SizedBox(height: posterH))))),
                const SizedBox(height: 18),
                Text(episode ? i.name : i.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                FutureBuilder<Map<String, String>>(
                    future: info,
                    builder: (_, s) {
                      final m = s.data ?? <String, String>{};
                      final yr = Extras.year(i) > 0
                          ? '${Extras.year(i)}'
                          : _first4(
                              '${m['releasedate'] ?? m['releaseDate'] ?? ''}');
                      final dur = _dur(m);
                      final g = (m['genre'] ?? '')
                          .split(RegExp(r'[,/]'))
                          .first
                          .trim();
                      final r = double.tryParse(m['rating'] ?? '') ??
                          i.score.toDouble();
                      return Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (r > 0)
                              UiPill(r.toStringAsFixed(1), icon: Icons.star),
                            if (yr.isNotEmpty)
                              UiPill(yr, icon: Icons.calendar_today),
                            if (dur.isNotEmpty)
                              UiPill(dur, icon: Icons.schedule),
                            if (g.isNotEmpty) UiPill(g),
                            for (final b in Extras.badges(i)) UiPill(b),
                          ]);
                    }),
                const SizedBox(height: 18),
                if (!series) ...[
                  FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFE53935),
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16))),
                      onPressed: () => play(i),
                      icon: const Icon(Icons.play_arrow_rounded, size: 28),
                      label: Text(pos > 10 ? 'Devam et (${time(pos)})' : 'İzle',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700))),
                  if (pos > 10)
                    TextButton(
                        onPressed: () => play(i, restart: true),
                        child: const Text('Baştan başlat')),
                ],
                if (!episode)
                  Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(46),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16))),
                          onPressed: trailer,
                          icon: const Icon(Icons.smart_display),
                          label: const Text('Fragman'))),
                FutureBuilder<Map<String, String>>(
                    future: info,
                    builder: (_, s) {
                      final m = s.data ?? <String, String>{};
                      String v(String k) => m[k] ?? '';
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (v('plot').isNotEmpty) plain(v('plot')),
                            if (v('director').isNotEmpty)
                              plain('Yönetmen: ${v('director')}',
                                  c: Colors.white54, fs: 13),
                            if (v('cast').isNotEmpty)
                              plain('Oyuncular: ${v('cast')}',
                                  c: Colors.white54, fs: 13),
                          ]);
                    }),
                if (series)
                  FutureBuilder<Map<String, List<Item>>>(
                      future: seasons,
                      builder: (_, s) {
                        if (s.hasError) {
                          return const Padding(
                              padding: EdgeInsets.only(top: 16),
                              child: Text('Bölümler yüklenemedi'));
                        }
                        if (!s.hasData) {
                          return const Padding(
                              padding: EdgeInsets.only(top: 24),
                              child:
                                  Center(child: CircularProgressIndicator()));
                        }
                        return Container(
                            margin: const EdgeInsets.only(top: 16),
                            decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.06),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: Colors.white10)),
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: Column(children: [
                                  for (final season in s.data!.entries)
                                    ExpansionTile(
                                        shape: const Border(),
                                        collapsedShape: const Border(),
                                        title: Text('Sezon ${season.key}'),
                                        children: [
                                          for (final e in season.value)
                                            ListTile(
                                                title: Text(e.name),
                                                leading: const Icon(
                                                    Icons.play_arrow),
                                                subtitle: Store.position(e) > 10
                                                    ? Text(
                                                        'Kaldığın yer: ${time(Store.position(e))}')
                                                    : null,
                                                onTap: () => play(e))
                                        ])
                                ])));
                      }),
              ]),
        ]));
  }

  Widget _tvBuild(BuildContext context) {
    final i = widget.item;
    final pos = Store.position(i);
    final fav = Store.isFavorite(i);
    return Scaffold(
        appBar: AppBar(title: Text(i.name), actions: [""", 'Detay build')

# ---------------- player.dart: cift dokunus +-10 sn gostergesi (sadece mobil)
R = 'player.dart'
sub1(R, "seekOnDoubleTap: !live,", "seekOnDoubleTap: !live && !UiX.mobile,", 'seekOnDoubleTap')
sub1(R, "onPointerDown: (_) => _armHudAutoHide(),",
 "onPointerDown: (e) {\n              _armHudAutoHide();\n              if (UiX.mobile) _tapWatch(e);\n            },", 'listener')
sub1(R, "void _armHudAutoHide() {",
r"""String? _tapMsg;
  bool _tapRight = true;
  int _tapAcc = 0, _lastTapMs = 0;
  Offset _lastTapPos = Offset.zero;
  Timer? _tapMsgT;

  // Cift dokunus: sol/sag yarida 10 sn geri/ileri (yalnizca mobil)
  void _tapWatch(PointerDownEvent e) {
    if (live) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final near = (e.position - _lastTapPos).distance < 80;
    if (now - _lastTapMs < 320 && near) {
      final w = MediaQuery.of(context).size.width;
      final right = e.position.dx > w / 2;
      final dur = player.state.duration;
      var t = player.state.position + Duration(seconds: right ? 10 : -10);
      if (t < Duration.zero) t = Duration.zero;
      if (dur > Duration.zero && t > dur) t = dur;
      player.seek(t);
      if (_tapMsg == null || _tapRight != right) _tapAcc = 0;
      _tapAcc += 10;
      _tapMsgT?.cancel();
      setState(() {
        _tapRight = right;
        _tapMsg = '${right ? '+' : '-'}$_tapAcc sn';
      });
      _tapMsgT = Timer(const Duration(milliseconds: 800), () {
        if (mounted) setState(() => _tapMsg = null);
      });
      _lastTapMs = 0;
    } else {
      _lastTapMs = now;
      _lastTapPos = e.position;
    }
  }

  void _armHudAutoHide() {""", 'tapWatch')
sub1(R, "if (!live && introShow && nextIn == null)",
r"""if (_tapMsg != null)
              Positioned.fill(
                  child: IgnorePointer(
                      child: Align(
                          alignment: _tapRight
                              ? const Alignment(0.7, 0)
                              : const Alignment(-0.7, 0),
                          child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 10),
                              decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(30)),
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                        _tapRight
                                            ? Icons.fast_forward
                                            : Icons.fast_rewind,
                                        color: Colors.white),
                                    const SizedBox(width: 6),
                                    Text(_tapMsg!,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16)),
                                  ]))))),
            if (!live && introShow && nextIn == null)""", 'gosterge')
sub1(R, "doneSub?.cancel();\n    final h = _handoff;",
 "doneSub?.cancel();\n    _tapMsgT?.cancel();\n    final h = _handoff;", 'dispose')

if errs:
    print('HATA - hicbir dosya degistirilmedi:')
    for e in errs:
        print(' -', e)
    sys.exit(1)

for n, s in files.items():
    p = L / n
    b = p.with_name(n + '.yedek_mobil')
    if not b.exists():
        shutil.copy(p, b)
    p.write_text(s, encoding='utf-8')
print('Mobil yama tamam:', ', '.join(sorted(files)))
