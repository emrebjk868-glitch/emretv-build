import re, sys, shutil, pathlib, py_compile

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

for need in ('tv_fancy.dart', 'tv_wide.dart'):
    if not (L / need).exists():
        sys.exit(f'lib/{need} yok. Once zip dosyasini ac.')
if 'tv_fancy.dart' in load('posters.dart'):
    sys.exit('Yama zaten uygulanmis')

# 1) UiX.tv bayragi
sub1('ui_extra2.dart', 'static bool mobile = false;',
     'static bool mobile = false;\n  static bool tv = false;')
# 2) TV main
sub1('main_tv.dart', 'MediaKit.ensureInitialized();',
     'MediaKit.ensureInitialized();\n  UiX.tv = true;')
sub1('main_tv.dart', "part 'tv_extra.dart';",
     "part 'tv_extra.dart';\npart 'tv_wide.dart';")
# 3) gecis
sub1('posters.dart', 'UiX.mobile ? UiX.route(w) :',
     '(UiX.mobile || UiX.tv) ? UiX.route(w) :')
# 4) detay
sub1('posters.dart', "import 'extras.dart';",
     "import 'extras.dart';\nimport 'tv_fancy.dart';")
sub1('posters.dart',
     'UiX.mobile ? _mobileBuild(context) : _tvBuild(context);',
     '''UiX.mobile
          ? _mobileBuild(context)
          : (UiX.tv ? _tvFancyBuild(context) : _tvBuild(context));

  Widget _tvFancyBuild(BuildContext context) => TvFxDetail(
      item: widget.item,
      series: series,
      episode: episode,
      info: info,
      seasons: seasons,
      onPlay: (e, r) => play(e, restart: r),
      onTrailer: trailer,
      onFav: () => Store.toggle(widget.item));''')
# 5) poster iskeleti
sub1('main_tv.dart', '''child: Image.network(i.icon,
            fit: BoxFit.contain,
            cacheWidth: 320,
            gaplessPlayback: true,''',
     '''child: Image.network(i.icon,
            fit: BoxFit.contain,
            cacheWidth: 320,
            gaplessPlayback: true,
            loadingBuilder: (c, ch, p) => p == null ? ch : const ShimmerBox(),''')
sub1('main_tv.dart', '''return Image.network(i.icon,
      fit: BoxFit.cover,
      cacheWidth: 600,
      gaplessPlayback: true,''',
     '''return Image.network(i.icon,
      fit: BoxFit.cover,
      cacheWidth: 600,
      gaplessPlayback: true,
      loadingBuilder: (c, ch, p) => p == null ? ch : const ShimmerBox(),''')
# 6) TvRow "Tumu"
sub1('main_tv.dart', '''  final Xtream x;
  const TvRow(this.title, this.items, this.x, {super.key});''',
     '''  final Xtream x;
  final VoidCallback? onAll;
  const TvRow(this.title, this.items, this.x, {this.onAll, super.key});''')
sub1('main_tv.dart', '''                      fontSize: _s(context, 22),
                      fontWeight: FontWeight.w700)),
            ])),
        SizedBox(
            height: _s(context, 150) * 1.5 + _s(context, 82),''',
     '''                      fontSize: _s(context, 22),
                      fontWeight: FontWeight.w700)),
              if (onAll != null) ...[
                const SizedBox(width: 18),
                TvTile(
                    scale: 1.06,
                    onTap: onAll!,
                    builder: (c, f) => Container(
                        padding: EdgeInsets.symmetric(
                            horizontal: _s(c, 14), vertical: _s(c, 5)),
                        decoration: BoxDecoration(
                            color: f ? Colors.white : const Color(0xFF1E1E28),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: f ? Colors.white : Colors.white24)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('Tümü',
                              style: TextStyle(
                                  color: f ? Colors.black : Colors.white,
                                  fontSize: _s(c, 14),
                                  fontWeight: FontWeight.w700)),
                          Icon(Icons.chevron_right_rounded,
                              size: _s(c, 18),
                              color: f ? Colors.black : Colors.white),
                        ]))),
              ],
            ])),
        SizedBox(
            height: _s(context, 150) * 1.5 + _s(context, 82),''')
