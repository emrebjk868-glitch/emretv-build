part of 'main_tv.dart';

class _TvEpAlert {
  final String seriesId;
  final Item series;
  final Item? episode;
  final String epCode;
  final String epLabel;
  final int newCount;
  final int detectedAt;

  const _TvEpAlert({
    required this.seriesId,
    required this.series,
    this.episode,
    required this.epCode,
    required this.epLabel,
    required this.newCount,
    required this.detectedAt,
  });

  String get title => series.title;

  String get posterUrl =>
      series.icon.isNotEmpty ? series.icon : (episode?.icon ?? '');

  String get dateText {
    final dt = DateTime.fromMillisecondsSinceEpoch(detectedAt);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Bugün';
    if (diff == 1) return 'Dün';
    String two(int v) => v < 10 ? '0$v' : '$v';
    return '${two(dt.day)}.${two(dt.month)}.${dt.year}';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sid': seriesId,
        's': series.toJson(),
        if (episode != null) 'ep': episode!.toJson(),
        'code': epCode,
        'lbl': epLabel,
        'cnt': newCount,
        'ts': detectedAt,
      };

  static _TvEpAlert? fromJson(Object? raw) {
    try {
      if (raw is! Map) return null;
      final sMap = raw['s'];
      if (sMap is! Map) return null;
      final epMap = raw['ep'];
      final sid = '${raw['sid'] ?? ''}';
      if (sid.isEmpty) return null;
      return _TvEpAlert(
        seriesId: sid,
        series: Item.fromJson(Map<String, dynamic>.from(sMap)),
        episode: epMap is Map
            ? Item.fromJson(Map<String, dynamic>.from(epMap))
            : null,
        epCode: '${raw['code'] ?? ''}',
        epLabel: '${raw['lbl'] ?? ''}',
        newCount: ((raw['cnt'] ?? 1) as num).toInt().clamp(1, 999).toInt(),
        detectedAt: ((raw['ts'] ?? 0) as num).toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}

class _TvEpAlerts {
  static const String _prefKey = 'tv_ep_unread_v1';
  static const String _seenPrefix = 'tv_ep_seen_';
  static const int _maxItems = 40;
  static final RegExp _seRe = RegExp(r'[Ss](\d{1,2})\s*[Ee](\d{1,3})');

  static List<_TvEpAlert> load() {
    try {
      final raw = Store.prefs.getString(_prefKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final out = <_TvEpAlert>[];
      for (final e in decoded) {
        final it = _TvEpAlert.fromJson(e);
        if (it != null) out.add(it);
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static Future<void> save(List<_TvEpAlert> list) async {
    try {
      final trimmed = list.length > _maxItems ? list.sublist(0, _maxItems) : list;
      await Store.prefs.setString(
        _prefKey,
        jsonEncode(trimmed.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  static int totalCount(List<_TvEpAlert> list) =>
      list.fold<int>(0, (a, e) => a + e.newCount);

  static Future<List<_TvEpAlert>> markRead(String seriesId) async {
    final next = load().where((e) => e.seriesId != seriesId).toList();
    await save(next);
    return next;
  }

  static Future<List<_TvEpAlert>> clearAll() async {
    await save(const []);
    return const [];
  }

  static Future<List<_TvEpAlert>> check(Xtream x) async {
    try {
      await Store.prefs.reload();
    } catch (_) {}
    final favs = Store.favorites().where((f) => f.kind == Kind.series).toList();
    final favIds = favs.map((f) => f.id).toSet();
    final byId = <String, _TvEpAlert>{};
    for (final it in load()) {
      if (favIds.contains(it.seriesId)) byId[it.seriesId] = it;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final s in favs) {
      try {
        final eps = await x.episodes(s.id);
        final count = eps.values.fold<int>(0, (a, l) => a + l.length);
        final seenKey = '$_seenPrefix${s.id}';
        final prevTv = Store.prefs.getInt(seenKey);
        final prevMob = Store.prefs.getInt('epc_${s.id}');
        final base = prevTv ?? prevMob;
        await Store.prefs.setInt(seenKey, count);
        if (base != null && count > base) {
          final add = count - base;
          final sortedKeys = eps.keys
              .where((k) => (eps[k]?.isNotEmpty ?? false))
              .toList()
            ..sort((a, b) =>
                (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0));
          Item? lastEp;
          String epCode = '';
          String epLabel =
              add == 1 ? 'Yeni bölüm eklendi' : '$add yeni bölüm eklendi';
          if (sortedKeys.isNotEmpty) {
            final sk = sortedKeys.last;
            final list = eps[sk]!;
            lastEp = list.last;
            final m = _seRe.firstMatch(lastEp.name);
            final sNum = int.tryParse(sk);
            if (m != null) {
              epCode =
                  'S${m.group(1)!.padLeft(2, '0')}E${m.group(2)!.padLeft(2, '0')}';
            } else if (sNum != null) {
              epCode =
                  'S${sNum.toString().padLeft(2, '0')}E${list.length.toString().padLeft(2, '0')}';
            }
            if (sNum != null) {
              epLabel = '$sNum. Sezon ${list.length}. Bölüm';
            } else if (lastEp.name.trim().isNotEmpty) {
              epLabel = lastEp.name.trim();
            }
          }
          final oldAlert = byId[s.id];
          byId[s.id] = _TvEpAlert(
            seriesId: s.id,
            series: s,
            episode: lastEp ?? oldAlert?.episode,
            epCode: epCode.isNotEmpty ? epCode : (oldAlert?.epCode ?? ''),
            epLabel: epLabel,
            newCount: (oldAlert?.newCount ?? 0) + add,
            detectedAt: nowMs,
          );
        }
      } catch (_) {}
    }
    final next = byId.values.toList()
      ..sort((a, b) => b.detectedAt.compareTo(a.detectedAt));
    await save(next);
    return next;
  }
}

class _TvNotifToast extends StatelessWidget {
  final String text;
  const _TvNotifToast({required this.text});

  @override
  Widget build(BuildContext context) {
    final p = TvTheme.p;
    final isAnt = p.id == 'antrasit';
    final glow = isAnt ? p.mark.withAlpha(0x45) : p.accent.withAlpha(0x88);
    return IgnorePointer(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: _s(context, 16),
          vertical: _s(context, 11),
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              p.hudA.withAlpha(0xF2),
              Color.lerp(p.hudB, p.accentDeep, 0.45)!.withAlpha(0xEE),
            ],
          ),
          border: Border.all(
            color: p.ring.withAlpha(0x99),
            width: 1.3,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: glow,
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: _s(context, 28),
              height: _s(context, 28),
              decoration: BoxDecoration(
                color: p.btn,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.notifications_active_rounded,
                size: _s(context, 16),
                color: p.onBtn,
              ),
            ),
            SizedBox(width: _s(context, 10)),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: _s(context, 14),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TvNotifPanel extends StatefulWidget {
  final List<_TvEpAlert> items;
  final bool checking;
  final ValueChanged<_TvEpAlert> onWatch;
  final ValueChanged<String> onReadOne;
  final VoidCallback onReadAll;
  final VoidCallback onRefresh;
  final VoidCallback onClose;

  const _TvNotifPanel({
    required this.items,
    required this.checking,
    required this.onWatch,
    required this.onReadOne,
    required this.onReadAll,
    required this.onRefresh,
    required this.onClose,
  });

  @override
  State<_TvNotifPanel> createState() => _TvNotifPanelState();
}

class _TvNotifPanelState extends State<_TvNotifPanel> {
  int _sel = 0;

  @override
  void didUpdateWidget(covariant _TvNotifPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_sel >= widget.items.length) {
      _sel = widget.items.isEmpty ? 0 : widget.items.length - 1;
    }
  }

  Widget _primaryBtn(BuildContext c, String label, IconData icon,
          VoidCallback onTap,
          {bool autofocus = false}) =>
      TvTile(
        bare: true,
        autofocus: autofocus,
        scale: 1.04,
        onTap: onTap,
        builder: (ctx, f) {
          final p = TvTheme.p;
          final isAnt = p.id == 'antrasit';
          final glow = isAnt
              ? p.mark.withAlpha(f ? 0x73 : 0x3D)
              : p.accent.withAlpha(f ? 0xBA : 0x78);
          final fillEnd = Color.lerp(p.hudB, p.accentDeep, f ? 0.72 : 0.55)!
              .withAlpha(0xF0);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: EdgeInsets.all(f ? 2.0 : 1.4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  p.ring.withAlpha(f ? 0xE6 : 0x6E),
                  f ? p.btnRing : p.mark,
                ],
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: glow,
                  blurRadius: f ? 20 : 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(f ? 20.0 : 20.6),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[p.hudA, fillEnd],
                ),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: _s(ctx, 16),
                  vertical: _s(ctx, 9),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(icon, size: _s(ctx, 18), color: Colors.white),
                    SizedBox(width: _s(ctx, 6)),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: _s(ctx, 13.5),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );

  Widget _secondaryBtn(BuildContext c, String label, IconData icon,
          VoidCallback onTap,
          {bool autofocus = false}) =>
      TvTile(
        bare: true,
        autofocus: autofocus,
        scale: 1.04,
        onTap: onTap,
        builder: (ctx, f) {
          final p = TvTheme.p;
          final isAnt = p.id == 'antrasit';
          final glow =
              isAnt ? p.mark.withAlpha(0x45) : p.accent.withAlpha(0x70);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: EdgeInsets.symmetric(
              horizontal: _s(ctx, 14),
              vertical: _s(ctx, 8),
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  p.hudA.withAlpha(f ? 0xF0 : 0xCC),
                  Color.lerp(p.hudB, p.accentDeep, f ? 0.45 : 0.22)!
                      .withAlpha(f ? 0xEC : 0xBC),
                ],
              ),
              border: Border.all(
                color: f ? p.ring : Colors.white.withAlpha(0x3D),
                width: f ? 1.7 : 1.0,
              ),
              boxShadow: f
                  ? <BoxShadow>[
                      BoxShadow(
                        color: glow,
                        blurRadius: 14,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(icon, size: _s(ctx, 16), color: Colors.white),
                SizedBox(width: _s(ctx, 6)),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: _s(ctx, 13),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );

  Widget _poster(BuildContext c, String url, double w, double h, double r) =>
      ClipRRect(
        borderRadius: BorderRadius.circular(r),
        child: Container(
          width: w,
          height: h,
          color: const Color(0xFF1A1E28),
          child: url.isEmpty
              ? Icon(Icons.tv_rounded, color: Colors.white38, size: w * 0.42)
              : tvNet(
                  url,
                  fit: BoxFit.cover,
                  cacheWidth: 280,
                  errorBuilder: (_, __, ___) => Icon(
                    Icons.tv_rounded,
                    color: Colors.white38,
                    size: w * 0.42,
                  ),
                ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = TvTheme.p;
    final items = widget.items;
    final total = _TvEpAlerts.totalCount(items);
    final selected = items.isEmpty
        ? null
        : items[_sel.clamp(0, items.length - 1).toInt()];
    final maxH = (MediaQuery.of(context).size.height - _s(context, 108))
        .clamp(_s(context, 380), _s(context, 500))
        .toDouble();
    return FocusTraversalGroup(
      policy: ReadingOrderTraversalPolicy(),
      child: Container(
        width: _s(context, 588),
        height: maxH,
        padding: EdgeInsets.fromLTRB(
          _s(context, 18),
          _s(context, 14),
          _s(context, 18),
          _s(context, 12),
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              p.hudA.withAlpha(0xF5),
              Color.lerp(p.hudB, p.bgEnd, 0.35)!.withAlpha(0xF5),
            ],
          ),
          border: Border.all(
            color: p.ring.withAlpha(0x4D),
            width: 1.2,
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x99000000),
              blurRadius: 32,
              offset: Offset(-8, 12),
            ),
          ],
        ),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  total > 0 ? 'YENİ BÖLÜMLER ($total)' : 'YENİ BÖLÜMLER',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: _s(context, 16),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                const Spacer(),
                if (widget.checking)
                  SizedBox(
                    width: _s(context, 16),
                    height: _s(context, 16),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: p.mark,
                    ),
                  )
                else
                  Icon(
                    total > 0
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_none_rounded,
                    size: _s(context, 20),
                    color: total > 0 ? p.soft : Colors.white70,
                  ),
              ],
            ),
            SizedBox(height: _s(context, 10)),
            const Divider(height: 1, color: Color(0x26FFFFFF)),
            SizedBox(height: _s(context, 12)),
            Expanded(
              child: selected == null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.notifications_off_outlined,
                            size: _s(context, 42),
                            color: Colors.white38,
                          ),
                          SizedBox(height: _s(context, 10)),
                          Text(
                            'Yeni bölüm yok',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: _s(context, 17),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: _s(context, 6)),
                          Text(
                            'Favori dizilerine yeni bölüm eklendiğinde\nburada ve üst çan rozetinde görünür.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: _s(context, 13),
                              height: 1.35,
                            ),
                          ),
                          SizedBox(height: _s(context, 18)),
                          SizedBox(
                            width: _s(context, 210),
                            child: _primaryBtn(
                              context,
                              widget.checking
                                  ? 'Kontrol ediliyor'
                                  : 'Şimdi Kontrol Et',
                              Icons.refresh_rounded,
                              widget.onRefresh,
                              autofocus: true,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SizedBox(
                          width: _s(context, 276),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Diziler',
                                style: TextStyle(
                                  color: Colors.white60,
                                  fontSize: _s(context, 12.5),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              SizedBox(height: _s(context, 8)),
                              Expanded(
                                child: ListView.builder(
                                  itemCount: items.length,
                                  itemBuilder: (ctx, i) {
                                    final it = items[i];
                                    final active = i == _sel;
                                    return Padding(
                                      padding:
                                          EdgeInsets.only(bottom: _s(ctx, 8)),
                                      child: TvTile(
                                        bare: true,
                                        autofocus: i == 0,
                                        scale: 1.02,
                                        onFocus: () {
                                          if (_sel != i) {
                                            setState(() => _sel = i);
                                          }
                                        },
                                        onTap: () => widget.onWatch(it),
                                        builder: (c2, f) {
                                          final isAnt = p.id == 'antrasit';
                                          final hi = f || active;
                                          return AnimatedContainer(
                                            duration: const Duration(
                                                milliseconds: 140),
                                            padding: EdgeInsets.all(_s(c2, 7)),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              gradient: hi
                                                  ? LinearGradient(
                                                      begin: Alignment.topLeft,
                                                      end:
                                                          Alignment.bottomRight,
                                                      colors: <Color>[
                                                        Color.lerp(
                                                                p.hudA,
                                                                p.accentDeep,
                                                                f ? 0.42 : 0.22)!
                                                            .withAlpha(0xEE),
                                                        p.hudB.withAlpha(0xE8),
                                                      ],
                                                    )
                                                  : null,
                                              color: hi
                                                  ? null
                                                  : const Color(0x12FFFFFF),
                                              border: Border.all(
                                                color: f
                                                    ? p.ring
                                                    : (active
                                                        ? p.mark.withAlpha(0x88)
                                                        : Colors.white12),
                                                width: f ? 1.8 : 1.0,
                                              ),
                                              boxShadow: f
                                                  ? <BoxShadow>[
                                                      BoxShadow(
                                                        color: isAnt
                                                            ? p.mark
                                                                .withAlpha(0x45)
                                                            : p.accent
                                                                .withAlpha(0x66),
                                                        blurRadius: 12,
                                                      ),
                                                    ]
                                                  : null,
                                            ),
                                            child: Row(
                                              children: <Widget>[
                                                _poster(
                                                  c2,
                                                  it.posterUrl,
                                                  _s(c2, 38),
                                                  _s(c2, 54),
                                                  7,
                                                ),
                                                SizedBox(width: _s(c2, 10)),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment.start,
                                                    children: <Widget>[
                                                      Text(
                                                        it.epCode.isNotEmpty
                                                            ? '${it.title} • ${it.epCode}'
                                                            : it.title,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize:
                                                              _s(c2, 13.5),
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                      SizedBox(
                                                          height: _s(c2, 5)),
                                                      Container(
                                                        padding: EdgeInsets
                                                            .symmetric(
                                                          horizontal:
                                                              _s(c2, 7),
                                                          vertical: _s(c2, 2),
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: p.btn,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(8),
                                                        ),
                                                        child: Text(
                                                          '${it.newCount} Yeni',
                                                          style: TextStyle(
                                                            color: p.onBtn,
                                                            fontSize:
                                                                _s(c2, 10.5),
                                                            fontWeight:
                                                                FontWeight.w800,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: _s(context, 14)),
                        Container(width: 1, color: const Color(0x22FFFFFF)),
                        SizedBox(width: _s(context, 14)),
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(
                              children: <Widget>[
                                SizedBox(height: _s(context, 6)),
                                Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: const <BoxShadow>[
                                      BoxShadow(
                                        color: Color(0x70000000),
                                        blurRadius: 16,
                                        offset: Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: _poster(
                                    context,
                                    selected.posterUrl,
                                    _s(context, 104),
                                    _s(context, 150),
                                    12,
                                  ),
                                ),
                                SizedBox(height: _s(context, 12)),
                                Text(
                                  selected.title,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: _s(context, 16),
                                    fontWeight: FontWeight.w800,
                                    height: 1.15,
                                  ),
                                ),
                                SizedBox(height: _s(context, 6)),
                                Text(
                                  selected.epCode.isNotEmpty
                                      ? '${selected.epCode} • ${selected.epLabel}'
                                      : selected.epLabel,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: _s(context, 12.5),
                                    height: 1.25,
                                  ),
                                ),
                                SizedBox(height: _s(context, 4)),
                                Text(
                                  'Eklendi: ${selected.dateText}',
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: _s(context, 11.5),
                                  ),
                                ),
                                SizedBox(height: _s(context, 16)),
                                SizedBox(
                                  width: double.infinity,
                                  child: _primaryBtn(
                                    context,
                                    selected.episode != null
                                        ? 'Bölümü İzle'
                                        : 'Diziyi Aç',
                                    Icons.play_arrow_rounded,
                                    () => widget.onWatch(selected),
                                  ),
                                ),
                                SizedBox(height: _s(context, 10)),
                                SizedBox(
                                  width: double.infinity,
                                  child: _secondaryBtn(
                                    context,
                                    'Okundu Say',
                                    Icons.check_rounded,
                                    () => widget.onReadOne(selected.seriesId),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            SizedBox(height: _s(context, 10)),
            const Divider(height: 1, color: Color(0x26FFFFFF)),
            SizedBox(height: _s(context, 10)),
            Row(
              children: <Widget>[
                if (items.isNotEmpty)
                  _secondaryBtn(
                    context,
                    'Tümünü Okundu Say',
                    Icons.done_all_rounded,
                    widget.onReadAll,
                  )
                else
                  _secondaryBtn(
                    context,
                    'Kontrol Et',
                    Icons.refresh_rounded,
                    widget.onRefresh,
                  ),
                const Spacer(),
                _secondaryBtn(
                  context,
                  'Kapat',
                  Icons.close_rounded,
                  widget.onClose,
                  autofocus: items.isEmpty,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
