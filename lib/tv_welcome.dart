part of 'main_tv.dart';

class TvWelcome extends StatefulWidget {
  final Xtream x;
  const TvWelcome(this.x, {super.key});
  @override
  State<TvWelcome> createState() => _TvWelcomeState();
}

class _TvWelcomeState extends State<TvWelcome>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 40))
        ..repeat(reverse: true);
  List<String> _urls = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait(
          [widget.x.newest(Kind.movie), widget.x.newest(Kind.series)]);
      final u = <String>[];
      for (var k = 0; k < 12; k++) {
        for (final l in r) {
          if (k < l.length && l[k].icon.isNotEmpty) u.add(l[k].icon);
        }
      }
      if (mounted) setState(() => _urls = u.take(16).toList());
    } catch (_) {}
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _go(Widget w) {
    Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, __, ___) => w,
        transitionsBuilder: (_, a, __, c) =>
            FadeTransition(opacity: a, child: c)));
  }

  Future<void> _accounts() async {
    while (mounted) {
      final list = await Store.accounts();
      if (!mounted) return;
      final cur = Store.accId(widget.x);
      final r = await showDialog<String>(
          context: context, builder: (_) => _TvAccDialog(list, cur));
      if (!mounted || r == null) return;
      if (r == 'add') {
        Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const TvLogin(addMode: true)));
        return;
      }
      if (r.startsWith('del:')) {
        final id = r.substring(4);
        final yes = await showDialog<bool>(
            context: context,
            builder: (d) => AlertDialog(
                    title: const Text('Hesabı sil'),
                    content: const Text(
                        'Bu hesap, favorileri ve izlemeye devam bilgisi silinsin mi?'),
                    actions: [
                      TextButton(
                          autofocus: true,
                          onPressed: () => Navigator.pop(d, false),
                          child: const Text('Vazgeç')),
                      TextButton(
                          onPressed: () => Navigator.pop(d, true),
                          child: const Text('Sil')),
                    ]));
        if (yes != true) continue;
        final nx = await Store.removeAccount(id);
        if (!mounted) return;
        if (nx == null) {
          _go(const TvLogin());
          return;
        }
        if (id == cur) {
          _go(TvWelcome(nx));
          return;
        }
        continue;
      }
      if (r == cur) return;
      final a = list.firstWhere((e) => '${e['id']}' == r);
      await Store.switchTo(r);
      if (!mounted) return;
      _go(TvHome(Xtream('${a['s']}', '${a['u']}', '${a['p']}')));
      return;
    }
  }

  Widget _tile(BuildContext c, String u) => Container(
      width: _s(c, 140),
      height: _s(c, 204),
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: TvTheme.p.surface),
      child: tvNet(u,
          fit: BoxFit.cover,
          cacheWidth: 280,
          errorBuilder: (_, __, ___) => const SizedBox()));

  Widget _wall(BuildContext c) {
    final n = _urls.length;
    if (n == 0) return const SizedBox();
    return AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Transform.rotate(
            angle: -0.14,
            child: OverflowBox(
                minWidth: 0,
                minHeight: 0,
                maxWidth: double.infinity,
                maxHeight: double.infinity,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (var k = 0; k < 10; k++)
                    Transform.translate(
                        offset: Offset(
                            0,
                            (k.isEven ? -1 : 1) *
                                (_c.value - 0.5) *
                                _s(c, 180)),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              for (var r = 0; r < 5; r++)
                                _tile(c, _urls[(k * 3 + r * 5) % n]),
                            ]))),
                ]))));
  }

  Widget _btn(String label, IconData icon, bool main, VoidCallback onTap,
          {bool auto = false}) =>
      TvTile(bare: true, 
          autofocus: auto,
          scale: 1.06,
          onTap: onTap,
          builder: (c, f) => AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: _s(c, 320),
              padding: EdgeInsets.symmetric(vertical: _s(c, 13)),
              decoration: BoxDecoration(
                  gradient: LinearGradient(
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
                      : null),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: _s(c, 22), color: Colors.white),
                SizedBox(width: _s(c, 10)),
                Text(label,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: _s(c, 18),
                        fontWeight: FontWeight.w700)),
              ])));

  @override
  Widget build(BuildContext context) => Scaffold(
          body: Stack(fit: StackFit.expand, children: [
        ColoredBox(color: TvTheme.p.bgEnd),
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
            ])))),
        Positioned(
            left: _s(context, 60),
            top: _s(context, 36),
            child: Row(children: [
              Image.asset('assets/logo.png',
                  height: _s(context, 44),
                  errorBuilder: (_, __, ___) => const SizedBox()),
              SizedBox(width: _s(context, 10)),
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: 'Emre',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: _s(context, 28),
                        fontWeight: FontWeight.w700)),
                TextSpan(
                    text: 'TV',
                    style: TextStyle(
                        color: _soft,
                        fontSize: _s(context, 28),
                        fontWeight: FontWeight.w700)),
              ])),
            ])),
        Positioned(
            left: _s(context, 60),
            bottom: _s(context, 70),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Tekrar hoş geldin',
                      style: TextStyle(
                          color: Colors.white60, fontSize: _s(context, 18))),
                  SizedBox(height: _s(context, 6)),
                  Text('Kaldığın yerden\ndevam et',
                      style: TextStyle(
                          color: Colors.white,
                          height: 1.1,
                          fontSize: _s(context, 44),
                          fontWeight: FontWeight.w700)),
                  SizedBox(height: _s(context, 26)),
                  _btn('Devam et', Icons.play_arrow_rounded, true,
                      () => _go(TvHome(widget.x)),
                      auto: true),
                  SizedBox(height: _s(context, 14)),
                  _btn('Hesabı değiştir', Icons.manage_accounts_outlined, false,
                      _accounts),
                ])),
      ]));
}


