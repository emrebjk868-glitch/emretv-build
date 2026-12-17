import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

// Sinematik acilis: kirmizi-altin ok kenar kenar olusur, renkli isik cizgileri
// ekrana yayilir, EMRE TV yazisi belirir, kamera seride dalar, uygulama acilir.
// Uygulama, animasyon bitene kadar hic cizilmez (takilma/atlama olmaz).
class SplashGate extends StatefulWidget {
  static bool shown = false;
  final Widget child;
  final int durationMs;
  final int delayMs;
  final bool lite;
  const SplashGate(this.child,
      {super.key,
      this.durationMs = 5400,
      this.delayMs = 400,
      this.lite = false});
  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate>
    with SingleTickerProviderStateMixin {
  static const int total = 5400;
  AnimationController? _c;
  bool _done = false;
  ui.Image? _ok, _yazi;

  Future<ui.Image> _load(String path) async {
    final data = await rootBundle.load(path);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  @override
  void initState() {
    super.initState();
    if (SplashGate.shown) {
      _done = true;
      return;
    }
    SplashGate.shown = true;
    _c = AnimationController(
        vsync: this,
        animationBehavior: AnimationBehavior.preserve,
        duration: Duration(milliseconds: widget.durationMs));
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        _ok = await _load('assets/splash_ok.png');
        _yazi = await _load('assets/splash_yazi.png');
      } catch (e) {
        debugPrint('splash: $e');
      }
      if (widget.delayMs > 0) {
        await Future.delayed(Duration(milliseconds: widget.delayMs));
      }
      if (!mounted) return;
      _c!.forward().whenComplete(() {
        if (mounted) {
          final ok = _ok, yazi = _yazi;
          _ok = null;
          _yazi = null;
          setState(() => _done = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ok?.dispose();
            yazi?.dispose();
          });
        }
      });
    });
  }

  @override
  void dispose() {
    _c?.dispose();
    _ok?.dispose();
    _yazi?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 450),
          builder: (c, v, ch) => Opacity(opacity: v, child: ch),
          child: widget.child);
    }
    return Container(
        color: Colors.black,
        child: RepaintBoundary(
            child: AnimatedBuilder(
                animation: _c!,
                builder: (c, _) => CustomPaint(
                    size: Size.infinite,
                    painter: _IntroPainter(
                        _c!.value * total, _ok, _yazi, widget.lite)))));
  }
}

class _IntroPainter extends CustomPainter {
  final double ms;
  final ui.Image? ok, yazi;
  final bool lite;
  _IntroPainter(this.ms, this.ok, this.yazi, [this.lite = false]);

  static const _rayCols = [
    Color(0xFFE50914),
    Color(0xFFFF2A2A),
    Color(0xFFC9C9C9),
    Color(0xFFB00010),
    Color(0xFFFFFFFF),
    Color(0xFFFF5A5A),
    Color(0xFF8A8A8A),
  ];

  double _p(int start, int dur, [Curve cv = Curves.linear]) =>
      cv.transform(((ms - start) / dur).clamp(0.0, 1.0).toDouble());

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height / 2;
    final H = math.min(size.height * 0.52, size.width * 0.42);
    final aH = H * 1.12;
    final aW = aH * (ok == null ? 1.04 : ok!.width / ok!.height);
    final tw = math.min(H * 1.8, size.width * 0.72);
    final yi = yazi;
    final th = yi == null ? tw * 0.22 : tw * yi.height / yi.width;
    final blockH = aH + H * 0.1 + th;
    final left = cx - aW / 2, top = cy - blockH / 2;
    final sx = left + aW * 0.5, sy = top + aH * 0.5;

    final zoom = 1.0 + (lite ? 4.0 : 16.0) * _p(4300, 1000, Curves.easeInCubic);
    final fade = 1.0 - _p(4700, 650);
    final rays = _p(2300, 1900, Curves.easeOut);

