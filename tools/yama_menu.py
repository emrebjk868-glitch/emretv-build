import re, sys, shutil, pathlib

L = pathlib.Path('lib')
errs = []
files = {}

def load(n):
    if n not in files:
        files[n] = (L / n).read_text(encoding='utf-8')
    return files[n]

def ws(p):
    return r'\s*'.join(re.escape(t) for t in p.split())

def sub1(n, old, new, what=''):
    s = load(n)
    m = list(re.finditer(ws(old), s))
    if len(m) != 1:
        errs.append(f'{n}: {len(m)} eslesme -> {what or old[:50]!r}')
        return
    files[n] = s[:m[0].start()] + new + s[m[0].end():]

def between(n, start, end, new, what=''):
    s = load(n)
    a = list(re.finditer(ws(start), s))
    if len(a) != 1:
        errs.append(f'{n}: baslangic {len(a)} eslesme -> {what or start[:50]!r}')
        return
    b = re.compile(ws(end)).search(s, a[0].end())
    if not b:
        errs.append(f'{n}: bitis yok -> {what or end[:50]!r}')
        return
    files[n] = s[:a[0].start()] + new + s[b.start():]

S = 'screens.dart'
if '_soft' in load(S):
    sys.exit('Menu yamasi zaten uygulanmis')

# D: soluk cok renkli. Her sekme kendi tonunda, doygunluk dusuk.
sub1(S, "static const _navT = [[0xFFFFA726,0xFFE65100],[0xFFEF5350,0xFF8E0E14],[0xFF66BB6A,0xFF1B5E20],[0xFF42A5F5,0xFF0D47A1],[0xFFFFC107,0xFFFF8F00],[0xFFFFFFFF,0xFF9E9E9E]];",
"""static const _soft = [0xFFD79A5B, 0xFFD5807C, 0xFF86AE88, 0xFF82A3CC, 0xFFD6BA5E, 0xFFD6D6D6];
  static const _navT = [[0x47D79A5B,0x1FD79A5B],[0x47D5807C,0x1FD5807C],[0x4786AE88,0x1F86AE88],[0x4782A3CC,0x1F82A3CC],[0x47D6BA5E,0x1FD6BA5E],[0x47D6D6D6,0x1FD6D6D6]];""", 'navT')
sub1(S, "borderRadius: BorderRadius.circular(24),\n                      border: Border.all(color: Colors.white24),",
"borderRadius: BorderRadius.circular(24),\n                      border: Border.all(color: _pc(p, 0).withOpacity(0.5)),", 'hap kenari')
sub1(S, "color: _pc(p, 0).withOpacity(0.55),", "color: _pc(p, 0).withOpacity(0.28),", 'hap parlamasi')
between(S, "final on = i == 4", "return Focus(",
"""final on = Color(_soft[i]);
    final off = on.withOpacity(0.72);
    """, 'renkler')
sub1(S, "const [Shadow(color: Color(0xAAFF9800), blurRadius: 10)]",
"const [Shadow(color: Color(0x66D79A5B), blurRadius: 8)]", 'yeni parlama')
sub1(S, "fontWeight: t > 0.5 ? FontWeight.w700 : FontWeight.w400,",
"fontWeight: t > 0.5 ? FontWeight.w600 : FontWeight.w400,\n                    letterSpacing: 0.2,", 'yazi')

if errs:
    print('HATA - hicbir dosya degistirilmedi:')
    for e in errs:
        print(' -', e)
    sys.exit(1)

for n, s in files.items():
    p = L / n
    b = p.with_name(n + '.yedek_menu')
    if not b.exists():
        shutil.copy(p, b)
    p.write_text(s, encoding='utf-8')
print('Menu yamasi tamam:', ', '.join(sorted(files)))