# TvGrid baslangic siralamasi
sub1('main_tv.dart', 'const TvGrid(this.d, this.kind, {super.key});',
     'final int sort0;\n  const TvGrid(this.d, this.kind, {this.sort0 = 0, super.key});')
sub1('main_tv.dart', '  int sort = 0;\n  bool good = false, edit = false;',
     '  late int sort = widget.sort0;\n  bool good = false, edit = false;')
# ana sayfa rafları
sub1('main_tv.dart', '''TvRow(
                      'İzlemeye devam et',
                      Store.recent()
                          .where((i) => i.kind != Kind.live)
                          .toList(),
                      d.x),
                if (top.isNotEmpty) TvRow('En Beğenilenler', top, d.x),
                if (newMovies.isNotEmpty) TvRow('Yeni Filmler', newMovies, d.x),
                if (newSeries.isNotEmpty) TvRow('Yeni Diziler', newSeries, d.x),''',
     '''TvWideRow(
                      'İzlemeye devam et',
                      Store.recent()
                          .where((i) => i.kind != Kind.live)
                          .toList(),
                      d.x),
                if (top.isNotEmpty)
                  TvRow('En Beğenilenler', top, d.x,
                      onAll: () => _tvAll(c, d, Kind.movie, 1)),
                if (newMovies.isNotEmpty)
                  TvRow('Yeni Filmler', newMovies, d.x,
                      onAll: () => _tvAll(c, d, Kind.movie, 0)),
                if (newSeries.isNotEmpty)
                  TvRow('Yeni Diziler', newSeries, d.x,
                      onAll: () => _tvAll(c, d, Kind.series, 0)),''')
sub1('main_tv.dart', 'class TvHomePage extends StatefulWidget {',
     '''void _tvAll(BuildContext c, TvData d, Kind k, int sort) =>
    Navigator.push<void>(
        c,
        UiX.route(Scaffold(
            backgroundColor: _bg,
            body: SafeArea(child: TvGrid(d, k, sort0: sort)))));

class TvHomePage extends StatefulWidget {''')
# 7) oynatici: sadece TV
sub1('player.dart', 'final player = Player();',
     '''final player = Player(
      configuration: PlayerConfiguration(
          bufferSize: UiX.tv ? 128 * 1024 * 1024 : 32 * 1024 * 1024));''')
sub1('player.dart', '''final props = live
            ? const [''',
     '''final props = UiX.tv
            ? const [
                ['hwdec', 'mediacodec,mediacodec-copy'],
                ['profile', 'fast'],
                ['scale', 'bilinear'],
                ['cscale', 'bilinear'],
                ['dscale', 'bilinear'],
                ['deband', 'no'],
                ['dither-depth', 'no'],
                ['interpolation', 'no'],
                ['video-sync', 'audio'],
                ['framedrop', 'decoder+vo'],
                ['vd-lavc-skiploopfilter', 'nonref'],
                ['vd-lavc-fast', 'yes'],
                ['cache', 'yes'],
                ['cache-secs', '40'],
                ['demuxer-max-bytes', '96MiB'],
                ['demuxer-max-back-bytes', '16MiB'],
                ['demuxer-readahead-secs', '30'],
                ['network-timeout', '20'],
                [
                  'stream-lavf-o',
                  'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5'
                ],
              ]
            : live
            ? const [''')

if errs:
    print('HATA, hicbir dosya degismedi:')
    print('\n'.join(errs))
    sys.exit(1)

for n, s in files.items():
    shutil.copy(L / n, L / (n + '.yedek_tv4'))
    (L / n).write_text(s, encoding='utf-8')

# parantez dengesi (kaba)
for n in files:
    t = (L / n).read_text(encoding='utf-8')
    for a, b in ('()', '[]', '{}'):
        if t.count(a) != t.count(b):
            print(f'UYARI: {n} {a}{b} dengesiz', t.count(a), t.count(b))
py_compile.compile(__file__, doraise=True)
print('Tamam. Degisen:', ', '.join(files))
