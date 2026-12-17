part of 'main_tv.dart';

// TV: ortak dugme, favori siralama, ayarlar

Widget _tvChip(BuildContext c, String name, VoidCallback onTap,
    {bool on = false, bool dim = false, IconData? icon}) {
  return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: TvTile(
          bare: true,
          scale: 1.06,
          onTap: onTap,
          builder: (c, f) {
            final p = TvTheme.p;
            final fg = f
                ? Colors.white
                : on
                    ? p.onBtn
                    : dim
                        ? Colors.white38
                        : Colors.white;
            final ic = f
                ? Colors.white
                : on
                    ? p.onBtn
                    : Colors.white70;
            return Container(
                padding: EdgeInsets.symmetric(
                    horizontal: _s(c, 18), vertical: _s(c, 8)),
                decoration: BoxDecoration(
                    color: f
                        ? _glass
                        : on
                            ? p.btn
                            : const Color(0x14FFFFFF),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                        color: f
                            ? _glow
                            : on
                                ? p.btnRing.withAlpha(0x59)
                                : Colors.white12,
                        width: f ? 2 : 1)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null) ...[
                    Icon(icon, size: _s(c, 18), color: ic),
                    const SizedBox(width: 6),
                  ],
                  Text(name,
                      style: TextStyle(
                          color: fg,
                          fontSize: _s(c, 15),
                          fontWeight: on ? FontWeight.w700 : FontWeight.w400)),
                ]));
          }));
}

Widget _tvBtn(BuildContext c, String label, IconData icon, VoidCallback onTap,
    {bool danger = false}) {
  return TvTile(
      bare: true,
      scale: 1.04,
      onTap: onTap,
      builder: (c, f) {
        final p = TvTheme.p;
        return Container(
            padding: EdgeInsets.symmetric(
                horizontal: _s(c, 20), vertical: _s(c, 12)),
            decoration: BoxDecoration(
                color: f
                    ? _glass
                    : danger
                        ? p.accent.withAlpha(0x55)
                        : const Color(0x14FFFFFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: f ? _glow : Colors.white12,
                    width: f ? 2 : 1)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon,
                  size: _s(c, 22), color: f ? Colors.white : Colors.white70),
              const SizedBox(width: 10),
              Text(label,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: _s(c, 16),
                      fontWeight: FontWeight.w600)),
            ]));
      });
}

// Favori siralama: yukari/asagi gez, OK ile tut, yukari/asagi ile tasi, OK ile birak
class TvFavOrder extends StatefulWidget {
  const TvFavOrder({super.key});
  @override
  State<TvFavOrder> createState() => _TvFavOrderState();
}

class _TvFavOrderState extends State<TvFavOrder> {
  late final List<Item> l = Store.favorites();
  final sc = ScrollController();
  int cur = 0;
  bool grab = false;

  @override
  void dispose() {
    sc.dispose();
    super.dispose();
  }

  void _visible(double h) {
    if (!sc.hasClients) return;
    final top = cur * h, vp = sc.position.viewportDimension;
    if (top < sc.offset) {
      sc.jumpTo(top);
    } else if (top + h > sc.offset + vp) {
      sc.jumpTo(top + h - vp);
    }
  }

