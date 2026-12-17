import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'store.dart';
import 'extras.dart';
import 'tv_theme.dart';

// Sadece TV: kumanda (yon tuslari + OK) ile gezilen detay sayfasi.

Color get _fxRed => TvTheme.p.accent;

BoxDecoration _fxLamp(bool f, double r,
        {bool strong = false, bool mark = false, bool flat = false}) =>
    BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: f
                ? [
                    TvTheme.p.accentDeep.withAlpha(0xF0),
                    TvTheme.p.accent.withAlpha(0xF0)
                  ]
                : flat
                    ? const [Color(0x14FFFFFF), Color(0x14FFFFFF)]
                    : [
                        TvTheme.p.bg.withAlpha(0xCC),
                        TvTheme.p.surface.withAlpha(0xCC)
                      ]),
        borderRadius: BorderRadius.circular(r),
        border: Border.all(
            color: f
                ? TvTheme.p.ring
                : flat
                    ? Colors.transparent
                    : mark
                        ? TvTheme.p.mark.withAlpha(0xCC)
                        : strong
                            ? Colors.white38
                            : Colors.white24,
            width: f ? 2.5 : 1.5),
        boxShadow: f
            ? [
                BoxShadow(
                    color: TvTheme.p.accent.withAlpha(0xAA),
                    blurRadius: 16,
                    offset: const Offset(0, 6))
              ]
            : null);
Color get _fxBg => TvTheme.p.bg;

bool _fxIsOk(KeyEvent e) =>
    e is KeyDownEvent &&
    (e.logicalKey == LogicalKeyboardKey.select ||
        e.logicalKey == LogicalKeyboardKey.enter ||
        e.logicalKey == LogicalKeyboardKey.numpadEnter ||
        e.logicalKey == LogicalKeyboardKey.gameButtonA ||
        e.logicalKey == LogicalKeyboardKey.space);

// Odaklanabilir ortak kapsayici
class TvFxFocus extends StatefulWidget {
  final Widget Function(BuildContext, bool) builder;
  final VoidCallback onTap;
  final ValueChanged<bool>? onFocus;
  final bool autofocus;
  final double scale;
  const TvFxFocus(
      {required this.builder,
      required this.onTap,
      this.onFocus,
      this.autofocus = false,
      this.scale = 1.05,
      super.key});
  @override
  State<TvFxFocus> createState() => _TvFxFocusState();
}

class _TvFxFocusState extends State<TvFxFocus> {
  bool f = false;
  @override
  Widget build(BuildContext context) => Focus(
      autofocus: widget.autofocus,
      onFocusChange: (v) {
        if (!mounted) return;
        setState(() => f = v);
        widget.onFocus?.call(v);
      },
      onKeyEvent: (n, e) {
        if (_fxIsOk(e)) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedScale(
              scale: f ? widget.scale : 1,
              duration: const Duration(milliseconds: 140),
              child: widget.builder(context, f))));
}

// Buyuk dugme
class TvFxBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool primary, autofocus;
  final ValueChanged<bool>? onFocus;
  const TvFxBtn(this.label, this.icon, this.onTap,
      {this.primary = false, this.autofocus = false, this.onFocus, super.key});
  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    double s(double v) => v * w / 1280;
    return TvFxFocus(
        autofocus: autofocus,
        onTap: onTap,
        onFocus: onFocus,
        builder: (c, f) => Container(
            padding:
                EdgeInsets.symmetric(horizontal: s(24), vertical: s(13)),
            decoration: _fxLamp(f, s(28), strong: primary),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon,
                  size: s(24),
                  color: primary
                      ? Colors.white
                      : (f ? Colors.white : Colors.white)),
              SizedBox(width: s(8)),
              Text(label,
                  style: TextStyle(
                      fontSize: s(18),
                      fontWeight: FontWeight.w700,
                      color: primary
                          ? Colors.white
                          : (f ? Colors.white : Colors.white))),
            ])));
  }
}

