import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
class PosterAmbientGlow extends StatefulWidget {
  final String? imageUrl;
  final Color fallbackColor;
  final double opacity;
  final Alignment center;
  final double radius;
  const PosterAmbientGlow({
    super.key,
    required this.imageUrl,
    required this.fallbackColor,
    this.opacity = 0.42,
    this.center = const Alignment(-0.35, -0.55),
    this.radius = 1.15,
  });
  @override
  State<PosterAmbientGlow> createState() => _PosterAmbientGlowState();
}
class _PosterAmbientGlowState extends State<PosterAmbientGlow> {
  static const int _maxCache = 80;
  static final Map<String, Color> _cache = <String, Color>{};
  Timer? _debounce;
  int _req = 0;
  late Color _color;
  @override
  void initState() {
    super.initState();
    _color = widget.fallbackColor;
    _scheduleExtract(widget.imageUrl);
  }
  @override
  void didUpdateWidget(covariant PosterAmbientGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _scheduleExtract(widget.imageUrl);
    } else if (oldWidget.fallbackColor != widget.fallbackColor &&
        (widget.imageUrl == null || widget.imageUrl!.trim().isEmpty)) {
      _color = widget.fallbackColor;
    }
  }
  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
  void _scheduleExtract(String? rawUrl) {
    _debounce?.cancel();
    final url = rawUrl?.trim() ?? '';
    if (url.isEmpty) {
      _req++;
      if (_color != widget.fallbackColor) {
        setState(() => _color = widget.fallbackColor);
      }
      return;
    }
    final cached = _cache[url];
    if (cached != null) {
      _req++;
      if (_color != cached) {
        setState(() => _color = cached);
      }
      return;
    }
    final req = ++_req;
    _debounce = Timer(const Duration(milliseconds: 180), () {
      _extract(url, req);
    });
  }
  Future<void> _extract(String url, int req) async {
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: CachedNetworkImageProvider(url),
        brightness: Brightness.dark,
      );
      if (!mounted || req != _req) return;
      final hsl = HSLColor.fromColor(scheme.primary);
      final tuned = hsl
          .withSaturation(hsl.saturation.clamp(0.45, 0.88).toDouble())
          .withLightness(hsl.lightness.clamp(0.38, 0.56).toDouble())
          .toColor();
      if (_cache.length >= _maxCache) {
        _cache.remove(_cache.keys.first);
      }
      _cache[url] = tuned;
      setState(() => _color = tuned);
    } catch (_) {
      if (!mounted || req != _req) return;
      if (_color != widget.fallbackColor) {
        setState(() => _color = widget.fallbackColor);
      }
    }
  }
  @override
  Widget build(BuildContext context) {
    final alpha1 = (widget.opacity * 255).round().clamp(0, 255).toInt();
    final alpha2 = (widget.opacity * 0.52 * 255).round().clamp(0, 255).toInt();
    return IgnorePointer(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: widget.center,
            radius: widget.radius,
            colors: <Color>[
              _color.withAlpha(alpha1),
              _color.withAlpha(alpha2),
              Colors.transparent,
            ],
            stops: const <double>[0.0, 0.50, 1.0],
          ),
        ),
      ),
    );
  }
}
