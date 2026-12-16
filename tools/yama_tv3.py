import re, sys, shutil, pathlib

L = pathlib.Path('lib')
errs = []
files = {}

def load(n):
    if n not in files:
        p = L / n
        files[n] = p.read_text(encoding='utf-8')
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

if "part 'tv_extra.dart'" in load('main_tv.dart'):
    sys.exit('Yama zaten uygulanmis')
if not (L / 'tv_extra.dart').exists():
    sys.exit('lib/tv_extra.dart yok. Once zip dosyasini ac.')

M = 'main_tv.dart'
# ---- ice aktarmalar
sub1(M, "import 'store.dart';", "import 'store.dart';\nimport 'extras.dart';")
sub1(M, "part 'tv_login.dart';", "part 'tv_login.dart';\npart 'tv_extra.dart';")

# ---- tema (odak cercevesi) + splash
sub1(M, "scaffoldBackgroundColor: _bg),\n      home: widget.x == null ? const TvLogin() : TvHome(widget.x!));",
 """scaffoldBackgroundColor: _bg,
          focusColor: const Color(0x55FFFFFF),
          filledButtonTheme: FilledButtonThemeData(style: tvFocusStyle),
          outlinedButtonTheme: OutlinedButtonThemeData(style: tvFocusStyle),
          textButtonTheme: TextButtonThemeData(style: tvFocusStyle),
          iconButtonTheme: IconButtonThemeData(style: tvFocusStyle)),
      home: SplashGate(
          widget.x == null ? const TvLogin() : TvHome(widget.x!)));""", 'tema')

# ---- veri: yenilenebilir
between(M, "class TvData {", "// ---------------------------------------------------------------- ortak parcalar",
r'''class TvData {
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

  /// Guncelle: tum listeleri sunucudan yeniden cek
  void reload() {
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

''')

# ---- poster: rozet + ilerleme + baslik/yil
sub1(M, "_img(c, item),", "_img(c, item),\n                                  Positioned.fill(\n                                      child: IgnorePointer(\n                                          child: Extras.overlay(item))),")
sub1(M, "onTap: () => openItem(context, x, item),",
     "onTap: () async {\n            await openItem(context, x, item);\n            Refresh.tick.value++;\n          },")
sub1(M, """const SizedBox(height: 6),
                    Text(item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: f ? Colors.white : Colors.white70,
                            fontSize: _s(c, 13))),""",
r'''const SizedBox(height: 6),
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
                              color: Colors.white54, fontSize: _s(c, 11))),''', 'poster baslik')

# ---- hero: dogrudan oynatmak yerine detay sayfasi
s = load(M)
m = re.search(r'  void _openItem\(Item item\) \{.*?\n  \}\n', s, re.S)
if not m:
    errs.append('main_tv: hero _openItem yok')
else:
    files[M] = s[:m.start()] + "  void _openItem(Item item) {\n    openItem(context, widget.x, item).then((_) => Refresh.tick.value++);\n  }\n" + s[m.end():]

# ---- ana ekran: gercek guncelleme + izlemeye devam et
sub1(M, """void _reload() {
    setState(() {
      _rev++;
    });
  }""",
r'''void _reload() {
    widget.d.reload();
    setState(() {
      _rev++;
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Listeler yenileniyor...'),
        duration: Duration(seconds: 2)));
  }''', 'reload')
sub1(M, "if (top.isNotEmpty) TvRow('En Beğenilenler', top, d.x),",
r'''if (Store.recent().where((i) => i.kind != Kind.live).isNotEmpty)
                  TvRow(
                      'İzlemeye devam et',
                      Store.recent()
                          .where((i) => i.kind != Kind.live)
                          .toList(),
                      d.x),
                if (top.isNotEmpty) TvRow('En Beğenilenler', top, d.x),''')

# ---- film / dizi: siralama, puan filtresi, kategori gizleme
between(M, "class TvGrid extends StatefulWidget {", "// ---------------------------------------------------------------- arama",
r'''class TvGrid extends StatefulWidget {
  final TvData d;
  final Kind kind;
  const TvGrid(this.d, this.kind, {super.key});
  @override
  State<TvGrid> createState() => _TvGridState();
}

class _TvGridState extends State<TvGrid> {
  List<Category> cats = [];
  Category? cat; // null = Tümü
  int sort = 0;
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

''', 'TvGrid')

