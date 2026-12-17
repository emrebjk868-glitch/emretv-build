#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
EmreTV - TV arayuzu yamasi (v2)
  * lib/tv_theme.dart : 3 tema (Obsidyen+Kirmizi, Gece Lacivert+Buz Mavisi, Antrasit+Beyaz)
                        + waveA / waveB dalga renkleri
  * Ust menu cubugu (mockup'taki gibi), yan menu kalkar
  * Asiri parlak odak durumlari (beyaz/turuncu) -> koyu cam + ince cerceve + ince 3px sol serit
  * Ayarlar > Temalar sekmesi + _tvChip / _tvBtn / TvFavOrder tema ve odak uyumu
  * _TvFull ve _TvBar koyu lacivert sabitleri (0x..0A0E17 / 0x..121826) temaya baglanir
  * _WaterPainter dalga renkleri (0x80D9304A / 0xFFB5142E) temaya baglanir
  * Antrasit+Beyaz icin yapisal vurgular (ilerleme cubugu/slider, dikey cizgiler, aktif nokta,
    canli TV yukleniyor carki) TvTheme.p.mark degerine baglanir
  * Cift odak cercevesi (TvLive._preview, TvSearch._tmdbGrid) -> bare: true
  * Mockup ince ayarlari: TvPoster yildiz ikonu, TvRow 'Tümünü Gör', TvHero 550ms & 360px
  * tv_embed / tv_embed_live varsayilan tutarsizligi duzeltmesi
  * _kept[tab] ??= _pageAt(tab) ve _focusTab 450ms gecikme iyilestirmesi

Kullanim (repo klasorunde):
    python3 emretv_tema_yamasi-v2.py --dry-run     # sadece kontrol, dosya yazmaz
    python3 emretv_tema_yamasi-v2.py               # uygular

Kritik kontrollerden herhangi biri basarisiz olursa HICBIR dosya degismez.
Mobil uygulamaya (lib/main.dart ve mobil ekranlar) dokunmaz.
"""
import glob
import os
import re
import sys

DRY = "--dry-run" in sys.argv
LIB = "lib"
errors = []
report = []
warnings = []


def fail(msg):
    errors.append(msg)


def warn(msg):
    warnings.append(msg)


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


# ----------------------------------------------------------------------------
# Dart tarayici: string/yorum disindaki tema simgelerini ve acik parantez
# yiginini bulur (const temizligi + blok esleme icin).
# ----------------------------------------------------------------------------
NAMES = {"_red", "_bg", "_glow", "_mark", "_soft", "_glass", "_tvBgDeco", "TvTheme"}


def scan(text):
    i, n = 0, len(text)
    br = []          # (char, pos)
    modes = ["code"]
    hits = []        # (pos, name, tuple(open positions))
    depth_err = 0
    while i < n:
        m = modes[-1]
        if m == "code":
            c = text[i]
            if text.startswith("//", i):
                j = text.find("\n", i)
                i = n if j < 0 else j
            elif text.startswith("/*", i):
                j = text.find("*/", i + 2)
                i = n if j < 0 else j + 2
            elif c in "'\"":
                raw = i > 0 and text[i - 1] == "r" and (
                    i < 2 or not (text[i - 2].isalnum() or text[i - 2] in "_$"))
                triple = text.startswith(c * 3, i)
                modes.append(("str", c, triple, raw))
                i += 3 if triple else 1
            elif c in "([{":
                br.append((c, i))
                i += 1
            elif c in ")]}":
                if c == "}" and br and br[-1][0] == "${":
                    br.pop()
                    modes.pop()
                elif br:
                    br.pop()
                else:
                    depth_err += 1
                i += 1
            elif c.isalpha() or c in "_$":
                j = i
                while j < n and (text[j].isalnum() or text[j] in "_$"):
                    j += 1
                word = text[i:j]
                prev = text[i - 1] if i > 0 else ""
                if word in NAMES and prev != ".":
                    hits.append((i, word, tuple(p for ch, p in br if ch != "${")))
                i = j
            else:
                i += 1
        else:
            _, q, triple, raw = m
            c = text[i]
            if c == "\\" and not raw:
                i += 2
            elif c == "$" and not raw and text.startswith("${", i):
                br.append(("${", i))
                modes.append("code")
                i += 2
            elif triple:
                if text.startswith(q * 3, i):
                    modes.pop()
                    i += 3
                else:
                    i += 1
            else:
                if c == q:
                    modes.pop()
                i += 1
    return hits, len(br) + depth_err, len(modes) - 1


def balance(text):
    """Dengesizlik olcusu: kalan acik parantez + kapanmamis string."""
    _, b, s = scan(text)
    return (b, s)


def find_matching_delim(text, open_pos, open_ch, close_ch):
    """Yorum/string farkindalikli eslesen kapanis parantez/kume indeksini dondurur."""
    i, n = open_pos, len(text)
    depth = 0
    modes = ["code"]
    while i < n:
        m = modes[-1]
        if m == "code":
            c = text[i]
            if text.startswith("//", i):
                j = text.find("\n", i)
                i = n if j < 0 else j
            elif text.startswith("/*", i):
                j = text.find("*/", i + 2)
                i = n if j < 0 else j + 2
            elif c in "'\"":
                raw = i > 0 and text[i - 1] == "r" and (
                    i < 2 or not (text[i - 2].isalnum() or text[i - 2] in "_$"))
                triple = text.startswith(c * 3, i)
                modes.append(("str", c, triple, raw))
                i += 3 if triple else 1
            elif c == open_ch:
                depth += 1
                i += 1
            elif c == close_ch:
                depth -= 1
                if depth == 0:
                    return i
                i += 1
            else:
                i += 1
        elif m[0] == "interp":
            c = text[i]
            if text.startswith("//", i):
                j = text.find("\n", i)
                i = n if j < 0 else j
            elif text.startswith("/*", i):
                j = text.find("*/", i + 2)
                i = n if j < 0 else j + 2
            elif c in "'\"":
                raw = i > 0 and text[i - 1] == "r" and (
                    i < 2 or not (text[i - 2].isalnum() or text[i - 2] in "_$"))
                triple = text.startswith(c * 3, i)
                modes.append(("str", c, triple, raw))
                i += 3 if triple else 1
            elif c == "{":
                modes[-1] = ("interp", m[1] + 1)
                i += 1
            elif c == "}":
                if m[1] == 0:
                    modes.pop()
                else:
                    modes[-1] = ("interp", m[1] - 1)
                i += 1
            else:
                i += 1
        else:
            _, q, triple, raw = m
            c = text[i]
            if c == "\\" and not raw:
                i += 2
            elif c == "$" and not raw and text.startswith("${", i):
                modes.append(("interp", 0))
                i += 2
            elif triple:
                if text.startswith(q * 3, i):
                    modes.pop()
                    i += 3
                else:
                    i += 1
            else:
                if c == q:
                    modes.pop()
                i += 1
    return -1


def find_class_spans(text, class_names):
    """Belirtilen siniflarin (ve opsiyonel State alt siniflarinin) (start, end, name) araliklarini dondurur."""
    spans = []
    for cname in class_names:
        rx = re.compile(r"\bclass\s+(" + re.escape(cname) + r")\b[^{]*\{")
        for m in rx.finditer(text):
            brace = m.end() - 1
            end = find_matching_delim(text, brace, "{", "}")
            if end > brace:
                spans.append((m.start(), end + 1, m.group(1)))
    spans.sort()
    # Ic ice veya ust uste aralik kalmamasi icin birlestir
    merged = []
    for s, e, nm in spans:
        if merged and s < merged[-1][1]:
            ps, pe, pnm = merged[-1]
            merged[-1] = (ps, max(pe, e), pnm + "+" + nm)
        else:
            merged.append((s, e, nm))
    return merged


def apply_in_spans(text, class_names, fn):
    """fn(chunk, label) -> (new_chunk, changed_count) fonksiyonunu sadece belirtilen sinif govdelerinde calistirir."""
    spans = find_class_spans(text, class_names)
    if not spans:
        return text, 0, False
    out = []
    last = 0
    total = 0
    for s, e, nm in spans:
        out.append(text[last:s])
        chunk, cnt = fn(text[s:e], nm)
        out.append(chunk)
        total += cnt
        last = e
    out.append(text[last:])
    return "".join(out), total, True


def iter_widget_calls(chunk, widget_name):
    """chunk icindeki widget_name(...) cagrilarinin (start, open_paren, close_paren) uclulerini verir."""
    rx = re.compile(r"(?<![A-Za-z0-9_])" + re.escape(widget_name) + r"\s*\(")
    pos = 0
    out = []
    while True:
        m = rx.search(chunk, pos)
        if not m:
            break
        op = m.end() - 1
        cl = find_matching_delim(chunk, op, "(", ")")
        if cl < 0:
            break
        out.append((m.start(), op, cl))
        pos = m.end()
    return out


def find_method_span(text, method_sig_regex):
    """Dart metot/fonksiyon imzasindan ({...} veya => ...;) govde araligini bulur."""
    m = re.search(method_sig_regex, text)
    if not m:
        return None
    i = m.end()
    n = len(text)
    while i < n and text[i] in " \t\r\n":
        i += 1
    if i < n and text[i] == "{":
        end = find_matching_delim(text, i, "{", "}")
        if end > i:
            return (m.start(), end + 1)
    elif text.startswith("=>", i):
        # => ifadesi ilk ust-seviye ';' karakterine kadar
        j = i + 2
        depth = 0
        modes = ["code"]
        while j < n:
            md = modes[-1]
            c = text[j]
            if md == "code":
                if text.startswith("//", j):
                    k = text.find("\n", j)
                    j = n if k < 0 else k
                elif text.startswith("/*", j):
                    k = text.find("*/", j + 2)
                    j = n if k < 0 else k + 2
                elif c in "'\"":
                    raw = j > 0 and text[j - 1] == "r" and (
                        j < 2 or not (text[j - 2].isalnum() or text[j - 2] in "_$"))
                    triple = text.startswith(c * 3, j)
                    modes.append(("str", c, triple, raw))
                    j += 3 if triple else 1
                elif c in "([{":
                    depth += 1
                    j += 1
                elif c in ")]}":
                    depth -= 1
                    j += 1
                elif c == ";" and depth == 0:
                    return (m.start(), j + 1)
                else:
                    j += 1
            else:
                _, q, triple, raw = md
                if c == "\\" and not raw:
                    j += 2
                elif triple and text.startswith(q * 3, j):
                    modes.pop()
                    j += 3
                elif not triple and c == q:
                    modes.pop()
                    j += 1
                else:
                    j += 1
    return None


CONST_PAREN = re.compile(
    r"\bconst\s+(?:[A-Za-z_]\w*\.)*[A-Za-z_]\w*(?:<[^<>()]*>)?\s*$")
CONST_LIST = re.compile(r"\bconst\s*(?:<[^()]*?>)?\s*$")


def strip_consts(text, path):
    hits, _, _ = scan(text)
    dels = set()
    manual = []
    for pos, name, stack in hits:
        for o in stack:
            ch = text[o]
            seg = text[max(0, o - 140):o]
            m = (CONST_PAREN if ch == "(" else CONST_LIST).search(seg)
            if m:
                start = max(0, o - 140) + m.start()
                kw = text.index("const", start)
                end = kw + 5
                while end < len(text) and text[end] in " \t\r\n":
                    end += 1
                dels.add((kw, end))
        # const bildirimi (ornek: const x = _red;)
        k = max(text.rfind(";", 0, pos), text.rfind("{", 0, pos), text.rfind("}", 0, pos))
        seg = text[k + 1:pos]
        if not stack or all(text[o] == "{" for o in stack[-1:]):
            if re.search(r"\bconst\b[^;(){}\[\]]*=", seg):
                manual.append((path, text.count("\n", 0, pos) + 1,
                               "const bildirimi tema rengi iceriyor"))
    for line_no in manual:
        fail("%s:%s %s" % line_no)
    n = 0
    for kw, end in sorted(dels, reverse=True):
        text = text[:kw] + text[end:]
        n += 1
    return text, n


# ----------------------------------------------------------------------------
# Yardimcilar
# ----------------------------------------------------------------------------
def fx(s):
    """Bosluk/satir sonu farkina toleransli regex."""
    return re.escape(s).replace("\\ ", r"\s*")


def sub_once(text, pattern, repl, label, regex=True, count=1):
    if regex:
        found = re.findall(pattern, text, flags=re.S)
        if len(found) != count:
            fail("[%s] %d kez bulundu (beklenen %d)" % (label, len(found), count))
            return text
        return re.sub(pattern, lambda m: repl, text, flags=re.S)
    c = text.count(pattern)
    if c != count:
        fail("[%s] %d kez bulundu (beklenen %d)" % (label, c, count))
        return text
    return text.replace(pattern, repl)


def replace_accent_with_mark_in_call(chunk, widget_names, label):
    """Belirtilen widget cagrilarinin argumanlari icinde accent/_red yerine mark/_mark yazar."""
    ranges = []
    for wn in widget_names:
        for _, op, cl in iter_widget_calls(chunk, wn):
            ranges.append((op, cl + 1))
    if not ranges:
        return chunk, 0
    ranges.sort()
    # ic ice araliklari birlestir
    merged = []
    for s, e in ranges:
        if merged and s <= merged[-1][1]:
            merged[-1] = (merged[-1][0], max(merged[-1][1], e))
        else:
            merged.append((s, e))
    out = []
    last = 0
    count = 0
    rx = re.compile(r"\bTvTheme\.p\.accent\b|\b_red\b")
    for s, e in merged:
        out.append(chunk[last:s])
        sub = chunk[s:e]

        def repl(m):
            return "TvTheme.p.mark" if m.group(0) == "TvTheme.p.accent" else "_mark"

        sub2, k = rx.subn(repl, sub)
        count += k
        out.append(sub2)
        last = e
    out.append(chunk[last:])
    return "".join(out), count


def replace_narrow_bar_accent(chunk, label):
    """width: 2..6 (veya _s(..., 2..6)) iceren Container seritlerinde accent/_red -> mark/_mark."""
    ranges = []
    w_rx = re.compile(r"\bwidth\s*:\s*(?:_s\([^,]+,\s*([2-6](?:\.\d+)?)\s*\)|([2-6](?:\.\d+)?))\b")
    for _, op, cl in iter_widget_calls(chunk, "Container"):
        body = chunk[op:cl + 1]
        # Sadece icinde baska Container/Row/Column/Stack olmayan yaprak seritler
        if w_rx.search(body) and not re.search(r"\bchild\s*:\s*(?:Row|Column|Stack|ListView|GridView|Expanded|Wrap|Container)\b", body):
            ranges.append((op, cl + 1))
    if not ranges:
        return chunk, 0
    ranges.sort()
    out = []
    last = 0
    count = 0
    rx = re.compile(r"\bTvTheme\.p\.accent\b|\b_red\b")
    for s, e in ranges:
        out.append(chunk[last:s])
        sub = chunk[s:e]
        # Eger bir yukseklik varsa (genelde 12..90) veya infinity/BorderRadius ise serittir
        if re.search(r"\b(?:color|colors|gradient|borderRadius)\b", sub):
            sub2, k = rx.subn(lambda m: "TvTheme.p.mark" if m.group(0) == "TvTheme.p.accent" else "_mark", sub)
            count += k
            out.append(sub2)
        else:
            out.append(sub)
        last = e
    out.append(chunk[last:])
    return "".join(out), count


def replace_left_border_accent(chunk, label):
    """Border(left: BorderSide(...)) icinde accent/_red -> mark/_mark (ic ice parantez destekli)."""
    rx = re.compile(r"Border\s*\(\s*left\s*:\s*BorderSide\s*\(")
    tok_rx = re.compile(r"\bTvTheme\.p\.accent\b|\b_red\b")
    count = 0
    pos = 0
    out = []
    while True:
        m = rx.search(chunk, pos)
        if not m:
            out.append(chunk[pos:])
            break
        op = m.end() - 1
        cl = find_matching_delim(chunk, op, "(", ")")
        if cl < 0:
            out.append(chunk[pos:])
            break
        out.append(chunk[pos:op])
        sub = chunk[op:cl + 1]
        sub2, k = tok_rx.subn(
            lambda t: "TvTheme.p.mark" if t.group(0) == "TvTheme.p.accent" else "_mark", sub)
        count += k
        out.append(sub2)
        pos = cl + 1
    return "".join(out), count


# ----------------------------------------------------------------------------
# lib/tv_theme.dart
# ----------------------------------------------------------------------------
THEME_DART = r"""// EmreTV - TV tema sistemi (3 tema). Secim 'tv_theme' anahtariyla saklanir.
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TvPalette {
  final String id, name, desc;
  final Color bg, bgTop, bgMid, bgEnd, surface;
  final Color accent, accentDeep, mark, ring, soft, glass;
  final Color hudA, hudB, snack;
  final Color btn, onBtn, btnRing;
  final Color waveA, waveB;
  const TvPalette({
    required this.id,
    required this.name,
    required this.desc,
    required this.bg,
    required this.bgTop,
    required this.bgMid,
    required this.bgEnd,
    required this.surface,
    required this.accent,
    required this.accentDeep,
    required this.mark,
    required this.ring,
    required this.soft,
    required this.glass,
    required this.hudA,
    required this.hudB,
    required this.snack,
    required this.btn,
    required this.onBtn,
    required this.btnRing,
    required this.waveA,
    required this.waveB,
  });
}

class TvTheme {
  TvTheme._();

  // 1) Obsidyen + Kirmizi (varsayilan, eski gorunume en yakin)
  static const obsidian = TvPalette(
    id: 'obsidyen',
    name: 'Obsidyen + Kırmızı',
    desc: 'Koyu sinematik ton, kırmızı vurgu',
    bg: Color(0xFF0C0708),
    bgTop: Color(0xFF2B0A10),
    bgMid: Color(0xFF0F0A0C),
    bgEnd: Color(0xFF050506),
    surface: Color(0xFF1B0A10),
    accent: Color(0xFFE53935),
    accentDeep: Color(0xFFB71C1C),
    mark: Color(0xFFE53935),
    ring: Color(0xFFFF6B5E),
    soft: Color(0xFFFF6B6B),
    glass: Color(0xFF2B2127),
    hudA: Color(0xE0140609),
    hudB: Color(0xE0260A10),
    snack: Color(0xF01B0A10),
    btn: Color(0xFFE53935),
    onBtn: Color(0xFFFFFFFF),
    btnRing: Color(0xFFFFFFFF),
    waveA: Color(0x80D9304A),
    waveB: Color(0xFFB5142E),
  );

  // 2) Gece Lacivert + Buz Mavisi
  static const navy = TvPalette(
    id: 'lacivert',
    name: 'Gece Laciverti + Buz Mavisi',
    desc: 'Sakin ve ferah, buz mavisi vurgu',
    bg: Color(0xFF060B16),
    bgTop: Color(0xFF10244A),
    bgMid: Color(0xFF0A1428),
    bgEnd: Color(0xFF040711),
    surface: Color(0xFF0D1830),
    accent: Color(0xFF2B8FE0),
    accentDeep: Color(0xFF14477A),
    mark: Color(0xFF4FC3F7),
    ring: Color(0xFF7DD3FC),
    soft: Color(0xFF7DD3FC),
    glass: Color(0xFF1B3358),
    hudA: Color(0xE00A1426),
    hudB: Color(0xE0102244),
    snack: Color(0xF00D1830),
    btn: Color(0xFF2B8FE0),
    onBtn: Color(0xFFFFFFFF),
    btnRing: Color(0xFFFFFFFF),
    waveA: Color(0x8038BDF8),
    waveB: Color(0xFF0C4A6E),
  );

  // 3) Koyu Antrasit + Sade Beyaz
  static const anthracite = TvPalette(
    id: 'antrasit',
    name: 'Koyu Antrasit + Sade Beyaz',
    desc: 'Nötr duruş, beyaz çerçeveli odak',
    bg: Color(0xFF0E0F11),
    bgTop: Color(0xFF23252B),
    bgMid: Color(0xFF121316),
    bgEnd: Color(0xFF08090A),
    surface: Color(0xFF18191D),
    accent: Color(0xFF4A4E59),
    accentDeep: Color(0xFF2E3138),
    mark: Color(0xFFFFFFFF),
    ring: Color(0xFFFFFFFF),
    soft: Color(0xFFD1D5DB),
    glass: Color(0xFF2C2F36),
    hudA: Color(0xE0121316),
    hudB: Color(0xE01E2025),
    snack: Color(0xF018191D),
    btn: Color(0xFFFFFFFF),
    onBtn: Color(0xFF111111),
    btnRing: Color(0xFF8A8F99),
    waveA: Color(0x59FFFFFF),
    waveB: Color(0xFF3F444E),
  );

  static const List<TvPalette> all = [obsidian, navy, anthracite];

  static TvPalette p = obsidian;
  static SharedPreferences? _prefs;

  static String get id => p.id;

  static BoxDecoration get bgDeco => BoxDecoration(
      gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.bgTop, p.bgMid, p.bgEnd],
          stops: const [0.0, 0.5, 1.0]));

  static void load(SharedPreferences prefs) {
    _prefs = prefs;
    final s = prefs.getString('tv_theme');
    for (final t in all) {
      if (t.id == s) p = t;
    }
  }

  static Future<void> set(String id) async {
    for (final t in all) {
      if (t.id == id) p = t;
    }
    rebuildAll();
    try {
      await _prefs?.setString('tv_theme', p.id);
    } catch (_) {}
  }

  // Tum ekranlari (acik olanlar dahil) yeni renklerle yeniden cizer.
  static void rebuildAll() {
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }
}
"""

# ----------------------------------------------------------------------------
# Ust menu (yan menunun yerine)
# ----------------------------------------------------------------------------
NAV_DART = r"""  static const _order = [0, 2, 3, 4, 1, 5, 6, 7];

  Widget _logo(BuildContext context) => Image.asset('assets/logo.png',
      height: _s(context, 30),
      errorBuilder: (_, __, ___) => const SizedBox());

  Widget _brand(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        _logo(context),
        SizedBox(width: _s(context, 10)),
        Text('Emre',
            style: TextStyle(
                color: Colors.white,
                fontSize: _s(context, 23),
                fontWeight: FontWeight.w800)),
        Text('TV',
            style: TextStyle(
                color: _soft,
                fontSize: _s(context, 23),
                fontWeight: FontWeight.w800)),
      ]);

  Widget _navItem(BuildContext context, int i) {
    final label = (i == 6 || i == 7) ? null : _names[i];
    return Padding(
        padding: EdgeInsets.only(right: _s(context, 4)),
        child: TvTile(
            bare: true,
            scale: 1.04,
            onTap: () {
              _tabT?.cancel();
              setState(() => tab = i);
            },
            onFocus: () => _focusTab(i),
            builder: (c, f) {
              final on = tab == i;
              final fg = (on || f) ? Colors.white : const Color(0xB3FFFFFF);
              return Container(
                  padding: EdgeInsets.symmetric(
                      horizontal: _s(c, 13), vertical: _s(c, 6)),
                  decoration: BoxDecoration(
                      color: f ? _glass : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: f ? _glow.withAlpha(0xA6) : Colors.transparent,
                          width: 1.5)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      if (label == null || i == 5)
                        Icon(_icons[i], size: _s(c, 20), color: fg),
                      if (label != null && i == 5) SizedBox(width: _s(c, 6)),
                      if (label != null)
                        Text(label,
                            style: TextStyle(
                                color: fg,
                                fontSize: _s(c, 16),
                                fontWeight:
                                    on ? FontWeight.w700 : FontWeight.w400)),
                    ]),
                    SizedBox(height: _s(c, 3)),
                    AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        height: 3,
                        width: on ? _s(c, 30) : 0,
                        decoration: BoxDecoration(
                            color: _mark,
                            borderRadius: BorderRadius.circular(2))),
                  ]));
            }));
  }

  Widget _topBar(BuildContext context) => Container(
      margin: EdgeInsets.fromLTRB(
          _s(context, 28), _s(context, 10), _s(context, 28), 0),
      padding: EdgeInsets.symmetric(
          horizontal: _s(context, 20), vertical: _s(context, 4)),
      decoration: BoxDecoration(
          color: TvTheme.p.surface.withAlpha(0xE0),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white12)),
      child: Row(children: [
        _brand(context),
        SizedBox(width: _s(context, 26)),
        for (final i in _order) _navItem(context, i),
        const Spacer(),
        const _TvClock(compact: true),
        SizedBox(width: _s(context, 12)),
        Icon(Icons.wifi_rounded, size: _s(context, 20), color: Colors.white70),
      ]));

  @override
  Widget build(BuildContext context) {
    final pages = RepaintBoundary(child: FocusTraversalGroup(child: _pages()));
    return Scaffold(
        backgroundColor: _bg,
        body: Container(
            decoration: _tvBgDeco,
            child: Column(children: [
              _topBar(context),
              Expanded(child: pages),
            ])));
  }
