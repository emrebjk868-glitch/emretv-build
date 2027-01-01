import 'skeleton.dart';
import 'btns.dart';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'discover.dart';
import 'extras.dart';
import 'notify.dart';
import 'posters.dart';
import 'store.dart';
import 'tv_theme.dart';

void go(BuildContext c, Widget w) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => w));

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  final s = TextEditingController(),
      u = TextEditingController(),
      p = TextEditingController();
  bool busy = false;

  @override
  void initState() {
    super.initState();
    s.text = const String.fromEnvironment('XT_SERVER');
    u.text = const String.fromEnvironment('XT_USER');
    p.text = const String.fromEnvironment('XT_PASS');
  }

  Future<void> submit() async {
    setState(() => busy = true);
    try {
      final x = Xtream(s.text, u.text.trim(), p.text.trim());
      await x.login();
      await Store.save(x);
      if (!mounted) return;
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => HomeScreen(x)));
    } catch (e) {
      if (!mounted) return;
      // Hata metninde adres/şifre görünmesin
      final m = '$e'.contains('hatalı') ? 'Kullanıcı adı veya şifre hatalı'
          : 'Bağlanılamadı. Linki ve interneti kontrol et.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(TextEditingController c, String label, [bool hide = false]) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
              controller: c,
              obscureText: hide,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                  labelText: label,
            filled: true,
            fillColor: const Color(0x14FFFFFF),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0x26FFFFFF))),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0x26FFFFFF))),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                    BorderSide(color: TvTheme.p.mark, width: 1.2)))));

  @override
  Widget build(BuildContext context) => Scaffold(
      body: Center(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/logo.png',
                  height: 64, errorBuilder: (_, __, ___) => const SizedBox()),
              const SizedBox(width: 10),
              Text.rich(
                  TextSpan(children: [
                    const TextSpan(
                        text: 'Emre',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                    TextSpan(
                        text: 'TV',
                        style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: TvTheme.p.mark)),
                  ]),
                  style: const TextStyle(fontSize: 38)),
            ]),
                const SizedBox(height: 24),
                field(s, 'Sunucu linki (http://...:port)'),
                field(u, 'Kullanıcı adı'),
                field(p, 'Şifre', true),
                SizedBox(
                  width: double.infinity,
                  child: lampBtn(
                      onPressed: busy ? null : submit,
                      icon: Icons.login_rounded,
                      label: Text(busy ? 'Bağlanıyor...' : 'Giriş yap'))),
              ]))));
}

Future<String?> promptText(BuildContext c, String title) {
  final t = TextEditingController();
  return showDialog<String>(
      context: c,
      builder: (d) => AlertDialog(
              title: Text(title),
              content: TextField(
                  controller: t,
                  autofocus: true,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 8),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(d),
                    child: const Text('İptal')),
                FilledButton(
                    onPressed: () => Navigator.pop(d, t.text.trim()),
                    child: const Text('Tamam')),
              ]));
}

/// PIN yoksa true; varsa doğru girilirse true.
Future<bool> askPin(BuildContext c) async {
  if (Store.pin().isEmpty) return true;
  final p = await promptText(c, 'PIN gir');
  if (p == Store.pin()) return true;
  if (p != null && c.mounted) {
    ScaffoldMessenger.of(c)
        .showSnackBar(const SnackBar(content: Text('PIN yanlış')));
  }
  return false;
}

