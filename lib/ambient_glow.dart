import 'dart:async';
import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'store.dart';
class _GlowEntry {
  final int color;
  final String url;
  final bool isBackdrop;
  const _GlowEntry(this.color, this.url, this.isBackdrop);
}
class PosterAmbientGlow extends StatefulWidget {
  final String? imageUrl;
  final String? cacheKey;
  final bool isFallbackImage;
  final Color fallbackColor;
  final double opacity;
  final Alignment center;
  final double radius;
  const PosterAmbientGlow({
    super.key,
    required this.imageUrl,
    this.cacheKey,
    this.isFallbackImage = false,
    required this.fallbackColor,
    this.opacity = 0.42,
    this.center = const Alignment(-0.35, -0.55),
    this.radius = 1.15,
  });
  @override
  State<PosterAmbientGlow> createState() => _PosterAmbientGlowState();
}
class _PosterAmbientGlowState extends State<PosterAmbientGlow> {
  static const String _prefKey = 'ambient_glow_cache_v2';
  static const int _maxCache = 120;
  static final Map<String, _GlowEntry> _cache = <String, _GlowEntry>{};
  static bool _diskLoaded = false;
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
          if (k is String && v is List && v.length >= 3 && v[0] is int && v[1] is String && v[2] is bool) {
            _cache[k] = _GlowEntry(v[0] as int, v[1] as String, v[2] as bool);
          }
        });
      }
    } catch (_) {}
  }
  static void _saveNow() {
    try {
      final map = <String, List<Object>>{};
      _cache.forEach((k, e) => map[k] = <Object>[e.color, e.url, e.isBackdrop]);
      Store.prefs.setString(_prefKey, jsonEncode(map));
    } catch (_) {}
  }
  static _GlowEntry? _peekCache(String key) {
    final hit = _cache.remove(key);
    if (hit != null) _cache[key] = hit;
    return hit;
  }
  String _keyOf(PosterAmbientGlow w) {
    final ck = w.cacheKey?.trim() ?? '';
    if (ck.isNotEmpty) return ck;
    return w.imageUrl?.trim() ?? '';
  }
  @override
  void initState() {
    super.initState();
    _loadDisk();
    final k = _keyOf(widget);
    final hit = k.isEmpty ? null : _peekCache(k);
    _color = hit != null ? Color(hit.color) : widget.fallbackColor;
    _maybeExtract(immediate: true);
  }
  @override
  void didUpdateWidget(covariant PosterAmbientGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldKey = _keyOf(oldWidget);
    final newKey = _keyOf(widget);
    final oldUrl = oldWidget.imageUrl?.trim() ?? '';
    final newUrl = widget.imageUrl?.trim() ?? '';
    if (oldKey == newKey && oldUrl == newUrl && oldWidget.isFallbackImage == widget.isFallbackImage) {
      return;
    }
    if (oldKey != newKey) {
      final hit = newKey.isEmpty ? null : _peekCache(newKey);
      if (hit != null) {
        _color = Color(hit.color);
      } else if (newUrl.isEmpty) {
        _color = widget.fallbackColor;
      }
      _maybeExtract(immediate: false);
    } else {
      _maybeExtract(immediate: true);
    }
  }
  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
  void _maybeExtract({required bool immediate}) {
    _debounce?.cancel();
    final key = _keyOf(widget);
    final url = widget.imageUrl?.trim() ?? '';
    if (key.isEmpty || url.isEmpty) {
      _req++;
      return;
    }
    final hit = _cache[key];
    final isBd = !widget.isFallbackImage;
    if (hit != null) {
      if (hit.isBackdrop && !isBd) {
        _req++;
        return;
      }
      if (hit.url == url && hit.isBackdrop == isBd) {
        _req++;
        return;
      }
    }
    final req = ++_req;
    if (immediate) {
      _extract(key, url, isBd, req);
    } else {
      _debounce = Timer(const Duration(milliseconds: 80), () {
        _extract(key, url, isBd, req);
      });
    }
  }
  Future<void> _extract(String key, String url, bool isBd, int req) async {
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: ResizeImage(CachedNetworkImageProvider(url), width: 112),
        brightness: Brightness.dark,
      );
      final prev = _cache[key];
      if (prev != null && prev.isBackdrop && !isBd) return;
      final hsl = HSLColor.fromColor(scheme.primary);
      final tuned = hsl
          .withSaturation(hsl.saturation.clamp(0.45, 0.88).toDouble())
          .withLightness(hsl.lightness.clamp(0.38, 0.56).toDouble())
          .toColor();
      _cache.remove(key);
      if (_cache.length >= _maxCache) {
        _cache.remove(_cache.keys.first);
      }
      _cache[key] = _GlowEntry(tuned.value, url, isBd);
      _saveNow();
      if (!mounted || req != _req) return;
      setState(() => _color = tuned);
    } catch (_) {}
  }
  @override
  Widget build(BuildContext context) {
    final scale = _color.opacity;
    final alpha1 = (widget.opacity * scale * 255).round().clamp(0, 255).toInt();
    final alpha2 = (widget.opacity * 0.52 * scale * 255).round().clamp(0, 255).toInt();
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