  KeyEventResult _key(FocusNode n, KeyEvent e, double h) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
      final nx = cur + (k == LogicalKeyboardKey.arrowDown ? 1 : -1);
      if (nx < 0 || nx >= l.length) return KeyEventResult.handled;
      setState(() {
        if (grab) {
          final it = l.removeAt(cur);
          l.insert(nx, it);
          Store.moveFav(cur, nx);
        }
        cur = nx;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _visible(h));
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent &&
        (k == LogicalKeyboardKey.select ||
            k == LogicalKeyboardKey.enter ||
            k == LogicalKeyboardKey.numpadEnter ||
            k == LogicalKeyboardKey.gameButtonA)) {
      setState(() => grab = !grab);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final h = _s(context, 64);
    return Scaffold(
        backgroundColor: _bg,
        body: Focus(
            autofocus: true,
            onKeyEvent: (n, e) => _key(n, e, h),
            child: Padding(
                padding: EdgeInsets.fromLTRB(_s(context, 60), _s(context, 30),
                    _s(context, 60), _s(context, 20)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Favorileri sırala',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: _s(context, 28),
                              fontWeight: FontWeight.w800)),
                      SizedBox(height: _s(context, 6)),
                      Text(
                          grab
                              ? 'Yukarı / aşağı: taşı  •  OK: bırak'
                              : 'Yukarı / aşağı: gez  •  OK: tut  •  Geri: bitir',
                          style: TextStyle(
                              color: grab
                                  ? const Color(0xFFFFC107)
                                  : Colors.white54,
                              fontSize: _s(context, 15))),
                      SizedBox(height: _s(context, 14)),
                      Expanded(
                          child: l.isEmpty
                              ? _msg('Favori yok.')
                              : ListView.builder(
                                  controller: sc,
                                  itemExtent: h,
                                  itemCount: l.length,
                                  itemBuilder: (c, i) {
                                    final on = i == cur;
                                    final it = l[i];
                                    return Container(
                                        margin: const EdgeInsets.symmetric(
                                            vertical: 3),
                                        padding: EdgeInsets.symmetric(
                                            horizontal: _s(c, 16)),
                                        decoration: BoxDecoration(
                                            color: on ? (grab ? TvTheme.p.btn : _glass) : const Color(0x14FFFFFF),
                                            border: on ? Border.all(color: grab ? TvTheme.p.btnRing : _glow, width: grab ? 2 : 1.8) : null,
                                            borderRadius: BorderRadius.circular(10)),
                                        child: Row(children: [
                                          Icon(
                                              const [
                                                Icons.live_tv_rounded,
                                                Icons.movie_rounded,
                                                Icons.video_library_rounded
                                              ][it.kind.index],
                                              size: _s(c, 22),
                                              color: on ? (grab ? TvTheme.p.onBtn : Colors.white) : Colors.white54),
                                          const SizedBox(width: 14),
                                          Expanded(
                                              child: Text(it.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                      color: on ? (grab ? TvTheme.p.onBtn : Colors.white) : Colors.white,
                                                      fontSize: _s(c, 17)))),
                                          if (on)
                                            Icon(
                                                grab
                                                    ? Icons.unfold_more_rounded
                                                    : Icons.drag_handle_rounded,
                                                size: _s(c, 22),
                                                color: grab ? TvTheme.p.onBtn : Colors.white70),
                                        ]));
                                  })),
                    ]))));
  }
}

// Ayarlar: PIN ve cikis
class TvSettings extends StatefulWidget {
  static bool Function()? focusGenel;
  final Xtream x;
  const TvSettings(this.x, {super.key});
  @override
  State<TvSettings> createState() => _TvSettingsState();
}

class _TvSettingsState extends State<TvSettings> {
  final FocusNode _genelBox = FocusNode(
      canRequestFocus: false,
      skipTraversal: true,
      debugLabel: 'settings-genel');

  @override
  void initState() {
    super.initState();
    TvSettings.focusGenel = _focusGenel;
  }

  @override
  void dispose() {
    if (TvSettings.focusGenel == _focusGenel) TvSettings.focusGenel = null;
    _genelBox.dispose();
    super.dispose();
  }

