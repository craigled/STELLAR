# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""asmparts.py - a18 on the Mac for a source with parts (PART n / ENDP: PLANS/LTOS-OVERLAYS.md), as ASM does it on LTOS.

a18 knows nothing of parts: each PART / ENDP becomes a SET and an ORG (each part's own address counter, from the
window's start), and each line's bytes are taken from a18's listing, for the part the line is in.

    python3 LTOS/asmparts.py NAME.ASM          -> NAME.PRG, NAME1.OVL ... beside it
"""
import os, re, sys, subprocess, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build
WIN, TOP = 0x5C00, 0x6C00


def assemble(text, folder=HERE):
    """-> ({0: the .PRG's bytes, n: NAMEn.OVL's bytes}, {name: value}). folder: where INCL looks from."""
    out, seen, cur = [], set(), 0
    for ln in text.replace('\r', '').split('\n'):
        m = re.match(r'\s+(PART|ENDP)\b\s*([^;]*)', ln, re.I)
        if m and m.group(1).upper() == 'PART':
            n = int(m.group(2))
            if cur or not 1 <= n <= 9: raise ValueError('PART %s' % m.group(2))
            if n not in seen: out.append('_QP%d    SET     5C00H' % n); seen.add(n)
            out += ['_QP0    SET     $', '        ORG     _QP%d ;@%d' % (n, n)]; cur = n
        elif m:
            if not cur: raise ValueError('ENDP')
            out += ['_QP%d    SET     $' % cur, '        ORG     _QP0 ;@0']; cur = 0
        else: out.append(ln)
    if cur: raise ValueError('no ENDP')
    d = tempfile.mkdtemp(dir=folder, prefix='_ap')
    try:
        src, lst = os.path.join(d, 'x.asm'), os.path.join(d, 'x.lst')
        open(src, 'w', encoding='latin-1').write('\n'.join(out))
        subprocess.run([build.A18, src, '-l', lst], capture_output=True, text=True, cwd=folder)
        L = open(lst, encoding='latin-1').read().split('\n')
    finally:
        for f in os.listdir(d): os.remove(os.path.join(d, f))
        os.rmdir(d)
    mem, syms, bad, p, end = {}, {}, [], 0, {}
    for ln in L:
        if re.fullmatch(r'(\s*[0-9a-fA-F]{4}  [A-Za-z_][A-Za-z0-9_]*)+\s*', ln):
            for v, n in re.findall(r'([0-9a-fA-F]{4})  ([A-Za-z_][A-Za-z0-9_]*)', ln): syms[n] = int(v, 16)
            continue
        if ln[:1].isalpha() and ln[1:3] == '  ': bad.append(ln)
        if m := re.search(r';@(\d)$', ln): p = int(m.group(1)); continue
        m = re.match(r'^.  ([0-9a-f]{4})   ((?:[0-9a-f]{2} ){1,4})', ln + ' ')
        if m:
            a = int(m.group(1), 16)
            for x in m.group(2).split(): mem.setdefault(p, {})[a] = int(x, 16); a += 1
    if bad: raise ValueError('a18:\n' + '\n'.join(bad[:10]))
    files = {}
    for k in sorted(mem):
        lo = min(mem[0]) if k == 0 else WIN
        hi = max(mem[k]) + 1 if k == 0 else syms['_QP%d' % k]
        files[k] = bytes(mem[k].get(a, 0) for a in range(lo, hi))
        if k and hi > TOP: raise ValueError('part %d is %d bytes too big' % (k, hi - TOP))
    return files, syms


if __name__ == '__main__':
    p = os.path.abspath(sys.argv[1]); b = os.path.splitext(p)[0]
    for k, d in assemble(open(p, encoding='latin-1').read(), os.path.dirname(p))[0].items():
        f = b + ('%d.OVL' % k if k else '.PRG'); open(f, 'wb').write(d); print('%s: %d bytes' % (os.path.basename(f), len(d)))