class _FxPill extends StatelessWidget {
  final String text;
  final IconData? icon;
  final double w;
  const _FxPill(this.text, this.w, {this.icon});
  @override
  Widget build(BuildContext context) {
    final k = w / 1280;
    return Container(
        padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 6 * k),
        decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.12),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.white24)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 16 * k, color: Colors.amber),
            SizedBox(width: 5 * k)
          ],
          Text(text,
              style:
                  TextStyle(fontSize: 14 * k, fontWeight: FontWeight.w700)),
        ]));
  }
}

class TvFxDetail extends StatefulWidget {
  final Item item;
  final bool series, episode;
  final Future<Map<String, String>> info;
  final Future<Map<String, List<Item>>> seasons;
  final void Function(Item, bool) onPlay;
  final VoidCallback onTrailer;
  final Future<dynamic> Function() onFav;
  const TvFxDetail(
      {required this.item,
      required this.series,
      required this.episode,
      required this.info,
      required this.seasons,
      required this.onPlay,
      required this.onTrailer,
      required this.onFav,
      super.key});
  @override
  State<TvFxDetail> createState() => _TvFxDetailState();
}

class _TvFxDetailState extends State<TvFxDetail> {
  final ScrollController _sc = ScrollController();
  Map<String, List<Item>>? _sea;
  bool _seaErr = false;
  String? _sel;