class HomeScreen extends StatefulWidget {
  final Xtream x;
  const HomeScreen(this.x, {super.key});
  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> {
  int tab = 0;
  int favRev = 0;
  final pc = PageController();

  @override
  void dispose() {
    Refresh.tick.removeListener(_rf);
    pc.dispose();
    super.dispose();
  }

  /// Sekmeye kaydırarak git. Uzak sekmede aradakileri yüklemeden komşuya
  /// atlayıp son adımı animasyonla yapar.
  void goTab(int i) {
    if (!pc.hasClients || i == tab) return;
    final cur = pc.page?.round() ?? tab;
    if ((i - cur).abs() > 1) pc.jumpToPage(i > cur ? i - 1 : i + 1);
    pc.animateToPage(i,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic);
  }

  Widget pageFor(int t) {
    switch (t) {
      case 0:
        return NewScreen(widget.x);
      case 1:
        return LiveHome(widget.x, key: ValueKey('live${Refresh.tick.value}'));
      case 2:
      case 3:
        return CategoryList(widget.x, Kind.values[t - 1],
            key: ValueKey('cat$t-${Refresh.tick.value}'));
      case 4:
        return ItemList(widget.x, Store.favorites(),
            key: ValueKey('fav$favRev'), reorderable: true, onChanged: () => setState(() {}));
      default:
        return DiscoverScreen(widget.x);
    }
  }

  @override
  void initState() {
    super.initState();
    Refresh.tick.addListener(_rf);
    Notifier.start().catchError((_) {}).whenComplete(() => Notifier.check().catchError((_) => 0));
  }

  void _rf() {
    if (mounted) setState(() {});
  }

  void say(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m)));

  Future<void> openSearch(BuildContext c) => Navigator.push(
      c, MaterialPageRoute(builder: (_) => SearchScreen(widget.x)));

  Future<void> setPin() async {
    if (!await askPin(context) || !mounted) return;
    final p = await promptText(context, 'Yeni PIN (en az 4 hane)');
    if (p == null) return;
    if (p.length < 4) {
      say('PIN en az 4 hane olmalı');
      return;
    }
    await Store.setPin(p);
    say('PIN kaydedildi');
  }

  Future<void> removePin() async {
    if (!await askPin(context)) return;
    await Store.setPin('');
    say('PIN kaldırıldı');
  }

  Future<void> checkNow() async {
    say('Kontrol ediliyor...');
    try {
      final n = await Notifier.check();
      say(n == 0 ? 'Yeni bölüm yok' : '$n dizide yeni bölüm var');
    } catch (_) {
      say('Kontrol edilemedi');
    }
  }

  void settings() => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: StatefulBuilder(
          builder: (sc, setSheet) => ListView(shrinkWrap: true, children: [
            ListTile(
                leading: const Icon(Icons.palette),
                title: const Text('Tema seçimi'),
                subtitle: Text('${TvTheme.p.name} (${TvTheme.all.length} tema)'),
                onTap: () {
                  Navigator.pop(c);
                  showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (tc) => SafeArea(
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.fromLTRB(20, 16, 20, 6),
                                  child: Text(
                                    'Tema seçimi',
                                    style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700),
                                  ),
                                ),
                                for (final t in TvTheme.all)
                                  ListTile(
                                    leading: Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [t.bgTop, t.bgEnd],
                                        ),
                                        border: Border.all(
                                          color: t.id == TvTheme.id
                                              ? t.mark
                                              : Colors.white24,
                                          width: t.id == TvTheme.id ? 2.5 : 1,
                                        ),
                                      ),
                                      child: t.id == TvTheme.id
                                          ? Icon(Icons.check,
                                              size: 16, color: t.mark)
                                          : null,
                                    ),
                                    title: Text(t.name),
                                    subtitle: Text(t.desc),
                                    onTap: () async {
                                      await TvTheme.set(t.id);
                                      if (tc.mounted) Navigator.pop(tc);
                                      if (mounted) setState(() {});
                                    },
                                  ),
                              ],
                            ),
                          ));
                }),
            SwitchListTile(
                secondary: const Icon(Icons.speed_rounded),
                title: const Text('Yerel ExoPlayer (Media3)'),
                subtitle: const Text(
                    'Hızlı kanal geçişi, kopmada anında bağlanma ve düşük pil tüketimi'),
                value: Store.prefs.getBool('tv_exo') ?? true,
                onChanged: (v) async {
                  await Store.prefs.setBool('tv_exo', v);
                  setSheet(() {});
                  if (mounted) {
                    say(v
                        ? 'ExoPlayer aktif (sonraki oynatmada)'
                        : 'media_kit aktif (sonraki oynatmada)');
                  }
                }),
            ListTile(
                leading: const Icon(Icons.lock),
                title: Text(Store.pin().isEmpty ? 'PIN belirle' : 'PIN değiştir'),
                subtitle: const Text('Gizli kategorileri düzenlemek için sorulur'),
                onTap: () {
                  Navigator.pop(c);
                  setPin();
                }),
            if (Store.pin().isNotEmpty)
              ListTile(
                  leading: const Icon(Icons.lock_open),
                  title: const Text('PIN kaldır'),
                  onTap: () {
                    Navigator.pop(c);
                    removePin();
                  }),
            ListTile(
                leading: const Icon(Icons.notifications_active),
                title: const Text('Yeni bölümleri şimdi kontrol et'),
                subtitle: FutureBuilder<String>(future: Notifier.bgStatusFresh(), initialData: Notifier.bgStatus(), builder: (_, sn) => Text(sn.data ?? '')),
                onTap: () {
                  Navigator.pop(c);
                  checkNow();
                }),
            ListTile(
                leading: const Icon(Icons.notifications),
                title: const Text('Test bildirimi gönder'),
                onTap: () {
                  Navigator.pop(c);
                  Notifier.test().then(say);
                }),
            ListTile(
                leading: const Icon(Icons.schedule_send_rounded),
                title: const Text('Arka plan testi (15 sn)'),
                subtitle: const Text('Tıkla, uygulamayı kapat ve ekranı kilitle; 15-60 sn içinde bildirim gelmeli.'),
                onTap: () {
                  Navigator.pop(c);
                  Notifier.scheduleTestTask().then(say);
                }),
          ]),
        ),
      ));

  Widget brand() => Row(mainAxisSize: MainAxisSize.min, children: [
        Image.asset('assets/logo.png',
            height: 28, errorBuilder: (_, __, ___) => const SizedBox()),
        const SizedBox(width: 8),
        Text.rich(
            TextSpan(children: [
              const TextSpan(
                  text: 'Emre',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, letterSpacing: 0.4)),
              TextSpan(
                  text: 'TV',
                  style: TextStyle(
                      fontWeight: FontWeight.w900, color: TvTheme.p.mark)),
            ]),
            style: const TextStyle(fontSize: 19)),
      ]);

  @override
  Widget build(BuildContext context) {
    const titles = ['Yeni Eklenenler', 'Canlı TV', 'Filmler', 'Diziler', 'Favoriler', 'Keşfet'];
    return Container(
        decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [TvTheme.p.bgTop, TvTheme.p.bgMid, TvTheme.p.bgEnd])),
        child: Scaffold(
          extendBodyBehindAppBar: tab == 0,
backgroundColor: Colors.transparent,
          appBar: AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              title: tab == 0
                  ? brand()
                  : Text(titles[tab],
                      style: const TextStyle(
                          fontSize: 18.5, fontWeight: FontWeight.w700)),
              actions: [
                IconButton(
                    tooltip: 'Film / dizi ara',
                    style: tab == 0
                        ? IconButton.styleFrom(
                            backgroundColor: Colors.black.withOpacity(0.32),
                            side: const BorderSide(
                                color: Colors.white12, width: 0.8),
                            minimumSize: const Size(36, 36),
                            padding: EdgeInsets.zero)
                        : null,
                    icon: const Icon(Icons.search_rounded, size: 20),
                    onPressed: () async {
                      await openSearch(context);
                      if (mounted) setState(() {});
                    }),
                IconButton(
                    tooltip: 'Ayarlar',
                    style: tab == 0
                        ? IconButton.styleFrom(
                            backgroundColor: Colors.black.withOpacity(0.32),
                            side: const BorderSide(
                                color: Colors.white12, width: 0.8),
                            minimumSize: const Size(36, 36),
                            padding: EdgeInsets.zero)
                        : null,
                    icon: const Icon(Icons.settings_outlined, size: 20),
                    onPressed: settings),
                IconButton(
                    tooltip: 'Çıkış',
                    style: tab == 0
                        ? IconButton.styleFrom(
                            backgroundColor: Colors.black.withOpacity(0.32),
                            side: const BorderSide(
                                color: Colors.white12, width: 0.8),
                            minimumSize: const Size(36, 36),
                            padding: EdgeInsets.zero)
                        : null,
                    icon: const Icon(Icons.logout_rounded, size: 20),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: const Text('Çıkış yapılsın mı?'),
                          content: const Text('Hesaptan çıkış yapıp giriş ekranına dönülecek.'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(d, false),
                              child: const Text('Vazgeç'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(d, true),
                              child: const Text('Çıkış'),
                            ),
                          ],
                        ),
                      );
                      if (ok != true) return;
                      await Store.logout();
                      if (!context.mounted) return;
                      Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const LoginScreen()));
                    })
              ]),
          body: PageView.builder(
              controller: pc,
              itemCount: 6,
              physics: const BouncingScrollPhysics(),
              onPageChanged: (i) {
                HapticFeedback.selectionClick();
                setState(() {
                  tab = i;
                  if (i == 4) favRev++;
                });
              },
              itemBuilder: (_, i) => KeepAlivePage(pageFor(i))),
          bottomNavigationBar: FancyNav(tab, goTab, pc: pc),
        ));
  }
}