  bool _focusGenel() {
    if (!mounted) return false;
    final list = _genelBox.traversalDescendants
        .where((n) => n.canRequestFocus && n.parent != null)
        .toList();
    if (list.isEmpty) return false;
    list.first.requestFocus();
    return true;
  }
  void say(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m)));

  Future<void> _setPin() async {
    if (!await askPin(context) || !mounted) return;
    final p = await promptText(context, 'Yeni PIN (en az 4 hane)');
    if (p == null) return;
    if (p.length < 4) {
      say('PIN en az 4 hane olmalı');
      return;
    }
    await Store.setPin(p);
    if (mounted) setState(() {});
    say('PIN kaydedildi');
  }

  Future<void> _removePin() async {
    if (!await askPin(context)) return;
    await Store.setPin('');
    if (mounted) setState(() {});
    say('PIN kaldırıldı');
  }

  Widget _themeCard(BuildContext c, TvPalette p) {
    final on = TvTheme.id == p.id;
    return TvTile(
        bare: true,
        scale: 1.04,
        onTap: () async {
          await TvTheme.set(p.id);
          if (mounted) setState(() {});
        },
        builder: (c, f) => Container(
            width: _s(c, 270),
            padding: EdgeInsets.all(_s(c, 14)),
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [p.bgTop, p.bg]),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: f ? p.ring : (on ? p.mark : Colors.white24),
                    width: f ? 2.5 : (on ? 2 : 1)),
                boxShadow: f
                    ? [BoxShadow(color: p.ring.withAlpha(0x3D), blurRadius: 12)]
                    : null),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                    width: _s(c, 22),
                    height: _s(c, 22),
                    decoration:
                        BoxDecoration(color: p.btn, shape: BoxShape.circle)),
                SizedBox(width: _s(c, 6)),
                Container(
                    width: _s(c, 22),
                    height: _s(c, 22),
                    decoration:
                        BoxDecoration(color: p.mark, shape: BoxShape.circle)),
                SizedBox(width: _s(c, 6)),
                Container(
                    width: _s(c, 22),
                    height: _s(c, 22),
                    decoration:
                        BoxDecoration(color: p.glass, shape: BoxShape.circle)),
                const Spacer(),
                if (on)
                  Icon(Icons.check_circle_rounded,
                      size: _s(c, 22), color: p.mark),
              ]),
              SizedBox(height: _s(c, 12)),
              Text(p.name,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: _s(c, 17),
                      fontWeight: FontWeight.w800)),
              SizedBox(height: _s(c, 4)),
              Text(p.desc,
                  style: TextStyle(color: Colors.white60, fontSize: _s(c, 12.5))),
            ])));
  }

  Widget _themePanel(BuildContext c) => Wrap(spacing: 16, runSpacing: 16, children: [
        for (final p in TvTheme.all) _themeCard(c, p),
      ]);

  int _sec = 0;

  Future<void> _checkNow() async {
    say('Kontrol ediliyor...');
    try {
      final n = await Notifier.check();
      say(n == 0 ? 'Yeni bölüm yok' : '$n dizide yeni bölüm var');
    } catch (_) {
      say('Kontrol edilemedi');
    }
  }

  Future<void> _logout() async {
    await Store.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const TvLogin()),
        (r) => false);
  }

  @override
  Widget build(BuildContext context) => Padding(
      padding: EdgeInsets.fromLTRB(
          _s(context, 40), _s(context, 28), _s(context, 40), 0),
      child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Ayarlar',
            style: TextStyle(
                color: Colors.white,
                fontSize: _s(context, 28),
                fontWeight: FontWeight.w800)),
        SizedBox(height: _s(context, 8)),
        Text('Gizli kategorileri düzenlemek için PIN sorulur.',
            style:
                TextStyle(color: Colors.white54, fontSize: _s(context, 15))),
        SizedBox(height: _s(context, 18)),
        Row(children: [
          Focus(
              focusNode: _genelBox,
              canRequestFocus: false,
              skipTraversal: true,
              child: _tvChip(context, 'Genel', () => setState(() => _sec = 0),
                  on: _sec == 0)),
          _tvChip(context, 'Temalar', () => setState(() => _sec = 1), on: _sec == 1),
        ]),
        SizedBox(height: _s(context, 18)),
        if (_sec == 1) _themePanel(context) else Wrap(spacing: 14, runSpacing: 14, children: [
          _tvBtn(
              context,
              Store.pin().isEmpty ? 'PIN belirle' : 'PIN değiştir',
              Icons.lock_rounded,
              _setPin),
          if (Store.pin().isNotEmpty)
            _tvBtn(context, 'PIN kaldır', Icons.lock_open_rounded, _removePin),
          for (final k in const [Kind.live, Kind.movie, Kind.series])
            _tvBtn(
                context,
                k == Kind.live ? 'Canlı kategorileri' : k == Kind.movie ? 'Film kategorileri' : 'Dizi kategorileri',
                Icons.visibility_off_rounded, () async {
              if (!await askPin(context) || !mounted) return;
              Navigator.push(context, MaterialPageRoute(builder: (_) => TvCatManage(widget.x, k)));
            }),
          _tvBtn(context, 'Yeni bölümleri kontrol et',
              Icons.notifications_active_rounded, _checkNow),
          _tvBtn(context, 'Test bildirimi', Icons.notifications_rounded,
              () => Notifier.test().then(say)),
          _tvBtn(
              context,
              'Doğrudan video çıkışı: ${(Store.prefs.getBool('tv_embed') ?? true) ? 'Açık' : 'Kapalı'} (deneysel)',
              Icons.hd_rounded, () async {
            final v = !(Store.prefs.getBool('tv_embed') ?? true);
            await Store.prefs.setBool('tv_embed', v);
            if (mounted) setState(() {});
            say(v
                ? 'Açıldı. Yeni açtığın videoda geçerli. Bozulursa tekrar kapat.'
                : 'Kapatıldı.');
          }),
          _tvBtn(
              context,
              'Canlı yayın doğrudan çıkış: ${(Store.prefs.getBool('tv_embed_live') ?? true) ? 'Açık' : 'Kapalı'} (deneysel)',
              Icons.live_tv_rounded, () async {
            final v = !(Store.prefs.getBool('tv_embed_live') ?? true);
            await Store.prefs.setBool('tv_embed_live', v);
            if (mounted) setState(() {});
            say(v
                ? 'Açıldı. Uygulamayı kapatıp açınca geçerli. Bozulursa tekrar kapat.'
                : 'Kapatıldı. Uygulamayı kapatıp açınca geçerli.');
          }),
          _tvBtn(context, 'Çıkış yap', Icons.logout_rounded, _logout,
              danger: true),
        ]),
      ])));
}