# ---- arama: son aramalar
sub1(M, "_msg('Aramak için en az 2 harf yaz.')",
r'''(c.text.trim().length < 2
                        ? Extras.recentBox((q) {
                            c.text = q;
                            _run(q);
                          }, () {
                            if (mounted) setState(() {});
                          })
                        : _msg('Sonuç bulunamadı.'))''', 'arama bos')
sub1(M, """setState(() {
        res = out;
        busy = false;
      });""", """setState(() {
        res = out;
        busy = false;
      });
      if (out.isNotEmpty) Extras.addQuery(raw);""", 'arama kaydet')

# ---- favoriler: siralama + gecmisi temizle
between(M, "class TvFav extends StatelessWidget {", "// ---------------------------------------------------------------- kabuk",
r'''class TvFav extends StatelessWidget {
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

''', 'TvFav')

# ---- kabuk: ayarlar sekmesi, logo, yenileme dinleyicisi
sub1(M, "Icons.star_rounded\n  ];", "Icons.star_rounded,\n    Icons.settings_rounded\n  ];")
sub1(M, "'Favoriler'\n  ];", "'Favoriler',\n    'Ayarlar'\n  ];")
sub1(M, "default:\n        return TvHomePage(d, key: const ValueKey(0));",
        "case 7:\n        return const TvSettings(key: ValueKey(7));\n      default:\n        return TvHomePage(d, key: const ValueKey(0));")
sub1(M, "late final TvData d = TvData(widget.x);",
r'''late final TvData d = TvData(widget.x);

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
    super.dispose();
  }''', 'TvHome init')
between(M, "child: Row(children: [\n                    Text('Emre',", "for (var i = 0; i < _names.length; i++)",
r'''child: Row(children: [
                    Image.asset('assets/logo.png',
                        height: _s(context, 40),
                        errorBuilder: (_, __, ___) => const SizedBox()),
                    SizedBox(width: _s(context, 8)),
                    Text('Emre',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: _s(context, 28),
                            fontWeight: FontWeight.w800)),
                    Text('TV',
                        style: TextStyle(
                            color: _red,
                            fontSize: _s(context, 28),
                            fontWeight: FontWeight.w800)),
                  ])),
              ''', 'sidebar logo')

# ---- giris ekrani logosu
sub1('tv_login.dart', "Row(mainAxisAlignment: MainAxisAlignment.center, children: [\n                  Text('Emre',",
r'''Image.asset('assets/logo.png',
                    height: _s(context, 90),
                    errorBuilder: (_, __, ___) => const SizedBox()),
                SizedBox(height: _s(context, 10)),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('Emre',''', 'login logo')

# ---- canli TV: kategori gizleme
T = 'tv_live.dart'
sub1(T, "Category? cat;\n  Future<List<Item>>? chans;", "Category? cat;\n  List<Category> allReal = [];\n  bool edit = false;\n  Future<List<Item>>? chans;")
sub1(T, "final hid = Store.hidden(Kind.live);\n      final real", "allReal = l;\n      final hid = Store.hidden(Kind.live);\n      final real", 'live allReal')
sub1(T, "void _load() {",
r'''List<Category> get shownCats => edit
      ? [...cats.where((c) => c.id.startsWith('__')), ...allReal]
      : cats;

  Future<void> _toggleEdit() async {
    if (!edit && !await askPin(context)) return;
    if (!mounted) return;
    setState(() {
      edit = !edit;
      if (!edit) {
        final hid = Store.hidden(Kind.live);
        cats = [
          ...cats.where((c) => c.id.startsWith('__')),
          ...allReal.where((c) => !hid.contains(c.id))
        ];
        if (cat != null && !cats.any((c) => c.id == cat!.id)) {
          cat = cats.first;
          _load();
        }
      }
    });
  }

  Future<void> _hideToggle(Category k) async {
    if (k.id.startsWith('__')) return;
    final h = Store.hidden(Kind.live).contains(k.id);
    await Store.setHidden(Kind.live, k.id, !h);
    if (mounted) setState(() {});
  }

  Widget _editTile(BuildContext c) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TvTile(
          scale: 1.03,
          onTap: _toggleEdit,
          builder: (c, f) => Container(
              padding:
                  EdgeInsets.symmetric(horizontal: 14, vertical: _s(c, 12)),
              decoration: BoxDecoration(
                  color: f ? Colors.white : const Color(0x33E53935),
                  borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Icon(edit ? Icons.check_rounded : Icons.tune_rounded,
                    size: _s(c, 18),
                    color: f ? Colors.black : Colors.white70),
                const SizedBox(width: 8),
                Text(edit ? 'Bitti' : 'Düzenle',
                    style: TextStyle(
                        color: f ? Colors.black : Colors.white,
                        fontSize: _s(c, 15))),
              ]))));

  void _load() {''', 'live methods')