class LiveHome extends StatefulWidget {
  final Xtream x;
  const LiveHome(this.x, {super.key});
  @override
  State<LiveHome> createState() => _LiveHomeState();
}

class _LiveHomeState extends State<LiveHome> {
  Future<void> open(Item i) async {
    await openItem(context, widget.x, i);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final last = Store.lastLive();
    final favs =
        Store.favorites().where((f) => f.kind == Kind.live).toList();
    return Column(children: [
      if (last != null)
        ListTile(
            dense: true,
            leading: Icon(Icons.history, color: TvTheme.p.soft),
            title: Text('Son izlenen: ${last.name}',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: (() {
              final tags = [...Extras.badges(last), if (Extras.fpsTag(last).isNotEmpty) Extras.fpsTag(last)];
              return tags.isEmpty ? null : Text(tags.join(' • '), style: TextStyle(fontSize: 11, color: TvTheme.p.soft, fontWeight: FontWeight.w600));
            })(),
            trailing: const Icon(Icons.play_arrow),
            onTap: () => open(last)),
      if (favs.isNotEmpty)
        SizedBox(
            height: 48,
            child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final f in favs)
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ActionChip(
                            avatar: const Icon(Icons.star,
                                size: 16, color: Colors.amber),
                            label: Text(f.name),
                            onPressed: () => open(f)))
                ])),
      Expanded(child: CategoryList(widget.x, Kind.live)),
    ]);
  }
}

