import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'tv_theme.dart';

Widget _lamp(Widget child, {double r = 32}) {
  final p = TvTheme.p;
  final glow =
      p.id == 'antrasit' ? p.mark.withAlpha(0x33) : p.accent.withAlpha(0x73);
  final fillEnd = Color.lerp(p.hudB, p.accentDeep, 0.55)!.withAlpha(0xE0);
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(r),
      gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.ring.withAlpha(0x40), p.mark]),
      boxShadow: [
        BoxShadow(color: glow, blurRadius: 22, offset: const Offset(0, 6))
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(1.5),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r - 1.5),
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [p.hudA, fillEnd]),
        ),
        child: child,
      ),
    ),
  );
}

Widget heroBtn({required VoidCallback onTap}) {
  final p = TvTheme.p;
  return Align(
    alignment: Alignment.centerLeft,
    child: _lamp(
      Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          p.btn,
                          Color.lerp(p.btn, p.accentDeep, 0.35)!
                        ])),
                child: Icon(Icons.play_arrow_rounded, color: p.onBtn, size: 26),
              ),
              const SizedBox(width: 12),
              const Text('İncele ve izle',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3)),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right_rounded,
                  color: Colors.white70, size: 22),
            ]),
          ),
        ),
      ),
    ),
  );
}

Widget izleBtn(
    {required VoidCallback? onPressed,
    required Widget label,
    bool full = false}) {
  return Opacity(
    opacity: onPressed == null ? 0.55 : 1,
    child: _lamp(
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white70,
          minimumSize: Size(full ? double.infinity : 0, 52),
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.play_arrow_rounded, size: 28),
        label: label,
      ),
    ),
  );
}

Widget fragBtn(
    {required VoidCallback? onPressed,
    required Widget label,
    bool full = false}) {
  final p = TvTheme.p;
  final glow =
      p.id == 'antrasit' ? p.mark.withAlpha(0x1F) : p.accent.withAlpha(0x33);
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(32),
      color: const Color(0x14FFFFFF),
      boxShadow: [BoxShadow(color: glow, blurRadius: 14)],
    ),
    child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: Size(full ? double.infinity : 0, 50),
        shape: const StadiumBorder(),
        side: BorderSide(color: p.mark.withAlpha(0x99), width: 1.4),
      ),
      onPressed: onPressed,
      icon: Icon(Icons.smart_display_rounded, color: p.soft),
      label: label,
    ),
  );
}

Widget heroBg(String icon) {
  final url = icon.replaceFirst(RegExp(r'/t/p/w\d+/'), '/t/p/w780/');
  Widget img(Alignment al) => Image.network(url,
      fit: BoxFit.cover,
      alignment: al,
      errorBuilder: (_, __, ___) => ColoredBox(color: TvTheme.p.surface));
  Widget fade(Widget c, List<double> st, List<Color> cl) => ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: st,
              colors: cl)
          .createShader(r),
      child: c);
  return Stack(fit: StackFit.expand, children: [
    fade(
        ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: img(Alignment.bottomCenter)),
        const [0.0, 0.5, 1.0],
        const [Color(0x00FFFFFF), Color(0x99FFFFFF), Color(0x00FFFFFF)]),
    fade(img(Alignment.topCenter), const [0.0, 0.55, 1.0],
        const [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)]),
    const DecoratedBox(
        decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.2, 0.5, 0.72, 1.0],
                colors: [
          Color(0xB3000000),
          Color(0x00000000),
          Color(0x00000000),
          Color(0x70000000),
          Color(0x00000000)
        ]))),
  ]);
}

Widget lampBtn(
    {required VoidCallback? onPressed,
    required Widget label,
    IconData icon = Icons.skip_next_rounded,
    bool full = false}) {
  return _lamp(
    FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: const StadiumBorder(),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 22),
      label: label,
    ),
    r: 26,
  );
}

class AccentBar extends StatelessWidget {
  final double h;
  const AccentBar({super.key, this.h = 20});
  @override
  Widget build(BuildContext context) {
    final p = TvTheme.p;
    final glow =
        p.id == 'antrasit' ? p.mark.withAlpha(0x38) : p.mark.withAlpha(0x66);
    return Container(
      width: 4,
      height: h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [p.mark, p.accentDeep]),
        boxShadow: [BoxShadow(color: glow, blurRadius: 8)],
      ),
    );
  }
}