"""

HERO_BUTTON = r"""Widget _button(String label, IconData icon, bool primary,
          VoidCallback onTap) =>
      TvTile(
          bare: true,
          scale: 1.05,
          onTap: onTap,
          onFocus: _showTop,
          builder: (c, f) {
            final p = TvTheme.p;
            final fg = primary ? p.onBtn : Colors.white;
            return AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: EdgeInsets.symmetric(
                    horizontal: _s(c, 24), vertical: _s(c, 11)),
                decoration: BoxDecoration(
                    color: primary
                        ? p.btn
                        : p.glass.withAlpha(f ? 0xF2 : 0xB8),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                        color: f
                            ? (primary ? p.btnRing : p.ring)
                            : (primary ? Colors.transparent : Colors.white24),
                        width: f ? 2.2 : 1.2),
                    boxShadow: (f && primary)
                        ? [BoxShadow(color: p.ring.withAlpha(0x47), blurRadius: 12)]
                        : null),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: _s(c, 20), color: fg),
                  SizedBox(width: _s(c, 8)),
                  Text(label,
                      style: TextStyle(
                          color: fg,
                          fontSize: _s(c, 15),
                          fontWeight: FontWeight.w700)),
                ]));
          });

"""

TV_CHIP_DART = r"""Widget _tvChip(BuildContext c, String name, VoidCallback onTap,
    {bool on = false, bool dim = false, IconData? icon}) {
  return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: TvTile(
          bare: true,
          scale: 1.06,
          onTap: onTap,
          builder: (c, f) {
            final p = TvTheme.p;
            final fg = f
                ? Colors.white
                : on
                    ? p.onBtn
                    : dim
                        ? Colors.white38
                        : Colors.white;
            final ic = f
                ? Colors.white
                : on
                    ? p.onBtn
                    : Colors.white70;
            return Container(
                padding: EdgeInsets.symmetric(
                    horizontal: _s(c, 18), vertical: _s(c, 8)),
                decoration: BoxDecoration(
                    color: f
                        ? _glass
                        : on
                            ? p.btn
                            : const Color(0x14FFFFFF),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                        color: f
                            ? _glow
                            : on
                                ? p.btnRing.withAlpha(0x59)
                                : Colors.white12,
                        width: f ? 2 : 1)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null) ...[
                    Icon(icon, size: _s(c, 18), color: ic),
                    const SizedBox(width: 6),
                  ],
                  Text(name,
                      style: TextStyle(
                          color: fg,
                          fontSize: _s(c, 15),
                          fontWeight: on ? FontWeight.w700 : FontWeight.w400)),
                ]));
          }));
}"""

TV_BTN_DART = r"""Widget _tvBtn(BuildContext c, String label, IconData icon, VoidCallback onTap,
    {bool danger = false}) {
  return TvTile(
      bare: true,
      scale: 1.04,
      onTap: onTap,
      builder: (c, f) {
        final p = TvTheme.p;
        return Container(
            padding: EdgeInsets.symmetric(
                horizontal: _s(c, 20), vertical: _s(c, 12)),
            decoration: BoxDecoration(
                color: f
                    ? _glass
                    : danger
                        ? p.accent.withAlpha(0x55)
                        : const Color(0x14FFFFFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: f ? _glow : Colors.white12,
                    width: f ? 2 : 1)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon,
                  size: _s(c, 22), color: f ? Colors.white : Colors.white70),
              const SizedBox(width: 10),
              Text(label,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: _s(c, 16),
                      fontWeight: FontWeight.w600)),
            ]));
      });
}"""

SETTINGS_PANEL = r"""  Widget _themeCard(BuildContext c, TvPalette p) {
    final on = TvTheme.id == p.id;
    return TvTile(
        bare: true,
        scale: 1.04,
        onTap: () async {
          await TvTheme.set(p.id);
          if (mounted) setState(() {});
        },
        builder: (c, f) => Container(
            width: _s(c, 270),
            padding: EdgeInsets.all(_s(c, 14)),
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [p.bgTop, p.bg]),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: f ? p.ring : (on ? p.mark : Colors.white24),
                    width: f ? 2.5 : (on ? 2 : 1)),
                boxShadow: f
                    ? [BoxShadow(color: p.ring.withAlpha(0x3D), blurRadius: 12)]
                    : null),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                    width: _s(c, 22),
                    height: _s(c, 22),
                    decoration:
                        BoxDecoration(color: p.btn, shape: BoxShape.circle)),
                SizedBox(width: _s(c, 6)),
                Container(
                    width: _s(c, 22),
                    height: _s(c, 22),
                    decoration:
                        BoxDecoration(color: p.mark, shape: BoxShape.circle)),
                SizedBox(width: _s(c, 6)),
                Container(
                    width: _s(c, 22),
                    height: _s(c, 22),
                    decoration:
                        BoxDecoration(color: p.glass, shape: BoxShape.circle)),
                const Spacer(),
                if (on)
                  Icon(Icons.check_circle_rounded,
                      size: _s(c, 22), color: p.mark),
              ]),
              SizedBox(height: _s(c, 12)),
              Text(p.name,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: _s(c, 17),
                      fontWeight: FontWeight.w800)),
              SizedBox(height: _s(c, 4)),
              Text(p.desc,
                  style: TextStyle(color: Colors.white60, fontSize: _s(c, 12.5))),
            ])));
  }

  Widget _themePanel(BuildContext c) => Wrap(spacing: 16, runSpacing: 16, children: [
        for (final p in TvTheme.all) _themeCard(c, p),
      ]);

  int _sec = 0;