class Loader<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(T) builder;
  const Loader(this.load, this.builder, {super.key});
  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  late Future<T> f = widget.load();
  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
      future: f,
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done) {
          return const SkeletonGrid();
        }
        if (s.hasError) {
          return Center(
              child: FilledButton(
                  onPressed: () => setState(() {
                        f = widget.load();
                      }),
                  child: const Text('Yüklenemedi, tekrar dene')));
        }
        return widget.builder(s.data as T);
      });
}

class Searchable<T> extends StatefulWidget {
  final List<T> all;
  final String Function(T) name;
  final Widget Function(T) tile;
  const Searchable(this.all, this.name, this.tile, {super.key});
  @override
  State<Searchable<T>> createState() => _SearchState<T>();
}

class _SearchState<T> extends State<Searchable<T>> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final l = widget.all
        .where((e) => widget.name(e).toLowerCase().contains(q))
        .toList();
    return Column(children: [
      Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
              decoration: const InputDecoration(
                  hintText: 'Ara', prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => q = v.toLowerCase()))),
      Expanded(
          child: ListView.builder(
              itemCount: l.length, itemBuilder: (_, i) => widget.tile(l[i]))),
    ]);
  }
}

class CategoryList extends StatefulWidget {
  final Xtream x;
  final Kind kind;
  const CategoryList(this.x, this.kind, {super.key});
  @override
  State<CategoryList> createState() => _CatState();
}

class _CatState extends State<CategoryList> {
  bool edit = false;

  Future<void> toggleEdit() async {
    if (!edit && !await askPin(context)) return;
    if (mounted) setState(() => edit = !edit);
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind, x = widget.x;
    return Column(children: [
      Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
              onPressed: toggleEdit,
              icon: Icon(edit ? Icons.check : Icons.tune),
              label: Text(edit ? 'Bitti' : 'Düzenle'))),
      Expanded(
          child: Loader<List<Category>>(
              () => x.categories(kind),
              (l) {
                final hid = Store.hidden(kind);
                final baseShown = edit ? l : l.where((c) => !hid.contains(c.id)).toList();
                final shown = (!edit && kind != Kind.live)
                    ? [Category('', 'Tümü'), ...baseShown]
                    : baseShown;
                return Searchable<Category>(
                    shown,
                    (c) => c.name,
                    (c) => ListTile(
                        title: Text(c.name,
                            style: edit && hid.contains(c.id)
                                ? const TextStyle(color: Colors.white38)
                                : null),
                        trailing: edit
                            ? Switch(
                                value: !hid.contains(c.id),
                                onChanged: (v) async {
                                  await Store.setHidden(kind, c.id, !v);
                                  if (mounted) setState(() {});
                                })
                            : const Icon(Icons.chevron_right),
                        onTap: edit
                            ? null
                            : () => go(
                                context,
                                Scaffold(
                                    appBar: AppBar(title: Text(c.name)),
                                    body: Loader<List<Item>>(
                                        () => x.items(kind, c.id),
                                        (items) => kind == Kind.live
                                            ? ItemList(x, items)
                                            : PosterGrid(x, items))))));
              })),
    ]);
  }
}

