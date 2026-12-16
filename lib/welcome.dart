import 'package:flutter/material.dart';
import 'api.dart';
import 'btns.dart';
import 'screens.dart';
import 'store.dart';

class WelcomeScreen extends StatefulWidget {
  final Xtream x;
  const WelcomeScreen(this.x, {super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeState();
}

class _WelcomeState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 26))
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

    Future<void> _accounts() async {
    final list = await Store.accounts();
    if (!mounted) return;
    final curId = Store.accId(widget.x);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF121214),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 8, bottom: 8),
                child: Text('Hesaplar',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final a in list)
                      ListTile(
                        leading: Icon(
                            a['id'] == curId
                                ? Icons.check_circle
                                : Icons.account_circle_outlined,
                            color: a['id'] == curId
                                ? const Color(0xFFE0314B)
                                : Colors.white54),
                        title: Text('${a['u']}'),
                        subtitle: Text(
                            '${a['s']}'.replaceFirst(RegExp(r'^https?://'), ''),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        onTap: () async {
                          Navigator.pop(ctx);
                          await Store.switchTo('${a['id']}');
                          _go(HomeScreen(
                              Xtream('${a['s']}', '${a['u']}', '${a['p']}')));
                        },
                        trailing: IconButton(
                          tooltip: 'Sil',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: ctx,
                              builder: (d) => AlertDialog(
                                title: const Text('Hesabı sil'),
                                content: Text(
                                    '"${a['u']}" hesabı ve bu hesaba ait favoriler ile devam bilgisi silinsin mi?'),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(d, false),
                                      child: const Text('Vazgeç')),
                                  TextButton(
                                      onPressed: () => Navigator.pop(d, true),
                                      child: const Text('Sil')),
                                ],
                              ),
                            );
                            if (ok != true) return;
                            final nx = await Store.removeAccount('${a['id']}');
                            if (!mounted) return;
                            Navigator.pop(ctx);
                            if (nx == null) {
                              _go(const LoginScreen());
                            } else if (a['id'] == curId) {
                              _go(WelcomeScreen(nx));
                            } else {
                              _accounts();
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      shape: const StadiumBorder()),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _go(const LoginScreen());
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Hesap ekle'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _go(Widget w) {
    Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, __, ___) => w,
        transitionsBuilder: (_, a, __, c) =>
            FadeTransition(opacity: a, child: c)));
  }

  Widget _tile(String u) => Container(
        width: 118,
        height: 172,
        margin: const EdgeInsets.only(bottom: 10),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: const Color(0xFF1A1014)),
        child: Image.network(u,
            fit: BoxFit.cover,
            cacheWidth: 300,
            errorBuilder: (_, __, ___) => const SizedBox()),
      );

  Widget _col(int c, double dy) {
    final n = _urls.length;
    return Transform.translate(
        offset: Offset(0, dy),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var k = 0; k < 6; k++) _tile(_urls[(c + k * 4) % n]),
        ]));
  }

  Widget _wall() => ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minWidth: 0,
          maxWidth: 560,
          minHeight: 0,
          maxHeight: double.infinity,
          child: Transform.translate(
            offset: const Offset(0, -90),
            child: Transform.rotate(
              angle: -0.21,
              child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, __) {
                    final t = Curves.easeInOut.transform(_c.value);
                    return Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _col(0, -t * 150),
                          const SizedBox(width: 10),
                          _col(1, (t - 1) * 150 - 20),
                          const SizedBox(width: 10),
                          _col(2, -t * 150 - 60),
                          const SizedBox(width: 10),
                          _col(3, (t - 1) * 150 - 40),
                        ]);
                  }),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0406),
      body: Stack(children: [
        Positioned.fill(
            child: AnimatedOpacity(
                opacity: _urls.isEmpty ? 0 : 1,
                duration: const Duration(milliseconds: 900),
                child: _urls.isEmpty ? const SizedBox() : _wall())),
        const Positioned.fill(
            child: DecoratedBox(
                decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.0, 0.25, 0.48, 0.66, 1.0],
                        colors: [
              Color(0x8C0B0406),
              Color(0x400B0406),
              Color(0xC70B0406),
              Color(0xFF0B0406),
              Color(0xFF0B0406)
            ])))),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Image.asset('assets/logo.png',
                        height: 40,
                        errorBuilder: (_, __, ___) => const SizedBox()),
                    const SizedBox(width: 8),
                    Text.rich(
                        TextSpan(children: [
                          const TextSpan(
                              text: 'Emre',
                              style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5)),
                          TextSpan(
                              text: 'TV',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: Colors.redAccent.shade400)),
                        ]),
                        style: const TextStyle(fontSize: 22)),
                  ]),
                  const Spacer(),
                  const Text('Tekrar hoş geldin',
                      style: TextStyle(color: Colors.white60, fontSize: 14)),
                  const SizedBox(height: 4),
                  const Text('Kaldığın yerden\ndevam et',
                      style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          height: 1.15)),
                  const SizedBox(height: 22),
                  SizedBox(
                      width: double.infinity,
                      child: izleBtn(
                          onPressed: () => _go(HomeScreen(widget.x)),
                          label: const Text('Devam et'),
                          full: true)),
                  const SizedBox(height: 12),
                  SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white70,
                              minimumSize: const Size.fromHeight(50),
                              shape: const StadiumBorder(),
                              side: const BorderSide(color: Colors.white24)),
                          onPressed: _accounts,
                          icon: const Icon(Icons.manage_accounts_outlined,
                              size: 20),
                          label: const Text('Hesabı değiştir'))),
                ]),
          ),
        ),
      ]),
    );
  }
}
