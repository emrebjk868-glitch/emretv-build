import 'package:flutter/material.dart';
import 'tv_theme.dart';

class SkeletonGrid extends StatefulWidget {
  const SkeletonGrid({super.key});
  @override
  State<SkeletonGrid> createState() => _SkeletonGridState();
}

class _SkeletonGridState extends State<SkeletonGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, cs) {
        final h = cs.maxHeight.isFinite ? cs.maxHeight : 300.0;
        final w = cs.maxWidth.isFinite ? cs.maxWidth : 360.0;
        return SizedBox(
          width: w,
          height: h,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final col = Color.lerp(TvTheme.p.surface,
                  TvTheme.p.glass, Curves.easeInOut.transform(_c.value))!;
              return GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.62),
                itemCount: 12,
                itemBuilder: (_, __) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                          child: Container(
                              decoration: BoxDecoration(
                                  color: col,
                                  borderRadius: BorderRadius.circular(14)))),
                      const SizedBox(height: 6),
                      Container(
                          height: 10,
                          width: 60,
                          decoration: BoxDecoration(
                              color: col,
                              borderRadius: BorderRadius.circular(5))),
                    ]),
              );
            },
          ),
        );
      });
}
