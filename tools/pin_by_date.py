#!/usr/bin/env python3
"""Zaman makinesi: eski Flutter ile uyumlu olması için tüm paketleri
verilen tarihten önceki en yeni sürüme sabitler (dependency_overrides)."""
import json, re, subprocess, sys, urllib.request, pathlib
from concurrent.futures import ThreadPoolExecutor

CUTOFF = sys.argv[1] if len(sys.argv) > 1 else '2024-12-01'
PUBSPEC = pathlib.Path('pubspec.yaml')
LOCK = pathlib.Path('pubspec.lock')


def vkey(v):
    return tuple(int(x) if x.isdigit() else 0 for x in v.split('+')[0].split('.'))


def parse_lock(text):
    pk, name = {}, None
    for line in text.splitlines():
        m = re.match(r'^  ([A-Za-z0-9_]+):\s*$', line)
        if m:
            name = m.group(1)
            pk[name] = {}
            continue
        if name:
            m = re.match(r'^    (source|version):\s*"?([^"\s]+)"?\s*$', line)
            if m:
                pk[name][m.group(1)] = m.group(2)
    return pk


def direct_floors(text):
    floors, inblock = {}, False
    for line in text.splitlines():
        if re.match(r'^dependencies:\s*$', line):
            inblock = True
            continue
        if inblock:
            if re.match(r'^\S', line):
                inblock = False
                continue
            m = re.match(r'^  ([A-Za-z0-9_]+):\s*(\^?)([0-9][0-9A-Za-z.+-]*)', line)
            if m:
                floors[m.group(1)] = (m.group(2) == '^', m.group(3))
    return floors


def newest_before(name):
    try:
        req = urllib.request.Request(f'https://pub.dev/api/packages/{name}',
                                     headers={'User-Agent': 'pin-by-date'})
        d = json.load(urllib.request.urlopen(req, timeout=30))
    except Exception as e:
        print('atlandı', name, e)
        return None
    best = None
    for v in d.get('versions', []):
        ver = v['version']
        if '-' in ver or v.get('retracted') or v['published'] > CUTOFF:
            continue
        if best is None or vkey(ver) > vkey(best):
            best = ver
    return best


def apply_bounds(orig, bounds, floors):
    """Doğrudan bağımlılıklara aralık, geçişlilere üst sınır ekler."""
    lines = orig.splitlines()
    out, inblock, idx = [], False, None
    for line in lines:
        if re.match(r'^dependencies:\s*$', line):
            inblock = True
            out.append(line)
            idx = len(out)
            continue
        if inblock and re.match(r'^\S', line):
            inblock = False
        m = re.match(r'^  ([A-Za-z0-9_]+):\s*\^([0-9][0-9A-Za-z.+-]*)\s*$', line) if inblock else None
        if m and m.group(1) in bounds:
            line = f'  {m.group(1)}: ">={m.group(2)} <={bounds[m.group(1)]}"'
        out.append(line)
    extra = [f'  {n}: "<={b}"' for n, b in sorted(bounds.items()) if n not in floors]
    out[idx:idx] = extra
    return '\n'.join(out) + '\n'


def pub_get():
    r = subprocess.run(['flutter', 'pub', 'get'], capture_output=True, text=True)
    print((r.stdout + r.stderr)[-1500:])
    return r.returncode == 0


def main():
    orig = PUBSPEC.read_text()
    floors = direct_floors(orig)
    bounds, best_cache = {}, {}
    for rnd in range(6):
        pk = parse_lock(LOCK.read_text())
        todo = [n for n, i in pk.items()
                if i.get('source') == 'hosted' and n not in best_cache]
        with ThreadPoolExecutor(16) as ex:
            best_cache.update(zip(todo, ex.map(newest_before, todo)))
        new = {}
        for n, i in pk.items():
            if i.get('source') != 'hosted' or n in bounds:
                continue
            best = best_cache.get(n)
            if not best or vkey(i['version']) <= vkey(best):
                continue
            if n in floors:
                caret, fl = floors[n]
                if not caret or vkey(best) < vkey(fl):
                    continue
            new[n] = best
        print(f'tur {rnd}: {len(new)} paket sınırlandı:', new)
        if not new:
            break
        good = dict(bounds)
        bounds.update(new)
        PUBSPEC.write_text(apply_bounds(orig, bounds, floors))
        if not pub_get():
            print('pub get başarısız, önceki duruma dönülüyor')
            PUBSPEC.write_text(apply_bounds(orig, good, floors))
            pub_get()
            break
    print('SON SINIRLAR:', bounds)


main()