class ItemList extends StatefulWidget {
  final Xtream x;
  final List<Item> items;
  final VoidCallback? onChanged;
  final bool reorderable;
  ItemList(this.x, this.items,
      {this.onChanged, this.reorderable = false, super.key});

  @override
  State<ItemList> createState() => _ItemState();
}

class _ItemState extends State<ItemList> {
  Future<void> open(Item i) async {
    await openItem(context, widget.x, i);
    if (!mounted) return;
    setState(() {});
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reorderable) {
      final l = widget.items;
      return ReorderableListView.builder(
          itemCount: l.length,
          onReorder: (a, b) async {
            if (b > a) b--;
            await Store.moveFav(a, b);
            if (!mounted) return;
            setState(() {});
            widget.onChanged?.call();
          },
          itemBuilder: (_, i) =>
              KeyedSubtree(key: ValueKey(l[i].key), child: _tile(l[i])));
    }
    return Searchable<Item>(widget.items, (i) => i.name, _tile);
  }

  Widget _tile(Item i) {
    final tags = [...Extras.badges(i), if (Extras.fpsTag(i).isNotEmpty) Extras.fpsTag(i)];
    return ListTile(
          leading: SizedBox(
            width: 48,
            child: i.icon.isEmpty
                ? const Icon(Icons.tv)
                : _FastChannelLogo(url: i.icon, name: i.name),
          ),
          title: Text(i.name),
          subtitle: tags.isEmpty
              ? null
              : Text(tags.join(' • '),
                  style: TextStyle(
                      fontSize: 11,
                      color: TvTheme.p.soft,
                      fontWeight: FontWeight.w600)),
          trailing: IconButton(
            icon: Icon(Store.isFavorite(i) ? Icons.star : Icons.star_border),
            onPressed: () async {
              await Store.toggle(i);
              if (!mounted) return;
              setState(() {});
              widget.onChanged?.call();
            },
          ),
          onTap: () => open(i),
        );
  }
}

class KeepAlivePage extends StatefulWidget {
  final Widget child;
  const KeepAlivePage(this.child, {super.key});
  @override
  State<KeepAlivePage> createState() => _KeepState();
}

