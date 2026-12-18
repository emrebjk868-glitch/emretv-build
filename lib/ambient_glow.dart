import 'dart:async';
import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'store.dart';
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
  static const String _prefKey = 'ambient_glow_cache_v1';
  static const int _maxCache = 80;
  static final Map<String, Color> _cache = <String, Color>{};
  static bool _diskLoaded = false;
  static Timer? _saveTimer;
  Timer? _debounce;
  int _req = 0;
  late Color _color;
  static void _loadDisk() {
    if (_diskLoaded) return;
    _diskLoaded = true;
    try {
      final raw = Store.prefs.getString(_prefKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        decoded.forEach((k, v) {
          if (k is String && v is int) _cache[k] = Color(v);
        });
      }
    } catch (_) {}
  }
  static void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), () {
      try {
        final map = <String, int>{};
        _cache.forEach((k, c) => map[k] = c.value);
        Store.prefs.setString(_prefKey, jsonEncode(map));
      } catch (_) {}
    });
  }
  static Color? _peekCache(String? rawUrl) {
    final url = rawUrl?.trim() ?? '';
    if (url.isEmpty) return null;
    final hit = _cache.remove(url);
    if (hit != null) _cache[url] = hit;
    return hit;
  }
  @override
  void initState() {
    super.initState();
    _loadDisk();
    _color = _peekCache(widget.imageUrl) ?? widget.fallbackColor;
    _scheduleExtract(widget.imageUrl, immediate: true);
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
  void _scheduleExtract(String? rawUrl, {bool immediate = false}) {
    _debounce?.cancel();
    final url = rawUrl?.trim() ?? '';
    if (url.isEmpty) {
      _req++;
      if (_color != widget.fallbackColor) {
        setState(() => _color = widget.fallbackColor);
      }
      return;
    }
    final cached = _peekCache(url);
    if (cached != null) {
      _req++;
      if (_color != cached) {
        setState(() => _color = cached);
      }
      return;
    }
    final req = ++_req;
    if (immediate) {
      _extract(url, req);
    } else {
      _debounce = Timer(const Duration(milliseconds: 80), () {
        _extract(url, req);
      });
    }
  }
  Future<void> _extract(String url, int req) async {
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: ResizeImage(CachedNetworkImageProvider(url), width: 112),
        brightness: Brightness.dark,
      );
      if (!mounted || req != _req) return;
      final hsl = HSLColor.fromColor(scheme.primary);
      final tuned = hsl
          .withSaturation(hsl.saturation.clamp(0.45, 0.88).toDouble())
          .withLightness(hsl.lightness.clamp(0.38, 0.56).toDouble())
          .toColor();
      _cache.remove(url);
      if (_cache.length >= _maxCache) {
        _cache.remove(_cache.keys.first);
      }
      _cache[url] = tuned;
      _scheduleSave();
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
        duration: const Duration(milliseconds: 340),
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