    final halo = (0.15 + 0.5 * _p(1500, 1500, Curves.easeOut)) * fade;
    canvas.drawCircle(
        Offset(sx, sy),
        H * 1.4,
        Paint()
          ..shader = RadialGradient(colors: [
            Color.fromRGBO(229, 9, 20, halo * 0.55),
            const Color(0x00000000)
          ]).createShader(Rect.fromCircle(center: Offset(sx, sy), radius: H * 1.4)));

    if (rays > 0) {
      final a = math.sin(math.pi * _p(2300, 2300)).clamp(0.0, 1.0).toDouble() * fade;
      final n = lite ? 12 : 30;
      for (var i = 0; i < n; i++) {
        final k = (i / (n - 1)) * 2 - 1;
        final seed = ((i * 7919) % 13) / 13.0;
        final x = cx + k * size.width * 0.55 * rays;
        final w = 3.0 + seed * 9.0;
        final h = size.height * (0.5 + 0.5 * seed) * (0.4 + 0.6 * rays);
        final col = _rayCols[i % _rayCols.length];
        final r = Rect.fromLTWH(x - w / 2, cy - h / 2, w, h);
        canvas.drawRect(
            r,
            Paint()
              ..blendMode = BlendMode.plus
              ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    col.withOpacity(0),
                    col.withOpacity((0.85 * a * (1 - k.abs() * 0.5)).toDouble()),
                    col.withOpacity(0)
                  ]).createShader(r));
      }
    }

    final sp = _p(1500, 3100, Curves.easeOut);
    if (sp > 0) {
      final spCount = lite ? 10 : 28;
      for (var i = 0; i < spCount; i++) {
        final sd = ((i * 7919) % 97) / 97.0;
        final sd2 = ((i * 104729) % 89) / 89.0;
        final ang = (i / spCount) * 2 * math.pi + sd;
        final rr = H * (0.55 + 1.1 * sd2) * (0.35 + 0.65 * sp);
        final pos = Offset(sx + math.cos(ang) * rr, sy + math.sin(ang) * rr * 0.8);
        final a2 = (math.sin(math.pi * sp).clamp(0.0, 1.0).toDouble() * fade * (0.4 + 0.6 * sd)).toDouble();
        canvas.drawCircle(
            pos,
            1.2 + 2.4 * sd2,
            Paint()
              ..blendMode = BlendMode.plus
              ..color = (i % 3 == 0 ? const Color(0xFFFFFFFF) : const Color(0xFFFF2A2A)).withOpacity(a2));
      }
    }

    final px = left + aW * 0.52, py = top + aH * 0.49;
    canvas.save();
    canvas.translate(px + (cx - px) * _p(4300, 1000, Curves.easeInCubic),
        py + (cy - py) * _p(4300, 1000, Curves.easeInCubic));
    canvas.scale(zoom);
    canvas.translate(-px, -py);

    final glow = (0.25 + 0.75 * _p(1700, 900, Curves.easeOut)) * fade;
    final img = ok;
    if (img != null) {
      final dst = Rect.fromLTWH(left, top, aW, aH);
      final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      final art = Paint()
        ..filterQuality = lite ? FilterQuality.low : FilterQuality.high
        ..color = Color.fromRGBO(0, 0, 0, fade);

      void ciz() {
        if (!lite) {
          canvas.drawImageRect(
              img,
              src,
              dst,
              Paint()
                ..colorFilter = ColorFilter.mode(
                    Color.fromRGBO(229, 9, 20, 0.7 * glow), BlendMode.srcIn)
                ..imageFilter = ui.ImageFilter.blur(
                    sigmaX: aH * 0.06,
                    sigmaY: aH * 0.06,
                    tileMode: TileMode.decal));
        }
        canvas.drawImageRect(img, src, dst, art);
      }

      final pad = aH * 0.2;
      final xm = left + aW * 0.45, ym = top + aH * 0.5;
      final xr = left + aW + pad;
      final sol = _p(500, 1150, Curves.easeOutCubic);
      final ust = _p(1000, 1050, Curves.easeOutCubic);
      final alt = _p(1250, 1050, Curves.easeOutCubic);

      void bolge(Rect r) {
        if (r.width <= 0 || r.height <= 0) return;
        canvas.save();
        canvas.clipRect(r);
        ciz();
        canvas.restore();
      }

      void tarama(Offset a, Offset b, double pr) {
        if (pr <= 0 || pr >= 1) return;
        final lp = Paint()
          ..color = Color.fromRGBO(255, 150, 130, 0.9 * fade)
          ..strokeWidth = 3
          ..blendMode = BlendMode.plus;
        if (!lite) {
          lp.maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 5);
        }
        canvas.drawLine(a, b, lp);
      }

      if (sol >= 1 && ust >= 1 && alt >= 1) {
        ciz();
      } else {
        final ys = top - pad + (aH + 2 * pad) * sol;
        final xu = xm + (xr - xm) * ust;
        final xa = xm + (xr - xm) * alt;
        bolge(Rect.fromLTRB(left - pad, top - pad, xm, ys));
        bolge(Rect.fromLTRB(xm, top - pad, xu, ym));
        bolge(Rect.fromLTRB(xm, ym, xa, top + aH + pad));
        tarama(Offset(left - pad, ys), Offset(xm, ys), sol);
        tarama(Offset(xu, top - pad), Offset(xu, ym), ust);
        tarama(Offset(xa, ym), Offset(xa, top + aH + pad), alt);
      }

      final fp = _p(1950, 800);
      if (fp > 0 && fp < 1) {
        final fc = Offset(left + aW * 0.52, top + aH * 0.49);
        final fr = aH * 0.38;
        final fa = (0.85 * math.sin(math.pi * fp) * fade).toDouble();
        canvas.drawCircle(
            fc,
            fr,
            Paint()
              ..blendMode = BlendMode.plus
              ..shader = RadialGradient(colors: [
                Color.fromRGBO(255, 235, 225, fa),
                const Color(0x00FF2020)
              ]).createShader(Rect.fromCircle(center: fc, radius: fr)));
      }

      final sh = _p(2300, 1000, Curves.easeInOut);
      if (!lite && sh > 0 && sh < 1) {
        final box = dst.inflate(aH * 0.05);
        final bx = -1.6 + 3.2 * sh;
        canvas.saveLayer(box, Paint());
        canvas.drawImageRect(img, src, dst, art);
        canvas.drawRect(
            box,
            Paint()
              ..blendMode = BlendMode.srcATop
              ..shader = LinearGradient(
                  begin: Alignment(bx - 0.45, -1.0),
                  end: Alignment(bx + 0.45, 1.0),
                  colors: [
                    const Color(0x00FFFFFF),
                    Color.fromRGBO(255, 255, 255, 0.75 * fade),
                    const Color(0x00FFFFFF)
                  ]).createShader(box));
        canvas.restore();
      }
    }

    final traw = _p(2900, 1000, Curves.easeOut);
    final tp = (traw * fade).toDouble();
    if (traw > 0 && yi != null) {
      final ty = top + aH + H * 0.1 + (1 - traw) * 14;
      final cw = tw * traw;
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(cx - cw / 2, ty - 6, cw, th + 12));
      canvas.drawImageRect(
          yi,
          Rect.fromLTWH(0, 0, yi.width.toDouble(), yi.height.toDouble()),
          Rect.fromLTWH(cx - tw / 2, ty, tw, th),
          Paint()
            ..filterQuality = lite ? FilterQuality.low : FilterQuality.high
            ..color = Color.fromRGBO(0, 0, 0, tp));
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _IntroPainter old) => old.ms != ms || old.ok != ok || old.yazi != yazi || old.lite != lite;
}
