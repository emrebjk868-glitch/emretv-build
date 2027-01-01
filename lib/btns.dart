import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'tv_theme.dart';

Widget _lamp(Widget child, {double r = 24}) {
  final p = TvTheme.p;
  final glow =
      p.id == 'antrasit' ? p.mark.withAlpha(0x22) : p.accent.withAlpha(0x3D);
  final fillEnd = Color.lerp(p.hudB, p.accentDeep, 0.42)!.withAlpha(0xE6);
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(r),
      gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.ring.withAlpha(0x2E), p.mark.withAlpha(0xB8)]),
      boxShadow: [
        BoxShadow(color: glow, blurRadius: 12, offset: const Offset(0, 3))
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(1.0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r - 1.0),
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
          borderRadius: BorderRadius.circular(23),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 5, 14, 5),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          p.btn,
                          Color.lerp(p.btn, p.accentDeep, 0.30)!
                        ])),
                child: Icon(Icons.play_arrow_rounded, color: p.onBtn, size: 21),
              ),
              const SizedBox(width: 9),
              const Text('İncele ve izle',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2)),
              const SizedBox(width: 3),
              const Icon(Icons.chevron_right_rounded,
                  color: Colors.white70, size: 18),
            ]),
          ),
        ),
      ),
      r: 24,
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
          minimumSize: Size(full ? double.infinity : 0, 45),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.play_arrow_rounded, size: 22),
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
      p.id == 'antrasit' ? p.mark.withAlpha(0x14) : p.accent.withAlpha(0x20);
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      color: const Color(0x10FFFFFF),
      boxShadow: [BoxShadow(color: glow, blurRadius: 8)],
    ),
    child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: Size(full ? double.infinity : 0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: const StadiumBorder(),
        side: BorderSide(color: p.mark.withAlpha(0x73), width: 1.0),
      ),
      onPressed: onPressed,
      icon: Icon(Icons.smart_display_rounded, color: p.soft, size: 20),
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
                stops: [0.0, 0.22, 0.52, 0.78, 1.0],
                colors: [
          Color(0xA6000000),
          Color(0x00000000),
          Color(0x00000000),
          Color(0x99000000),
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
        minimumSize: Size(full ? double.infinity : 0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: const StadiumBorder(),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      label: label,
    ),
    r: 24,
  );
}

class AccentBar extends StatelessWidget {
  final double h;
  const AccentBar({super.key, this.h = 20});
  @override
  Widget build(BuildContext context) {
    final p = TvTheme.p;
    final glow =
        p.id == 'antrasit' ? p.mark.withAlpha(0x28) : p.mark.withAlpha(0x44);
    return Container(
      width: 3,
      height: h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [p.mark, p.accentDeep]),
        boxShadow: [BoxShadow(color: glow, blurRadius: 5)],
      ),
    );
  }
}