"""


# ----------------------------------------------------------------------------
# Opsiyonel/hedefli iyilestirmeler (dosya yapisina bagli, guvenli raporlu)
# ----------------------------------------------------------------------------
def patch_bare_tvtile_in_method(text, method_sig_regex, label):
    span = find_method_span(text, method_sig_regex)
    if not span:
        warn("%s: metot bulunamadi (elle kontrol gerekebilir)" % label)
        return text
    s, e = span
    chunk = text[s:e]
    changed = 0
    calls = iter_widget_calls(chunk, "TvTile")
    # sondan basa duzenle ki indeksler kaymasin
    for _, op, cl in reversed(calls):
        body = chunk[op + 1:cl]
        if "Border.all(" in body:
            new_body = body
            if not re.search(r"\bbare\s*:", new_body):
                new_body = "bare: true, " + new_body
            elif re.search(r"\bbare\s*:\s*false\b", new_body):
                new_body = re.sub(r"\bbare\s*:\s*false\b", "bare: true", new_body, count=1)
            # Cok kalin odak cercevesini 3 -> 2 incelt (ic ice parantez destekli)
            b_parts = []
            b_pos = 0
            for bm in re.finditer(r"Border\.all\s*\(", new_body):
                if bm.start() < b_pos:
                    continue
                bop = bm.end() - 1
                bcl = find_matching_delim(new_body, bop, "(", ")")
                if bcl < 0:
                    continue
                b_parts.append(new_body[b_pos:bop])
                bsub = new_body[bop:bcl + 1]
                bsub = re.sub(r"(\bwidth\s*:\s*(?:f\s*\?\s*)?)3(?:\.0)?\b", r"\g<1>2", bsub)
                b_parts.append(bsub)
                b_pos = bcl + 1
            if b_parts:
                b_parts.append(new_body[b_pos:])
                new_body = "".join(b_parts)
            if new_body != body:
                chunk = chunk[:op + 1] + new_body + chunk[cl:]
                changed += 1
    if changed:
        report.append("%s: %d TvTile cift cerceve duzeltildi (bare: true)" % (label, changed))
        return text[:s] + chunk + text[e:]
    warn("%s: Border.all iceren TvTile bulunamadi" % label)
    return text


def patch_tv_row_extras(text):
    stats = {"bar": 0, "btn": None}

    def fn(chunk, nm):
        cnt = 0
        chunk, k = replace_narrow_bar_accent(chunk, nm + " dikey serit")
        cnt += k
        chunk, k2 = replace_left_border_accent(chunk, nm + " sol border")
        cnt += k2
        stats["bar"] += k + k2
        if stats["btn"] is None:
            m = re.search(r"'Tümü'(?!\w)", chunk)
            if m:
                ctx = chunk[max(0, m.start() - 120):min(len(chunk), m.end() + 260)]
                has_icon = bool(re.search(r"chevron_right|arrow_forward|navigate_next", ctx))
                repl = "'Tümünü Gör'" if has_icon else "'Tümünü Gör ›'"
                chunk = chunk[:m.start()] + repl + chunk[m.end():]
                cnt += 1
                stats["btn"] = repl
        return chunk, cnt

    text, _, ok = apply_in_spans(text, ["TvRow", "_TvRowState"], fn)
    if not ok:
        warn("main_tv: TvRow sinifi bulunamadi")
        return text
    if stats["btn"]:
        report.append("main_tv (TvRow): 'Tümü' -> %s" % stats["btn"])
    else:
        warn("main_tv (TvRow): 'Tümü' dugmesi bulunamadi")
    if stats["bar"]:
        report.append("main_tv (TvRow): %d dikey serit _mark'a baglandi" % stats["bar"])
    else:
        warn("main_tv (TvRow): dikey serit rengi bulunamadi")
    return text


def patch_tv_hero_extras(text):
    stats = {"sw": 0, "h": 0, "dot": 0}

    def fn(chunk, nm):
        cnt = 0
        if stats["sw"] == 0:
            new_chunk, k = re.subn(
                r"(AnimatedSwitcher\s*\([^)]*?duration\s*:\s*(?:const\s+)?Duration\s*\(\s*milliseconds\s*:\s*)300(\s*\))",
                r"\g<1>550\g<2>", chunk, count=1, flags=re.S)
            if k:
                chunk = new_chunk
                cnt += k
                stats["sw"] += k

        if stats["h"] == 0:
            new_chunk, k = re.subn(
                r"(\bheight\s*:\s*(?:_s\s*\([^,]+,\s*430\s*\)|430(?:\.0)?))(?![0-9])",
                lambda m: re.sub(r"430(?:\.0)?", "360", m.group(1)),
                chunk, count=1)
            if k:
                chunk = new_chunk
                cnt += k
                stats["h"] += k

        dot_cnt = 0
        for _, op, cl in reversed(iter_widget_calls(chunk, "AnimatedContainer")):
            body = chunk[op + 1:cl]
            if ("_red" in body or "TvTheme.p.accent" in body) and re.search(r"\bwidth\s*:", body) and "borderRadius" in body:
                new_body = re.sub(r"\bTvTheme\.p\.accent\b", "TvTheme.p.mark", body)
                new_body = re.sub(r"\b_red\b", "_mark", new_body)
                if new_body != body:
                    chunk = chunk[:op + 1] + new_body + chunk[cl:]
                    dot_cnt += 1
        if dot_cnt == 0 and stats["dot"] == 0:
            for _, op, cl in reversed(iter_widget_calls(chunk, "Container")):
                body = chunk[op + 1:cl]
                if (("_red" in body or "TvTheme.p.accent" in body)
                        and re.search(r"\bheight\s*:\s*(?:_s\([^,]+,\s*)?[4-8](?:\.\d+)?\b", body)
                        and ("borderRadius" in body or "BoxShape.circle" in body)):
                    new_body = re.sub(r"\bTvTheme\.p\.accent\b", "TvTheme.p.mark", body)
                    new_body = re.sub(r"\b_red\b", "_mark", new_body)
                    if new_body != body:
                        chunk = chunk[:op + 1] + new_body + chunk[cl:]
                        dot_cnt += 1
        stats["dot"] += dot_cnt
        cnt += dot_cnt
        return chunk, cnt

    text, _, ok = apply_in_spans(text, ["TvHero", "_TvHeroState"], fn)
    if not ok:
        warn("main_tv: TvHero sinifi bulunamadi")
        return text
    if stats["sw"]:
        report.append("main_tv (TvHero): AnimatedSwitcher 300ms -> 550ms")
    else:
        warn("main_tv (TvHero): 300ms AnimatedSwitcher bulunamadi")
    if stats["h"]:
        report.append("main_tv (TvHero): yukseklik 430 -> 360")
    else:
        warn("main_tv (TvHero): 430 yuksekligi bulunamadi")
    if stats["dot"]:
        report.append("main_tv (TvHero): %d aktif sayfa noktasi _mark'a baglandi" % stats["dot"])
    else:
        warn("main_tv (TvHero): aktif sayfa noktasi bulunamadi")
    return text


def patch_tv_poster_star(text):
    stats = {"done": False, "exists": False}

    def fn(chunk, nm):
        if "Icons.star" in chunk:
            stats["exists"] = True
            return chunk, 0
        if stats["done"]:
            return chunk, 0
        mb = re.search(r"\bbuild\s*\(\s*BuildContext\s+([A-Za-z_]\w*)\s*\)", chunk)
        ctx_name = mb.group(1) if mb else "context"
        for st, op, cl in reversed(iter_widget_calls(chunk, "Text")):
            body = chunk[op + 1:cl]
            if re.search(r"(?:rating|score|vote|puan|imdb|\brt\b)", body, flags=re.I) and "maxLines" not in body:
                prev = chunk[max(0, st - 120):st]
                if re.search(r"Row\s*\([^)]*children\s*:\s*\[\s*$", prev, flags=re.S):
                    continue
                orig_text = chunk[st:cl + 1]
                star_size = "_s(%s, 12)" % ctx_name if "_s(" in chunk else "12"
                wrapped = (
                    "Row(mainAxisSize: MainAxisSize.min, children: ["
                    "Icon(Icons.star_rounded, size: %s, color: const Color(0xFFFFC107)), "
                    "const SizedBox(width: 3), %s])" % (star_size, orig_text)
                )
                chunk = chunk[:st] + wrapped + chunk[cl + 1:]
                stats["done"] = True
                return chunk, 1
        return chunk, 0

    text, _, ok = apply_in_spans(text, ["TvPoster", "_TvPosterState"], fn)
    if not ok:
        warn("main_tv: TvPoster sinifi bulunamadi")
        return text
    if stats["exists"]:
        report.append("main_tv (TvPoster): yildiz ikonu zaten mevcut")
    elif stats["done"]:
        report.append("main_tv (TvPoster): puan rozetine altin yildiz ikonu eklendi")
    else:
        warn("main_tv (TvPoster): puan rozeti Text(...) kalibi net eslesmedi")
    return text


def patch_tv_home_nav_behavior(text):
    # _kept[tab] = _pageAt(tab); -> _kept[tab] ??= _pageAt(tab);
    new_text, k = re.subn(r"_kept\[tab\]\s*=\s*_pageAt\(tab\)\s*;",
                          "_kept[tab] ??= _pageAt(tab);", text)
    if k:
        text = new_text
        report.append("main_tv: _kept[tab] ??= _pageAt(tab) (gereksiz sekme yenileme onlendi)")
    else:
        warn("main_tv: _kept[tab] = _pageAt(tab); satiri bulunamadi")

    # _focusTab icindeki 220ms gecikmeyi 450ms yap (ust menuden gecerken Canli TV acilmasin)
    span = find_method_span(text, r"void\s+_focusTab\s*\([^)]*\)")
    if span:
        s, e = span
        chunk = text[s:e]
        chunk2, k2 = re.subn(r"(Duration\s*\(\s*milliseconds\s*:\s*)220(\s*\))",
                             r"\g<1>450\g<2>", chunk, count=1)
        if k2:
            text = text[:s] + chunk2 + text[e:]
            report.append("main_tv (_focusTab): odak gecikmesi 220ms -> 450ms")
        else:
            warn("main_tv (_focusTab): 220ms gecikme bulunamadi")
    else:
        warn("main_tv: _focusTab metodu bulunamadi")
    return text


def patch_tv_embed_defaults(extra_text, other_texts):
    for key in ("tv_embed", "tv_embed_live"):
        rx_reader = re.compile(r"getBool\(\s*'" + re.escape(key) + r"'\s*\)\s*\?\?\s*(true|false)")
        reader_defs = []
        for pth, content in other_texts.items():
            reader_defs.extend(rx_reader.findall(content))
        if reader_defs:
            # En cok kullanilan okuyucu varsayilani (tv_live.dart:39 'true' doner)
            target = "true" if reader_defs.count("true") >= reader_defs.count("false") else "false"
        else:
            # Okuyucu bulunamadiysa tiklama (toggle) varsayilaniyla esle
            m_tog = re.search(
                r"!\(\s*(?:Store\.prefs\.)?getBool\(\s*'" + re.escape(key) + r"'\s*\)\s*\?\?\s*(true|false)\s*\)",
                extra_text)
            if not m_tog:
                warn("tv_extra: '%s' ayari bulunamadi" % key)
                continue
            target = m_tog.group(1)

        # Label & toggle'i target ile esitle
        rx_any = re.compile(r"(getBool\(\s*'" + re.escape(key) + r"'\s*\)\s*\?\?\s*)(true|false)")
        fixed = 0

        def _fix(m):
            nonlocal fixed
            if m.group(2) != target:
                fixed += 1
            return m.group(1) + target

        extra_text = rx_any.sub(_fix, extra_text)
        if fixed:
            report.append("tv_extra: '%s' varsayilan tutarsizligi duzeltildi (-> ?? %s, %d yer)"
                          % (key, target, fixed))
    return extra_text


def patch_mark_highlights_live(text):
    def fn(chunk, nm):
        cnt = 0
        chunk, k1 = replace_accent_with_mark_in_call(
            chunk, ["CircularProgressIndicator", "LinearProgressIndicator"], nm + " spinner")
        cnt += k1
        chunk, k2 = replace_narrow_bar_accent(chunk, nm + " dikey serit")
        cnt += k2
        chunk, k3 = replace_left_border_accent(chunk, nm + " sol border")
        cnt += k3
        if k1:
            report.append("tv_live (%s): %d yukleniyor carki/ilerleme cubugu mark'a baglandi" % (nm, k1))
        if k2 + k3:
            report.append("tv_live (%s): %d sol dikey serit mark'a baglandi" % (nm, k2 + k3))
        if cnt == 0:
            warn("tv_live (%s): mark'a tasinacak accent ogesi bulunamadi" % nm)
        return chunk, cnt

    text, _, ok = apply_in_spans(text, ["_TvFull", "_TvFullState"], fn)
    if not ok:
        warn("tv_live: _TvFull sinifi bulunamadi")
    return text


def patch_mark_highlights_player(tail):
    def fn(chunk, nm):
        cnt = 0
        chunk, k1 = replace_accent_with_mark_in_call(
            chunk, ["LinearProgressIndicator", "CircularProgressIndicator", "Slider", "SliderThemeData"],
            nm + " ilerleme/slider")
        cnt += k1
        # Slider/track alanlari helper icinde olabilir
        rx_sl = re.compile(
            r"(\b(?:activeTrackColor|thumbColor)\s*:\s*)TvTheme\.p\.accent\b")
        chunk, k1b = rx_sl.subn(r"\1TvTheme.p.mark", chunk)
        cnt += k1b
        rx_ov = re.compile(
            r"(\boverlayColor\s*:\s*)TvTheme\.p\.accent(\.withAlpha\()")
        chunk, k1c = rx_ov.subn(r"\1TvTheme.p.mark\2", chunk)
        cnt += k1c
        chunk, k2 = replace_narrow_bar_accent(chunk, nm + " dikey serit")
        cnt += k2
        chunk, k3 = replace_left_border_accent(chunk, nm + " sol border")
        cnt += k3
        if k1 + k1b + k1c:
            report.append("player (%s): %d ilerleme cubugu/slider rengi mark'a baglandi" % (nm, k1 + k1b + k1c))
        if k2 + k3:
            report.append("player (%s): %d sol dikey serit mark'a baglandi" % (nm, k2 + k3))
        return chunk, cnt

    tail, _, ok = apply_in_spans(
        tail, ["_TvHudOverlay", "_TvHudOverlayState", "_TvBar", "_TvBarState"], fn)
    if not ok:
        warn("player: _TvHudOverlay / _TvBar sinifi bulunamadi")
    return tail


# ----------------------------------------------------------------------------
# Dosya bulma
# ----------------------------------------------------------------------------
if not os.path.exists(os.path.join(LIB, "main_tv.dart")):
    print("HATA: Bu betigi repo klasorunde (lib/main_tv.dart olan yerde) calistir.")
    sys.exit(1)

tv_files = sorted(set(glob.glob(os.path.join(LIB, "tv_*.dart"))
                      + [os.path.join(LIB, "main_tv.dart")]))
tv_files = [p for p in tv_files if os.path.basename(p) != "tv_theme.dart"]
texts = {p: read(p) for p in tv_files}

# Isim cakismasi / tekrar calistirma kontrolu
if os.path.exists(os.path.join(LIB, "tv_theme.dart")):
    fail("lib/tv_theme.dart zaten var: yama daha once uygulanmis olabilir")
for p0, t0 in texts.items():
    for m0 in re.finditer(r"\b(_mark|_soft|_glass)\b", t0):
        fail("%s:%d '%s' ismi zaten kullaniliyor (cakisma)"
             % (p0, t0.count("\n", 0, m0.start()) + 1, m0.group(1)))
for p0 in glob.glob(os.path.join(LIB, "*.dart")):
    if re.search(r"class\s+(TvTheme|TvPalette)\b", read(p0)):
        fail("%s: TvTheme/TvPalette sinifi zaten var" % p0)

# HUD (oynatici) dosyasini bul
hud_path = None
hud_text = None
for p in sorted(glob.glob(os.path.join(LIB, "*.dart"))):
    if p in texts or os.path.basename(p) == "tv_theme.dart":
        continue
    t = read(p)
    if "class _TvHudOverlay" in t:
        hud_path = p
        hud_text = t
        break
if hud_path is None:
    for p in tv_files:
        if "class _TvHudOverlay" in texts[p]:
            hud_path = p
            break
if hud_path is None:
    fail("_TvHudOverlay sinifi hicbir dosyada bulunamadi")

# ----------------------------------------------------------------------------
# main_tv.dart
# ----------------------------------------------------------------------------
mp = os.path.join(LIB, "main_tv.dart")
t = texts[mp]

t = sub_once(t, "import 'notify.dart';\n",
             "import 'notify.dart';\nimport 'tv_theme.dart';\n", "main_tv import", regex=False)
t = sub_once(t, "  Store.prefs = await SharedPreferences.getInstance();\n",
             "  Store.prefs = await SharedPreferences.getInstance();\n  TvTheme.load(Store.prefs);\n",
             "main_tv load", regex=False)
t = sub_once(
    t,
    r"const _bg = Color\(0xFF0E0506\);.*?const _red = Color\(0xFFE53935\);",
    "Color get _bg => TvTheme.p.bg;\n"
    "Color get _glow => TvTheme.p.ring;\n"
    "Color get _red => TvTheme.p.accent;\n"
    "Color get _mark => TvTheme.p.mark;\n"
    "Color get _soft => TvTheme.p.soft;\n"
    "Color get _glass => TvTheme.p.glass;\n"
    "BoxDecoration get _tvBgDeco => TvTheme.bgDeco;",
    "main_tv renk sabitleri")
t = sub_once(t, "seedColor: const Color(0xFFD32F2F)", "seedColor: TvTheme.p.accent",
             "main_tv seed", regex=False)
t = sub_once(t, "backgroundColor: Color(0xF01B0A10),", "backgroundColor: TvTheme.p.snack,",
             "main_tv snackbar", regex=False)

# TvTile: koyu cam odak (asiri parlama yok)
t = sub_once(
    t,
    r"widget\.bare \? null : BoxDecoration\(.*?\) : null\), child: widget\.builder\(context, f\)",
    "widget.bare ? null : BoxDecoration(borderRadius: BorderRadius.circular(14), "
    "border: Border.all(color: f ? _glow : Colors.transparent, width: f ? 2 : 0), "
    "boxShadow: f ? [BoxShadow(color: _glow.withAlpha(0x38), blurRadius: 10)] : null), "
    "child: widget.builder(context, f)",
    "TvTile odak")

# Ust menu: ana ekran -> Ana Sayfa
t = sub_once(t, "'Ana ekran',", "'Ana Sayfa',", "nav isim", regex=False)

# Yan menu yerine ust menu
i0 = t.find("  Widget _logo(BuildContext context) => Container(")
i1 = t.find("class _TvClock extends StatefulWidget")
if i0 < 0 or i1 < 0 or i1 < i0:
    fail("yan menu blogu bulunamadi (_logo ... _TvClock)")
else:
    head = t[:i0]
    tail = t[i1:]
    t = head + NAV_DART + "}\n\n\n" + tail
    report.append("main_tv: yan menu -> ust menu")

# Hero butonlari (pill + tema kontrastli)
t = sub_once(
    t,
    r"Widget _button\(String label, IconData icon, bool primary,.*?(?=  Widget _pill\(String t\))",
    HERO_BUTTON, "hero buton")

# Ek iyilestirmeler (TvSearch._tmdbGrid cift border, TvRow, TvHero, TvPoster, _kept/_focusTab)
t = patch_bare_tvtile_in_method(t, r"Widget\s+_tmdbGrid\s*\([^)]*\)", "main_tv (TvSearch._tmdbGrid)")
t = patch_tv_home_nav_behavior(t)
texts[mp] = t

# ----------------------------------------------------------------------------
# tv_live.dart : kanal/kategori odak durumlari + ince 3px serit + cift border
# ----------------------------------------------------------------------------
lp = os.path.join(LIB, "tv_live.dart")
if lp not in texts:
    fail("lib/tv_live.dart yok")
else:
    t = texts[lp]
    # ~3px ince sol serit (350px satir -> 0.0085, 210px kategori -> 0.014)
    t = sub_once(
        t,
        fx("gradient: f ? const LinearGradient(colors: [Color(0xFFFFA45E), Color(0xFFFF7F36)]) : null,"),
        "gradient: f ? LinearGradient(stops: const [0.0, 0.0085, 0.0085, 1.0], "
        "colors: [_mark, _mark, _glass, _glass]) : null,",
        "kanal satiri odak")
    t = sub_once(t, "f ? const Color(0xFF2A0F06) : Colors.white", "Colors.white",
                 "kanal satiri yazi", regex=False)
    t = sub_once(
        t,
        fx("color: f ? const Color(0xFFE0412E) : null, gradient: (!f && on) ? const LinearGradient(stops: [0.0, 0.02, 0.02, 1.0], colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x26FFFFFF), Color(0x26FFFFFF)]) : null,"),
        "color: f ? _glass : null, gradient: (!f && on) ? LinearGradient(stops: const [0.0, 0.014, 0.014, 1.0], "
        "colors: [_mark, _mark, const Color(0x26FFFFFF), const Color(0x26FFFFFF)]) : null,",
        "kategori satiri odak")
    t = sub_once(t, "color: f ? _red : const Color(0x33E53935),",
                 "color: f ? _glass : const Color(0x14FFFFFF),", "duzenle butonu", regex=False)
    t = sub_once(t, r"color: f \? _red : const Color\(0x14FFFFFF\),(\s*)shape: BoxShape\.circle",
                 "color: f ? _glass : const Color(0x14FFFFFF), shape: BoxShape.circle",
                 "favori yildiz odak")
    t = patch_bare_tvtile_in_method(t, r"Widget\s+_preview\s*\([^)]*\)", "tv_live (TvLive._preview)")
    texts[lp] = t

# ----------------------------------------------------------------------------
# tv_extra.dart : odak cercevesi + _tvChip/_tvBtn + TvFavOrder + Ayarlar > Temalar + tv_embed
# ----------------------------------------------------------------------------
ep = os.path.join(LIB, "tv_extra.dart")
if ep not in texts:
    fail("lib/tv_extra.dart yok")
else:
    t = texts[ep]
    # _tvChip ve _tvBtn (Antrasit beyaz yazi kontrast + bare: true sekil uyumu)
    chip_span = find_method_span(t, r"Widget\s+_tvChip\s*\([^)]*\)")
    if chip_span:
        t = t[:chip_span[0]] + TV_CHIP_DART + t[chip_span[1]:]
        report.append("tv_extra: _tvChip bare: true + tema kontrast uyumu")
    else:
        fail("[tv_extra _tvChip] metodu bulunamadi")

    btn_span = find_method_span(t, r"Widget\s+_tvBtn\s*\([^)]*\)")
    if btn_span:
        t = t[:btn_span[0]] + TV_BTN_DART + t[btn_span[1]:]
        report.append("tv_extra: _tvBtn bare: true + koyu cam odak")
    else:
        fail("[tv_extra _tvBtn] metodu bulunamadi")

    # TvFavOrder: beyaz satir -> koyu cam + ince cerceve; tutulu satir -> p.btn / p.onBtn
    t = sub_once(
        t,
        fx("decoration: BoxDecoration( color: on ? (grab ? _red : Colors.white) : const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(10)),"),
        "decoration: BoxDecoration(\n"
        "                                            color: on ? (grab ? TvTheme.p.btn : _glass) : const Color(0x14FFFFFF),\n"
        "                                            border: on ? Border.all(color: grab ? TvTheme.p.btnRing : _glow, width: grab ? 2 : 1.8) : null,\n"
        "                                            borderRadius: BorderRadius.circular(10)),",
        "TvFavOrder satir arka plan")
    t = sub_once(
        t,
        fx("color: on ? (grab ? Colors.white : Colors.black) : Colors.white54),"),
        "color: on ? (grab ? TvTheme.p.onBtn : Colors.white) : Colors.white54),",
        "TvFavOrder ikon rengi")
    t = sub_once(
        t,
        fx("color: on ? (grab ? Colors.white : Colors.black) : Colors.white,"),
        "color: on ? (grab ? TvTheme.p.onBtn : Colors.white) : Colors.white,",
        "TvFavOrder yazi rengi")
    t = sub_once(
        t,
        fx("color: grab ? Colors.white : Colors.black54),"),
        "color: grab ? TvTheme.p.onBtn : Colors.white70),",
        "TvFavOrder tutamac rengi")

    t = sub_once(t, "const BorderSide(color: Colors.white, width: 3)",
                 "BorderSide(color: TvTheme.p.ring, width: 2)", "tvFocusStyle", regex=False)
    t = sub_once(t, "  Future<void> _checkNow() async {",
                 SETTINGS_PANEL + "  Future<void> _checkNow() async {", "tema paneli", regex=False)
    t = sub_once(
        t,
        "      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [\n        Text('Ayarlar',",
        "      child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [\n        Text('Ayarlar',",
        "ayarlar kaydirma", regex=False)
    t = sub_once(
        t,
        r"SizedBox\(height: _s\(context, 22\)\),(\s*)Wrap\(spacing: 14, runSpacing: 14, children: \[",
        "SizedBox(height: _s(context, 18)),\n"
        "        Row(children: [\n"
        "          _tvChip(context, 'Genel', () => setState(() => _sec = 0), on: _sec == 0),\n"
        "          _tvChip(context, 'Temalar', () => setState(() => _sec = 1), on: _sec == 1),\n"
        "        ]),\n"
        "        SizedBox(height: _s(context, 18)),\n"
        "        if (_sec == 1) _themePanel(context) else Wrap(spacing: 14, runSpacing: 14, children: [",
        "ayarlar sekmeleri")
    t = sub_once(
        t,
        r"        \]\),\n      \]\)\);\n\}\n\n// Tum Material",
        "        ]),\n      ])));\n}\n\n// Tum Material", "ayarlar kapanis")

    # tv_embed / tv_embed_live tutarsizligi
    other_sources = {p: c for p, c in texts.items() if p != ep}
    if hud_path and hud_text and hud_path not in other_sources:
        other_sources[hud_path] = hud_text
    t = patch_tv_embed_defaults(t, other_sources)
    texts[ep] = t

# ----------------------------------------------------------------------------
# Genel renk eslemesi (tum TV dosyalari + HUD dilimi)
# ----------------------------------------------------------------------------
C = r"(?:const\s+)?Color\(\s*"
A = r"TvTheme.p."
LITERALS = [
    (C + r"0xFF(?:E53935|E50914|E0412E)\s*\)", A + "accent"),
    (C + r"0xFFFF(?:6B6B|6A5E|5A4D)\s*\)", A + "soft"),
    (C + r"0xFFFECACA\s*\)", A + "soft"),
    (C + r"0xFF5C0A16\s*\)", A + "accentDeep"),
    (C + r"0xCCB71C1C\s*\)", A + "accentDeep.withAlpha(0xCC)"),
    (C + r"0xE0140609\s*\)", A + "hudA"),
    (C + r"0xE0260A10\s*\)", A + "hudB"),
    (C + r"0xF00B0507\s*\)", A + "hudA"),
    (C + r"0xCC14080C\s*\)", A + "hudB"),
    # _WaterPainter "Sonraki bolum" dalga renkleri
    (C + r"0x80D9304A\s*\)", A + "waveA"),
    (C + r"0xFFB5142E\s*\)", A + "waveB"),
]
ALPHA = [
    (re.compile(C + r"0x([0-9A-Fa-f]{2})(?:E53935|E50914|FF3B30|EF4444)\s*\)", re.I),
     lambda m: A + "accent.withAlpha(0x%s)" % m.group(1).upper()),
    # Aktif _TvFull ve _TvBar koyu lacivert alt bar / etiket sabitleri (alfa korunur)
    (re.compile(C + r"0x([0-9A-Fa-f]{2})0A0E17\s*\)", re.I),
     lambda m: A + "hudA.withAlpha(0x%s)" % m.group(1).upper()),
    (re.compile(C + r"0x([0-9A-Fa-f]{2})121826\s*\)", re.I),
     lambda m: A + "hudB.withAlpha(0x%s)" % m.group(1).upper()),
]
RING = [
    (re.compile(r"(?:const\s+)?BorderSide\(color: Colors\.white, width: ([0-9.]+)\)"),
     lambda m: "BorderSide(color: TvTheme.p.ring, width: %s)" % m.group(1)),
    (re.compile(r"Border\.all\(color: Colors\.white, width: ([0-9.]+)\)"),
     lambda m: "Border.all(color: TvTheme.p.ring, width: %s)" % m.group(1)),
    (re.compile(r"color: f\s*\?\s*Colors\.white\s*:\s*Colors\.transparent"),
     lambda m: "color: f ? TvTheme.p.ring : Colors.transparent"),
    (re.compile(r"glowColor:\s*Colors\.white,\s*"), lambda m: ""),
    (re.compile(r"(?:const\s+)?BoxShadow\(color: Color\(0xB3FFFFFF\), blurRadius: 16, spreadRadius: 1\)"),
     lambda m: "BoxShadow(color: TvTheme.p.ring.withAlpha(0x55), blurRadius: 10)"),
    (re.compile(r"\bColors\.redAccent\b"), lambda m: "TvTheme.p.soft"),
]


def recolor(text):
    n = 0
    for pat, rep in LITERALS:
        text, k = re.subn(pat, rep, text, flags=re.I)
        n += k
    for rx, fn in ALPHA:
        text, k = rx.subn(fn, text)
        n += k
    for rx, fn in RING:
        text, k = rx.subn(fn, text)
        n += k
    return text, n


final = {}
for p, t in texts.items():
    t, n1 = recolor(t)
    # Yapisal mark ve mockup iyilestirmeleri (recolor sonrasi calisir)
    if p == mp:
        t = patch_tv_row_extras(t)
        t = patch_tv_hero_extras(t)
        t = patch_tv_poster_star(t)
    elif p == lp:
        t = patch_mark_highlights_live(t)
    elif p == hud_path:
        k = t.find("class _TvHudOverlay")
        if k >= 0:
            t = t[:k] + patch_mark_highlights_player(t[k:])
    t, n2 = strip_consts(t, p)
    final[p] = (t, n1, n2)
    report.append("%s: %d renk degisti, %d const kaldirildi" % (os.path.basename(p), n1, n2))

if hud_path and hud_path not in final:
    k = hud_text.find("class _TvHudOverlay")
    head, tail = hud_text[:k], hud_text[k:]
    tail, n1 = recolor(tail)
    tail = patch_mark_highlights_player(tail)
    tail, n2 = strip_consts(tail, hud_path)
    if "tv_theme.dart" not in head:
        m = re.search(r"^import [^\n]*;\n", head, flags=re.M)
        if not m:
            fail("%s icinde import satiri yok" % hud_path)
        else:
            head = head[:m.end()] + "import 'tv_theme.dart';\n" + head[m.end():]
    final[hud_path] = (head + tail, n1, n2)
    report.append("%s (yalniz TV HUD bolumu): %d renk degisti, %d const kaldirildi"
                  % (os.path.basename(hud_path), n1, n2))

# ----------------------------------------------------------------------------
# Son kontroller
# ----------------------------------------------------------------------------
FORBIDDEN_LITS = (
    "0xFFE53935", "0xFFE50914", "0xFFE0412E", "0xFFFFA45E", "0xFFFF7F36",
    "0xD90A0E17", "0xE8121826", "0xE00A0E17", "0xF0121826",
    "0xCC0A0E17", "0xE60A0E17", "0x80D9304A", "0xFFB5142E",
)
originals = {p: read(p) for p in final}
for p, (t, _, _) in final.items():
    if balance(t) != balance(originals[p]):
        fail("%s: parantez/string dengesi bozuldu %s -> %s"
             % (p, balance(originals[p]), balance(t)))
    for m in re.finditer(r"\bconst\s+(?:TvTheme|_red|_bg|_glow|_mark|_soft|_glass)\b", t):
        fail("%s: artik 'const' kalmis: %s" % (p, t[m.start():m.start() + 40].replace("\n", " ")))
    for m in re.finditer(
            r"\b\w+\s*=\s*(?:_red|_bg|_glow|_mark|_soft|_glass|TvTheme\.p\.\w+)\s*[,})]", t):
        line = t.count("\n", 0, m.start()) + 1
        fail("%s:%d varsayilan parametre degeri tema rengi olamaz: %s"
             % (p, line, m.group(0)))
    # Eski renk kontrolu: hud_path icin sadece TV HUD kisminda kontrol et
    check_text = t
    if p == hud_path:
        idx = t.find("class _TvHudOverlay")
        check_text = t[idx:] if idx >= 0 else ""
    check_low = check_text.lower()
    for lit in FORBIDDEN_LITS:
        if lit.lower() in check_low:
            fail("%s: eski renk kalmis: %s" % (p, lit))

# Yeni olusturulacak Dart bloklarinin parantez/string dengesi kontrolu
for s_name, s_code in (
    ("lib/tv_theme.dart", THEME_DART),
    ("HERO_BUTTON", HERO_BUTTON),
    ("TV_CHIP_DART", TV_CHIP_DART),
    ("TV_BTN_DART", TV_BTN_DART),
):
    tb = balance(s_code)
    if tb != (0, 0):
        fail("%s icinde parantez/string dengesizligi: %s" % (s_name, tb))

if errors:
    print("\nYAMA UYGULANMADI. Sorunlar:")
    for e in errors:
        print(" -", e)
    print("\nHicbir dosya degismedi. Bu ciktiyi bana gonder.")
    sys.exit(2)

print("Kontroller tamam.")
for r in report:
    print(" *", r)
if warnings:
    print("\nUyarilar (kritik degil, dry-run sonrasi goz at):")
    for w in warnings:
        print(" !", w)

if DRY:
    print("\n--dry-run: dosya yazilmadi.")
    sys.exit(0)

for p, (t, _, _) in final.items():
    with open(p, "w", encoding="utf-8") as f:
        f.write(t)
with open(os.path.join(LIB, "tv_theme.dart"), "w", encoding="utf-8") as f:
    f.write(THEME_DART)
print("\nTamam: lib/tv_theme.dart olusturuldu, %d dosya guncellendi." % len(final))
