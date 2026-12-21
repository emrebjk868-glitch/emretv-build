import 'dart:async';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'store.dart';
import 'tmdb.dart';

// Film/dizi acilirken: ad solda ustte, ortada TMDB isim logosu once gri,
// sonra soldan saga KENDI renkleriyle dolar. Logo yoksa duz yazi kalir.
class TitleLogoLoading extends StatefulWidget {
  final dynamic player;
  final String title;
  final bool series;
  final bool dubbed;
  final VoidCallback onBack;
  final VoidCallback? onDone;
  const TitleLogoLoading(
      {required this.player,
      required this.title,
      required this.series,
      required this.dubbed,
      required this.onBack,
      this.onDone,
      super.key});
  @override
  State<TitleLogoLoading> createState() => _TitleLogoLoadingState();
}

class _TitleLogoLoadingState extends State<TitleLogoLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fill = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600));
  String? _logo;
  bool _lookupDone = false;
  bool _fading = false;
  bool _gone = false;
  bool _chip = false;
  String _dbg = '';
  Timer? _tick;
  Timer? _chipT;
  Timer? _goneT;
  final DateTime _t0 = DateTime.now();

  @override
  void initState() {
    super.initState();
    _lookup();
    _chipT = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _chip = true);
    });
    _tick = Timer.periodic(const Duration(milliseconds: 400), (_) => _check());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _chipT?.cancel();
    _goneT?.cancel();
    _fill.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    try {
      var k = await Store.tmdbKey();
      if (k == null || k.trim().isEmpty) {
        const e = String.fromEnvironment('TMDB_KEY');
        k = e.isEmpty ? null : e;
      }
      if (k == null) _dbg = 'anahtar yok';
      if (k != null && widget.title.trim().length > 1) {
        final u = await Tmdb(k)
            .logoByTitle(widget.title, widget.series)
            .timeout(const Duration(seconds: 6));
        if (u == null) _dbg = 'logo bulunamadi';
        if (u != null && mounted) {
          try {
            await precacheImage(NetworkImage(u), context)
                .timeout(const Duration(seconds: 6));
            _logo = u;
          } catch (_) {
            _dbg = 'logo indirilemedi';
          }
        }
      }
    } catch (_) {
      _dbg = 'arama hatasi';
    }
    if (!mounted) return;
    setState(() => _lookupDone = true);
    if (_logo != null) _fill.forward();
  }

  void _check() {
    if (!mounted || _fading) return;
    final ms = DateTime.now().difference(_t0).inMilliseconds;
    var started = false;
    try {
      final s = widget.player.state;
      var b = false;
      try {
        b = s.buffering == true;
      } catch (_) {}
      started = s.playing == true && !b && s.position > Duration.zero;
    } catch (_) {}
    final minMs = _logo != null ? 1800 : 400;
    if ((started && ms >= minMs && (_lookupDone || ms > 2500) && (_logo == null || _fill.isCompleted)) || ms > 15000) {
      _tick?.cancel();
      _tick = null;
      setState(() => _fading = true);
      _goneT = Timer(const Duration(milliseconds: 500), () {
        if (mounted) {
          setState(() => _gone = true);
          widget.onDone?.call();
        }
      });
    }
  }

  Widget _logoWidget(double lw) {
    final img = Image.network(_logo!,
        width: lw, cacheWidth: 520, fit: BoxFit.contain, gaplessPlayback: true);
    return SizedBox(
        width: lw,
        child: Stack(children: [
          Opacity(
              opacity: 0.5,
              child: ColorFiltered(
                  colorFilter: const ColorFilter.matrix(<double>[
                    0.3, 0.4, 0.1, 0, 0,
                    0.3, 0.4, 0.1, 0, 0,
                    0.3, 0.4, 0.1, 0, 0,
                    0, 0, 0, 1, 0,
                  ]),
                  child: img)),
          AnimatedBuilder(
              animation: _fill,
              builder: (c, _) => ClipRect(
                  child: Align(
                      alignment: Alignment.centerLeft,
                      widthFactor:
                          Curves.easeInOut.transform(_fill.value.clamp(0.0, 1.0)),
                      child: img))),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    if (_gone) return const SizedBox.shrink();
    final w = MediaQuery.of(context).size.width;
    final lw = (w * 0.62).clamp(180.0, 520.0).toDouble();
    return IgnorePointer(
        ignoring: _fading,
        child: AnimatedOpacity(
            opacity: _fading ? 0 : 1,
            duration: const Duration(milliseconds: 450),
            child: Container(
                color: Colors.black,
                child: SafeArea(
                    child: Stack(children: [
                  Positioned(
                      left: 4,
                      top: 4,
                      right: 12,
                      child: Row(children: [
                        IconButton(
                            onPressed: widget.onBack,
                            icon: const Icon(Icons.arrow_back,
                                color: Colors.white70)),
                        Flexible(
                            child: Text(widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    decoration: TextDecoration.none))),
                        if (widget.dubbed) ...[
                          const SizedBox(width: 10),
                          AnimatedOpacity(
                              opacity: _chip ? 1 : 0,
                              duration: const Duration(milliseconds: 500),
                              child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                      color: Colors.white24,
                                      borderRadius: BorderRadius.circular(14)),
                                  child: const Text('Türkçe dublaj',
                                      style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12,
                                          decoration: TextDecoration.none)))),
                        ],
                      ])),
                  Center(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                        if (_logo != null)
                          _logoWidget(lw)
                        else if (_lookupDone)
                          Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 32),
                              child: Text(widget.title,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                      decoration: TextDecoration.none))),
                        const SizedBox(height: 28),
                        const Text('Başlatılıyor…',
                            style: TextStyle(
                                color: Colors.white70,
                                fontSize: 16,
                                decoration: TextDecoration.none)),
                        if (_logo == null && _lookupDone && _dbg.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(_dbg,
                                  style: const TextStyle(
                                      color: Colors.white24,
                                      fontSize: 11,
                                      decoration: TextDecoration.none))),
                      ])),
                ])))));
  }
}
