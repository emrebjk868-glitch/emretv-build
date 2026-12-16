import 'dart:ui' as ui;
import 'package:flutter/material.dart';

Widget _lamp(Widget child, {double r = 32}) {
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(r),
      gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x40FF4A3D), Color(0xFFFF3B30)]),
      boxShadow: const [
        BoxShadow(
            color: Color(0x73E50914), blurRadius: 22, offset: Offset(0, 6))
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(1.5),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r - 1.5),
          gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xE02A0508), Color(0xE06A0912)]),
        ),
        child: child,
      ),
    ),
  );
}

Widget heroBtn({required VoidCallback onTap}) {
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
                decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFFF5A4D), Color(0xFFC40012)])),
                child: const Icon(Icons.play_arrow_rounded,
                    color: Colors.white, size: 26),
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
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(32),
      color: const Color(0x14FFFFFF),
      boxShadow: const [BoxShadow(color: Color(0x33E50914), blurRadius: 14)],
    ),
    child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: Size(full ? double.infinity : 0, 50),
        shape: const StadiumBorder(),
        side: const BorderSide(color: Color(0x99E50914), width: 1.4),
      ),
      onPressed: onPressed,
      icon: const Icon(Icons.smart_display_rounded, color: Color(0xFFFF4A3D)),
      label: label,
    ),
  );
}

Widget heroBg(String icon) {
  final url = icon.replaceFirst(RegExp(r'/t/p/w\d+/'), '/t/p/w780/');
  Widget img(Alignment al) => Image.network(url,
      fit: BoxFit.cover,
      alignment: al,
      errorBuilder: (_, __, ___) =>
          const ColoredBox(color: Color(0xFF1A1C24)));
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
  Widget build(BuildContext context) => Container(
        width: 4,
        height: h,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFF5A4D), Color(0xFFB3000F)]),
          boxShadow: const [
            BoxShadow(color: Color(0x66FF3B30), blurRadius: 8)
          ],
        ),
      );
}