class _KeepState extends State<KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class FancyNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  final PageController? pc;
  const FancyNav(this.index, this.onTap, {this.pc, super.key});

  static const items = [
    (Icons.new_releases_rounded, 'Yeni'),
    (Icons.live_tv_rounded, 'Canlı'),
    (Icons.movie_rounded, 'Film'),
    (Icons.video_library_rounded, 'Dizi'),
    (Icons.star_rounded, 'Favori'),
    (Icons.explore_rounded, 'Keşfet'),
  ];

  static const _offIcons = [
    Icons.new_releases_outlined,
    Icons.live_tv_rounded,
    Icons.movie_outlined,
    Icons.video_library_outlined,
    Icons.star_outline_rounded,
    Icons.explore_outlined,
  ];

  double _pos() {
    final c = pc;
    if (c != null && c.hasClients && c.position.hasPixels) {
      return (c.page ?? index.toDouble())
          .clamp(0.0, items.length - 1.0)
          .toDouble();
    }
    return index.toDouble();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
      top: false,
      child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(color: TvTheme.p.mark.withAlpha(0x26), blurRadius: 14),
                const BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 12,
                    offset: Offset(0, 4)),
              ]),
          child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                          color: TvTheme.p.hudA.withAlpha(0xC2),
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                              color: Colors.white.withOpacity(0.10),
                              width: 0.9)),
                      child: LayoutBuilder(
                          builder: (_, cs) => AnimatedBuilder(
                              animation: pc ?? const AlwaysStoppedAnimation(0),
                              builder: (_, __) =>
                                  _bar(cs.maxWidth / items.length, _pos()))))))));

  Widget _bar(double w, double p) {
    // Sıvı cam: sekmeler arasında giderken hap şekli esner
    final frac = p - p.floorToDouble();
    final stretch = math.sin(math.pi * frac) * w * 0.55;
    return SizedBox(
        height: 54,
        child: Stack(children: [
          Positioned(
              left: p * w - stretch / 2,
              width: w + stretch,
              top: 0,
              bottom: 0,
              child: Container(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            _pc(p, 0),
                            _pc(p, 1)
                          ]),
                      borderRadius: BorderRadius.circular(21),
                      border: Border.all(
                          color: _pc(p, 0).withOpacity(0.50), width: 0.9),
                      boxShadow: [
                        BoxShadow(
                            color: _pc(p, 0).withOpacity(0.28),
                            blurRadius: 12,
                            offset: const Offset(0, 3))
                      ]))),
          Row(children: [
            for (var i = 0; i < items.length; i++)
              Expanded(child: _cell(i, (1 - (p - i).abs()).clamp(0.0, 1.0).toDouble())),
          ]),
        ]));
  }

  static const _soft = [0xFFD79A5B, 0xFFD5807C, 0xFF86AE88, 0xFF82A3CC, 0xFFD6BA5E, 0xFFD6D6D6];
  static const _navT = [[0x47D79A5B,0x1FD79A5B],[0x47D5807C,0x1FD5807C],[0x4786AE88,0x1F86AE88],[0x4782A3CC,0x1F82A3CC],[0x47D6BA5E,0x1FD6BA5E],[0x47D6D6D6,0x1FD6D6D6]];
  static Color _pc(num p, int k) {
    final a = p.floor().clamp(0, 5).toInt(), b = p.ceil().clamp(0, 5).toInt();
    return Color.lerp(Color(_navT[a][k]), Color(_navT[b][k]), (p - a).toDouble())!;
  }
  Widget _cell(int i, double t) {
    // Her sekmenin kendine özel rengi (_soft ve _navT) birebir korunur.
    final on = Color(_soft[i]);

    return Focus(
      onKeyEvent: (n, e) {
        if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.select) { onTap(i); return KeyEventResult.handled; }
        return KeyEventResult.ignored;
      },
      child: Builder(builder: (ctx) {
        final f = Focus.of(ctx).hasFocus;
        final off = Theme.of(ctx).colorScheme.onSurfaceVariant;
        return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(i),
      child: Container(
          decoration: f ? BoxDecoration(border: Border.all(color: Colors.white, width: 2), borderRadius: BorderRadius.circular(21)) : null,
          child: SizedBox(
          height: 54,
          child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Transform.scale(
                scale: 1 + 0.10 * t,
                child: Icon(t > 0.5 ? items[i].$1 : _offIcons[i],
                    size: 21,
                    color: Color.lerp(off, on, t))),
            const SizedBox(height: 3),
            Text(items[i].$2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 10 + 0.6 * t,
                    fontWeight: t > 0.5 ? FontWeight.w600 : FontWeight.w400,
                    letterSpacing: 0.15,
                    color: Color.lerp(off, on, t))),
          ]))));
      }));
  }
}

class _FastChannelLogo extends StatefulWidget {
  final String url;
  final String name;

  const _FastChannelLogo({required this.url, required this.name});

  @override
  State<_FastChannelLogo> createState() => _FastChannelLogoState();
}

class _FastChannelLogoState extends State<_FastChannelLogo> {
  int _retry = 0;
  bool _failed = false;

  @override
  void didUpdateWidget(covariant _FastChannelLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _retry = 0;
      _failed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const SizedBox(
        width: 48,
        height: 48,
        child: Icon(Icons.tv, color: Colors.white54),
      );
    }
    return SizedBox(
      width: 48,
      height: 48,
      child: Image.network(
        widget.url,
        key: ValueKey('${widget.url}#$_retry'),
        width: 48,
        height: 48,
        fit: BoxFit.contain,
        cacheWidth: 144,
        cacheHeight: 144,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) {
          if (_retry < 1) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() => _retry += 1);
              }
            });
            return const Icon(Icons.tv, color: Colors.white38);
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() => _failed = true);
            }
          });
          return const Icon(Icons.tv, color: Colors.white54);
        },
      ),
    );
  }
}