class _TvAccDialog extends StatelessWidget {
  final List<Map<String, dynamic>> list;
  final String cur;
  const _TvAccDialog(this.list, this.cur);

  Widget _row(BuildContext c, String label, IconData icon, bool f,
          {bool danger = false}) =>
      AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(
              horizontal: _s(c, 18), vertical: _s(c, 12)),
          decoration: BoxDecoration(
              gradient: LinearGradient(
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
                  width: f ? 2.5 : 1.5)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: _s(c, 20), color: Colors.white),
            SizedBox(width: _s(c, 10)),
            Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: _s(c, 17),
                        fontWeight: FontWeight.w700))),
          ]));

  @override
  Widget build(BuildContext context) => Dialog(
      backgroundColor: TvTheme.p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
          width: _s(context, 640),
          child: Padding(
              padding: EdgeInsets.all(_s(context, 24)),
              child: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('Hesaplar',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: _s(context, 26),
                            fontWeight: FontWeight.w800)),
                    SizedBox(height: _s(context, 14)),
                    for (final a in list)
                      Padding(
                          padding: EdgeInsets.only(bottom: _s(context, 10)),
                          child: Row(children: [
                            Expanded(
                                child: TvTile(bare: true, 
                                    autofocus: '${a['id']}' == cur,
                                    scale: 1.03,
                                    onTap: () =>
                                        Navigator.pop(context, '${a['id']}'),
                                    builder: (c, f) => _row(
                                        c,
                                        '${'${a['id']}' == cur ? '● ' : ''}${a['u']}  ·  ${Uri.tryParse('${a['s']}')?.host ?? a['s']}',
                                        Icons.person_rounded,
                                        f))),
                            SizedBox(width: _s(context, 10)),
                            TvTile(bare: true, 
                                scale: 1.05,
                                onTap: () =>
                                    Navigator.pop(context, 'del:${a['id']}'),
                                builder: (c, f) => _row(c, 'Sil',
                                    Icons.delete_outline_rounded, f,
                                    danger: true)),
                          ])),
                    SizedBox(height: _s(context, 6)),
                    Row(children: [
                      TvTile(bare: true, 
                          scale: 1.05,
                          onTap: () => Navigator.pop(context, 'add'),
                          builder: (c, f) =>
                              _row(c, 'Hesap ekle', Icons.add_rounded, f)),
                      SizedBox(width: _s(context, 12)),
                      TvTile(bare: true, 
                          scale: 1.05,
                          onTap: () => Navigator.pop(context),
                          builder: (c, f) =>
                              _row(c, 'Kapat', Icons.close_rounded, f)),
                    ]),
                  ])))));
}