sub1(T, "itemCount: cats.length,\n                itemBuilder: (c, i) {\n                  final k = cats[i];",
        "itemCount: shownCats.length + 1,\n                itemBuilder: (c, i) {\n                  if (i == shownCats.length) return _editTile(c);\n                  final k = shownCats[i];", 'live liste')
sub1(T, "onTap: () => _pick(k, now: true),\n                          onFocus: () => _pick(k),",
        "onTap: () {\n                            if (edit) {\n                              _hideToggle(k);\n                            } else {\n                              _pick(k, now: true);\n                            }\n                          },\n                          onFocus: () {\n                            if (!edit) _pick(k);\n                          },", 'live tap')
sub1(T, "color: f ? Colors.black : Colors.white,\n                                      fontSize: _s(c, 15),",
        "color: f\n                                          ? Colors.black\n                                          : (edit &&\n                                                  Store.hidden(Kind.live)\n                                                      .contains(k.id))\n                                              ? Colors.white38\n                                              : Colors.white,\n                                      fontSize: _s(c, 15),", 'live dim')

# ---- oynatici: kumandayla intro atla / sonraki bolum
P = 'player.dart'
sub1(P, """if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter) {
      player.playOrPause();
      return true;
    }""",
r'''if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter) {
      if (nextIn != null) {
        goNext();
        return true;
      }
      if (!live && introShow) {
        skipIntro();
        setState(() => introShow = false);
        return true;
      }
      player.playOrPause();
      return true;
    }''', 'player OK')
sub1(P, "Text('Sonraki bölüm $nextIn sn'),", "Text('Sonraki bölüm $nextIn sn  (OK: şimdi geç)'),")
sub1(P, "label: const Text('İntroyu atla')", "label: const Text('İntroyu atla (OK)')")
sub1(P, "introTimer = Timer(const Duration(seconds: 5), () {", "introTimer = Timer(const Duration(seconds: 8), () {")

# ---- film detay: izle dugmesine odak
s = load('posters.dart')
if 'autofocus: true' not in s[s.find('class DetailScreen'):]:
    sub1('posters.dart', "FilledButton.icon(\n                onPressed: () => play(i),",
         "FilledButton.icon(\n                autofocus: true,\n                onPressed: () => play(i),", 'detay autofocus')

# ---- TV banner + yedek
pa = pathlib.Path('tools/patch_android.py')
t = pa.read_text()
if '@drawable/tv_banner' not in t:
    t = t.replace('android:banner="@mipmap/ic_launcher"', 'android:banner="@drawable/tv_banner"')
    pa.write_text(t)

# ---- tvFocusStyle tanimi (tv_extra.dart sonuna)
ex = (L / 'tv_extra.dart').read_text()
if 'tvFocusStyle' not in ex:
    ex += r'''
// Tum Material dugmelerde TV odak cercevesi
final ButtonStyle tvFocusStyle = ButtonStyle(
    side: MaterialStateProperty.resolveWith<BorderSide?>((s) =>
        s.contains(MaterialState.focused)
            ? const BorderSide(color: Colors.white, width: 3)
            : null));
'''
    (L / 'tv_extra.dart').write_text(ex)

if errs:
    print('HATA - hicbir dosya degistirilmedi:')
    for e in errs:
        print(' -', e)
    sys.exit(1)

for n, s in files.items():
    p = L / n
    b = p.with_name(n + '.yedek_tv3')
    if not b.exists():
        shutil.copy(p, b)
    p.write_text(s, encoding='utf-8')
print('TV yamasi tamam:', ', '.join(sorted(files)))
