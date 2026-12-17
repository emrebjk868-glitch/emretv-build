import 'package:flutter/material.dart';
import 'api.dart';
import 'posters.dart';
import 'tv_theme.dart';

// Sadece mobil icin ek arayuz parcalari. TV bunlari kullanmaz:
// UiX.mobile yalnizca lib/main.dart icinde true yapilir.
class UiX {
  static bool mobile = false;
  static bool tv = false;

  static Route<void> route(Widget w) => PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => w,
      transitionsBuilder: (_, a, __, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
            opacity: c,
            child: SlideTransition(
                position: Tween<Offset>(
                        begin: const Offset(0, 0.06), end: Offset.zero)
                    .animate(c),
                child: child));
      });
}

// Resim yuklenirken kayan iskelet
class ShimmerBox extends StatefulWidget {
  const ShimmerBox({super.key});
  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300))
    ..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: c,
      builder: (_, __) {
        final v = c.value * 1.6 - 0.3;
        return SizedBox.expand(
            child: DecoratedBox(
                decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          TvTheme.p.surface,
                          TvTheme.p.glass,
                          TvTheme.p.surface
                        ],
                        stops: [
                          (v - 0.3).clamp(0.0, 1.0).toDouble(),
                          v.clamp(0.0, 1.0).toDouble(),
                          (v + 0.3).clamp(0.0, 1.0).toDouble()
                        ]))));
      });
}

// Basinca hafif kuculur
class PressScale extends StatefulWidget {
  final VoidCallback onTap;
  final Widget child;
  final double scale;
  const PressScale(
      {required this.onTap, required this.child, this.scale = 0.95, super.key});
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool down = false;
  void _set(bool v) {
    if (mounted && down != v) setState(() => down = v);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
          scale: down ? widget.scale : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: widget.child));
}

// Hafif kayarak ve solarak gelme
class FadeSlide extends StatelessWidget {
  final Widget child;
  const FadeSlide({required this.child, super.key});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
          opacity: v.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c)),
      child: child);
}

// Tur / yil / sure rozetleri
class UiPill extends StatelessWidget {
  final String text;
  final IconData? icon;
  const UiPill(this.text, {this.icon, super.key});
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white12)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: Colors.white70),
          const SizedBox(width: 4)
        ],
        Text(text,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ]));
}

// Poster seridi yuklenirken iskelet kartlar
class SkeletonStrip extends StatelessWidget {
  const SkeletonStrip({super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
      height: 210,
      child: ListView.builder(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          itemCount: 6,
          itemBuilder: (_, i) => Container(
              width: 128,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(children: [
                const Expanded(
                    child: ClipRRect(
                        borderRadius: BorderRadius.all(Radius.circular(16)),
                        child: ShimmerBox())),
                const SizedBox(height: 8),
                const SizedBox(
                    height: 10,
                    width: 80,
                    child: ClipRRect(
                        borderRadius: BorderRadius.all(Radius.circular(4)),
                        child: ShimmerBox())),
                const SizedBox(height: 4),
              ]))));
}

// "Tumu" sayfasi
class AllScreen extends StatelessWidget {
  final Xtream x;
  final String title;
  final Future<List<Item>> items;
  final int sort0;
  const AllScreen(this.x, this.title, this.items, this.sort0, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(title)),
      body: FutureBuilder<List<Item>>(
          future: items,
          builder: (_, s) {
            if (s.hasError) return const Center(child: Text('Yüklenemedi'));
            if (!s.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return PosterGrid(x, s.data!, sort0: sort0);
          }));
}
