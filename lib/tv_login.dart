part of 'main_tv.dart';

// TV giris ekrani: tik/OK sonraki alana gecer, yukari/asagi ok alanlar arasi gezer
class TvLogin extends StatefulWidget {
  final bool addMode;
  const TvLogin({super.key, this.addMode = false});
  @override
  State<TvLogin> createState() => _TvLoginState();
}

class _TvLoginState extends State<TvLogin> {
  final s = TextEditingController(),
      u = TextEditingController(),
      p = TextEditingController();
  bool busy = false;

  late final List<FocusNode> nodes = [_node(0), _node(1), _node(2)];

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  Future<void> _prefill() async {
    if (widget.addMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) nodes[0].requestFocus();
      });
      return;
    }
    final acc = await Store.account();
    if (!mounted) return;
    if (s.text.isEmpty) s.text = (acc?.server.isNotEmpty == true) ? acc!.server : const String.fromEnvironment('XT_SERVER');
    if (u.text.isEmpty) u.text = (acc?.user.isNotEmpty == true) ? acc!.user : const String.fromEnvironment('XT_USER');
    if (p.text.isEmpty) p.text = (acc?.pass.isNotEmpty == true) ? acc!.pass : const String.fromEnvironment('XT_PASS');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !busy && s.text.isNotEmpty && u.text.isNotEmpty) submit();
    });
  }

  // Yukari/asagi ok tuslari alanlar arasinda odak tasir
  FocusNode _node(int i) => FocusNode(onKeyEvent: (n, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        if (e.logicalKey == LogicalKeyboardKey.arrowDown && i < 2) {
          nodes[i + 1].requestFocus();
          return KeyEventResult.handled;
        }
        if (e.logicalKey == LogicalKeyboardKey.arrowUp && i > 0) {
          nodes[i - 1].requestFocus();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      });

  @override
  void dispose() {
    s.dispose();
    u.dispose();
    p.dispose();
    for (final n in nodes) {
      n.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final x = Xtream(s.text, u.text.trim(), p.text.trim());
      await x.login();
      await Store.save(x);
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
          context, MaterialPageRoute(builder: (_) => TvHome(x)), (r) => false);
    } catch (e) {
      if (!mounted) return;
      final m = '$e'.contains('hatalı')
          ? 'Kullanıcı adı veya şifre hatalı'
          : 'Bağlanılamadı. Linki ve interneti kontrol et.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(int i, TextEditingController c, String label,
          {bool hide = false}) =>
      Padding(
          padding: EdgeInsets.only(bottom: _s(context, 16)),
          child: TextField(
              controller: c,
              focusNode: nodes[i],
              obscureText: hide,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction:
                  i == 2 ? TextInputAction.done : TextInputAction.next,
              // Klavyedeki tik: sonraki alana gec, son alanda giris yap
              onEditingComplete: () {
                if (i == 2) {
                  submit();
                } else {
                  nodes[i + 1].requestFocus();
                }
              },
              style: TextStyle(fontSize: _s(context, 22)),
              decoration: InputDecoration(
                  labelText: label,
                  filled: true,
                  fillColor: const Color(0x14FFFFFF),
                  contentPadding: EdgeInsets.symmetric(
                      horizontal: _s(context, 20), vertical: _s(context, 18)),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: const BorderSide(color: Color(0x26FFFFFF))),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: const BorderSide(color: Color(0x26FFFFFF))),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(
                          color: TvTheme.p.ring, width: 2)))));

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: _bg,
      body: Container(
          decoration: _tvBgDeco,
          child: Center(
          child: SizedBox(
              width: _s(context, 640),
              child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                Image.asset('assets/logo.png',
                    height: _s(context, 90),
                    errorBuilder: (_, __, ___) => const SizedBox()),
                SizedBox(height: _s(context, 10)),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('Emre',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: _s(context, 44),
                          fontWeight: FontWeight.w800)),
                  Text('TV',
                      style: TextStyle(
                          color: _soft,
                          fontSize: _s(context, 44),
                          fontWeight: FontWeight.w800)),
                ]),
                SizedBox(height: _s(context, 28)),
                field(0, s, 'Sunucu linki (http://...:port)'),
                field(1, u, 'Kullanıcı adı'),
                field(2, p, 'Şifre', hide: true),
                SizedBox(height: _s(context, 8)),
                TvTile(
                    bare: true,
                    scale: 1.03,
                    onTap: submit,
                    builder: (c, f) => AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: double.infinity,
                        alignment: Alignment.center,
                        padding: EdgeInsets.symmetric(vertical: _s(c, 15)),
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
                        child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.login_rounded,
                                  size: _s(c, 22), color: Colors.white),
                              SizedBox(width: _s(c, 10)),
                              Text(busy ? 'Bağlanıyor...' : 'Giriş yap',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: _s(c, 20),
                                      fontWeight: FontWeight.w700)),
                            ]))),
              ]))))));
}