// Tum Material dugmelerde TV odak cercevesi
final ButtonStyle tvFocusStyle = ButtonStyle(
    side: MaterialStateProperty.resolveWith<BorderSide?>((s) =>
        s.contains(MaterialState.focused)
            ? BorderSide(color: TvTheme.p.ring, width: 2)
            : null));


// Kategori gizle/goster (telefondaki Duzenle ile ayni mantik)
class TvCatManage extends StatefulWidget {
  final Xtream x;
  final Kind kind;
  const TvCatManage(this.x, this.kind, {super.key});
  @override
  State<TvCatManage> createState() => _TvCatManageState();
}

class _TvCatManageState extends State<TvCatManage> {
  late final Future<List<Category>> _f = widget.x.categories(widget.kind);

  @override
  Widget build(BuildContext context) {
    final hid = Store.hidden(widget.kind);
    return Scaffold(
        backgroundColor: _bg,
        body: Padding(
            padding: EdgeInsets.fromLTRB(_s(context, 40), _s(context, 24), _s(context, 40), 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Kategoriler: OK ile gizle / göster',
                  style: TextStyle(color: Colors.white, fontSize: _s(context, 24), fontWeight: FontWeight.w800)),
              SizedBox(height: _s(context, 12)),
              Expanded(
                  child: FutureBuilder<List<Category>>(
                      future: _f,
                      builder: (c, s) {
                        if (!s.hasData) return const Center(child: CircularProgressIndicator());
                        final l = s.data!;
                        return ListView.builder(
                            itemCount: l.length,
                            itemBuilder: (c, i) {
                              final k = l[i];
                              final h = hid.contains(k.id);
                              return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: TvTile(
                                      autofocus: i == 0,
                                      scale: 1.02,
                                      onTap: () async {
                                        await Store.setHidden(widget.kind, k.id, !h);
                                        if (mounted) setState(() {});
                                      },
                                      builder: (c, f) => Container(
                                          padding: EdgeInsets.symmetric(horizontal: 16, vertical: _s(c, 12)),
                                          decoration: BoxDecoration(
                                              color: f ? _red : const Color(0xFF1E1E28),
                                              borderRadius: BorderRadius.circular(10)),
                                          child: Row(children: [
                                            Expanded(
                                                child: Text(k.name,
                                                    style: TextStyle(
                                                        color: f ? Colors.white : (h ? Colors.white38 : Colors.white),
                                                        fontSize: _s(c, 18)))),
                                            Icon(h ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                                color: f ? Colors.white : (h ? Colors.white38 : Colors.greenAccent)),
                                          ]))));
                            });
                      })),
            ])));
  }
}