  @override
  void initState() {
    super.initState();
    if (widget.series) {
      widget.seasons.then((m) {
        if (!mounted) return;
        setState(() {
          _sea = m;
          final k = _keys(m);
          _sel = k.isEmpty ? null : k.first;
        });
      }).catchError((_) {
        if (mounted) setState(() => _seaErr = true);
      });
    }
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  List<String> _keys(Map<String, List<Item>> m) {
    final k = m.keys.toList();
    k.sort((a, b) {
      final x = int.tryParse(a), y = int.tryParse(b);
      if (x != null && y != null) return x.compareTo(y);
      return a.compareTo(b);
    });
    return k;
  }

  String _time(int s) =>
      '${s ~/ 3600}:${'${s ~/ 60 % 60}'.padLeft(2, '0')}:${'${s % 60}'.padLeft(2, '0')}';

  String _dur(Map<String, String> m) {
    final p = (m['duration'] ?? '').trim().split(':');
    if (p.length == 3) {
      final h = int.tryParse(p[0]) ?? 0, mi = int.tryParse(p[1]) ?? 0;
      if (h > 0) return '$h sa $mi dk';
      if (mi > 0) return '$mi dk';
    }
    final r = int.tryParse(m['episode_run_time'] ?? '') ?? 0;
    return r > 0 ? '$r dk' : '';
  }

  // Dizide kaldigin bolum, yoksa ilk bolum
  Item? _resume() {
    final m = _sea;
    if (m == null) return null;
    Item? first, last;
    for (final k in _keys(m)) {
      for (final e in m[k]!) {
        first ??= e;
        if (Store.position(e) > 10) last = e;
      }
    }
    return last ?? first;
  }

  void _top(bool f) {
    if (f && _sc.hasClients) {
      _sc.animateTo(0,
          duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.item;
    final w = MediaQuery.of(context).size.width;
    double s(double v) => v * w / 1280;
    final pos = Store.position(i);
    final fav = Store.isFavorite(i);
    return Scaffold(
        backgroundColor: _fxBg,
        body: Stack(children: [
          if (i.icon.isNotEmpty)
            Positioned.fill(
                child: Image.network(i.icon,
                    fit: BoxFit.cover,
                    cacheWidth: 320,
                    filterQuality: FilterQuality.low,
                    errorBuilder: (_, __, ___) => const SizedBox())),
          Positioned.fill(
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                TvTheme.p.bg.withAlpha(0xF2),
                TvTheme.p.bg.withAlpha(0xB8)
              ])))),
          Positioned.fill(
              child: SingleChildScrollView(
                  controller: _sc,
                  padding: EdgeInsets.fromLTRB(s(64), s(40), s(64), s(48)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _poster(i, s),
                              SizedBox(width: s(40)),
                              Expanded(child: _info(i, s, w, pos, fav)),
                            ]),
                        if (widget.series) _seasonsBlock(s, w),
                      ]))),
        ]));
  }

  Widget _poster(Item i, double Function(double) s) => Container(
      width: s(250),
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(s(18)),
          boxShadow: const [
            BoxShadow(color: Color(0xAA000000), blurRadius: 30)
          ]),
      child: ClipRRect(
          borderRadius: BorderRadius.circular(s(18)),
          child: AspectRatio(
              aspectRatio: 2 / 3,
              child: i.icon.isEmpty
                  ? ColoredBox(
                      color: TvTheme.p.surface,
                      child: const Center(child: Icon(Icons.movie, size: 48)))
                  : Image.network(i.icon,
                      fit: BoxFit.cover,
                      cacheWidth: 600,
                      loadingBuilder: (c, ch, p) =>
                          p == null ? ch : const ShimmerBox(),
                      errorBuilder: (_, __, ___) => ColoredBox(
                          color: TvTheme.p.surface,
                          child: const Center(child: Icon(Icons.movie, size: 48)))))));

  Widget _info(Item i, double Function(double) s, double w, int pos, bool fav) {
    final prim = widget.series
        ? () {
            final e = _resume();
            return e == null ? null : () => widget.onPlay(e, false);
          }()
        : () => widget.onPlay(i, false);
    final resumeSeries = widget.series && _resume() != null &&
        Store.position(_resume()!) > 10;
    final label = widget.series
        ? (resumeSeries ? 'Devam et' : 'İzle')
        : (pos > 10 ? 'Devam et (${_time(pos)})' : 'İzle');
    return FutureBuilder<Map<String, String>>(
        future: widget.info,
        builder: (_, sn) {
          final m = sn.data ?? <String, String>{};
          final year = Extras.year(i);
          final dur = _dur(m);
          final genres = (m['genre'] ?? '')
              .split(RegExp(r'[,/]'))
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .take(3)
              .toList();
          var score = i.score;
          if (score <= 0) {
            final r = double.tryParse(m['rating'] ?? '') ?? 0;
            if (r > 0 && r <= 10) score = r;
          }
          final plot = (m['plot'] ?? '').trim();
          final dir = (m['director'] ?? '').trim();
          final cast = (m['cast'] ?? '').trim();
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(i.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: s(40),
                        fontWeight: FontWeight.w800,
                        height: 1.1)),
                SizedBox(height: s(14)),
                Wrap(spacing: s(10), runSpacing: s(8), children: [
                  if (score > 0)
                    _FxPill(score.toStringAsFixed(1), w, icon: Icons.star),
                  if (year > 0) _FxPill('$year', w),
                  if (dur.isNotEmpty) _FxPill(dur, w),
                  for (final b in Extras.badges(i)) _FxPill(b, w),
                  for (final g in genres) _FxPill(g, w),
                ]),
                SizedBox(height: s(16)),
                if (plot.isNotEmpty)
                  Text(plot,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: s(17), height: 1.45, color: Colors.white70)),
                if (dir.isNotEmpty)
                  Padding(
                      padding: EdgeInsets.only(top: s(10)),
                      child: Text('Yönetmen: $dir',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: s(14), color: Colors.white54))),
                if (cast.isNotEmpty)
                  Padding(
                      padding: EdgeInsets.only(top: s(4)),
                      child: Text('Oyuncular: $cast',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: s(14), color: Colors.white54))),
                SizedBox(height: s(24)),
                Wrap(spacing: s(14), runSpacing: s(12), children: [
                  TvFxBtn(label, Icons.play_arrow_rounded, prim ?? () {},
                      primary: true, autofocus: true, onFocus: _top),
                  if (!widget.series && pos > 10)
                    TvFxBtn('Baştan başlat', Icons.replay_rounded,
                        () => widget.onPlay(i, true),
                        onFocus: _top),
                  if (!widget.episode)
                    TvFxBtn('Fragman', Icons.smart_display_rounded,
                        widget.onTrailer,
                        onFocus: _top),
                  if (!widget.episode)
                    TvFxBtn(fav ? 'Favoride' : 'Favori',
                        fav ? Icons.star_rounded : Icons.star_border_rounded,
                        () async {
                      await widget.onFav();
                      if (mounted) setState(() {});
                    }, onFocus: _top),
                ]),
              ]);
        });
  }

  Widget _seasonsBlock(double Function(double) s, double w) {
    if (_seaErr) {
      return Padding(
          padding: EdgeInsets.only(top: s(30)),
          child: const Text('Bölümler yüklenemedi'));
    }
    final m = _sea;
    if (m == null) {
      return Padding(
          padding: EdgeInsets.only(top: s(30)),
          child: const Center(child: CircularProgressIndicator()));
    }
    final keys = _keys(m);
    final eps = _sel == null ? <Item>[] : (m[_sel] ?? <Item>[]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(height: s(34)),
      Text('Sezonlar',
          style: TextStyle(fontSize: s(22), fontWeight: FontWeight.w800)),
      SizedBox(height: s(10)),
      SizedBox(
          height: s(58),
          child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(vertical: s(6)),
              itemCount: keys.length,
              itemBuilder: (_, n) {
                final on = keys[n] == _sel;
                return Padding(
                    padding: EdgeInsets.only(right: s(12)),
                    child: TvFxFocus(
                        onFocus: (f) {
                          if (f && _sel != keys[n]) {
                            setState(() => _sel = keys[n]);
                          }
                        },
                        onTap: () => setState(() => _sel = keys[n]),
                        builder: (c, f) => Container(
                            padding: EdgeInsets.symmetric(
                                horizontal: s(20), vertical: s(8)),
                            decoration: _fxLamp(f, s(24), mark: on),
                            child: Text('Sezon ${keys[n]}',
                                style: TextStyle(
                                    fontSize: s(17),
                                    fontWeight: FontWeight.w700,
                                    color:
                                        f ? Colors.white : Colors.white)))));
              })),
      SizedBox(height: s(12)),
      for (var n = 0; n < eps.length; n++) _episode(eps[n], n, s),
    ]);
  }

  Widget _episode(Item e, int n, double Function(double) s) {
    final p = Store.position(e);
    final pr = Extras.progress(e);
    return Padding(
        padding: EdgeInsets.only(bottom: s(8)),
        child: TvFxFocus(
            scale: 1.02,
            onTap: () => widget.onPlay(e, false),
            builder: (c, f) => Container(
                padding: EdgeInsets.symmetric(
                    horizontal: s(18), vertical: s(12)),
                decoration: _fxLamp(f, s(18), flat: true),
                child: Column(children: [
                  Row(children: [
                    Container(
                        width: s(36),
                        height: s(36),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: f ? _fxRed : Colors.white12,
                            shape: BoxShape.circle),
                        child: Text('${n + 1}',
                            style: TextStyle(
                                fontSize: s(16),
                                fontWeight: FontWeight.w800,
                                color: Colors.white))),
                    SizedBox(width: s(16)),
                    Expanded(
                        child: Text(e.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: s(18),
                                fontWeight: FontWeight.w600,
                                color: f ? Colors.white : Colors.white))),
                    if (p > 10)
                      Text(_time(p),
                          style: TextStyle(
                              fontSize: s(14),
                              color: f ? Colors.white70 : Colors.white54)),
                    SizedBox(width: s(10)),
                    Icon(Icons.play_arrow_rounded,
                        size: s(26), color: f ? Colors.white : Colors.white70),
                  ]),
                  if (pr > 0)
                    Padding(
                        padding: EdgeInsets.only(top: s(8)),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                                value: pr,
                                minHeight: s(4),
                                color: _fxRed,
                                backgroundColor: Colors.white12))),
                ]))));
  }
}
