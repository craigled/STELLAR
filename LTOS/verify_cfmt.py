# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""CFMT.PRG: a .C / .SC file laid out (4 spaces a { level, a line starting } one less, no spaces at a line's end,
LF line ends; nothing inside "...", '...' or comments changed, lines inside /* */ left as they are).

 1. The model (cfmt() here) on every /SRC example, and on a messed-up copy of each (indents taken away, tabs, spaces
    at the ends, CR LF): tsn.py makes the same .ASM from the original, the laid-out and the messed-up-then-laid-out
    text, but for _OVID (RPN: its three parts joined, as RPN.MK does); laying out twice changes nothing more.
 2. CFMT.PRG on the web Elf2K: CFMT X > X.OUT for each messed-up example, CFMT -w for some: byte for byte the
    model's; CFMT -w then CFMT -w: the same; the mistakes (no file, usage); FSCK clean.

    python3 LTOS/verify_cfmt.py [-v]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..', 'SC'))
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import build

SRC = os.path.join(HERE, 'src')


def scan(line, depth, incom):
    """The { } depth and /* */ state after a line (outside strings, characters and comments)."""
    i, n = 0, len(line)
    while i < n:
        c = line[i]; i += 1
        if incom:
            if c == '*' and i < n and line[i] == '/': i += 1; incom = False
            continue
        if c == '{': depth = min(depth + 1, 255)
        elif c == '}': depth = max(depth - 1, 0)
        elif c in '"\'':
            while i < n:
                d = line[i]; i += 1
                if d == '\\': i += 1; continue
                if d == c: break
        elif c == '/' and i < n and line[i] == '/': break
        elif c == '/' and i < n and line[i] == '*': i += 1; incom = True
    return depth, incom


def cfmt(text):
    """CFMT's layout (bytes in, bytes out)."""
    t = text.decode('latin-1')
    lines = t.split('\n')
    if lines and lines[-1] == '': lines.pop()
    out, depth, incom = [], 0, False
    for ln in lines:
        ln = ln.rstrip(' \t\r')
        if incom:
            out.append(ln); depth, incom = scan(ln, depth, incom); continue
        s = ln.lstrip(' \t')
        if not s: out.append(''); continue
        k = depth
        for c in s:
            if c != '}': break
            if k: k -= 1
        out.append('    ' * k + s)
        depth, incom = scan(s, depth, incom)
    return ''.join(x + '\n' for x in out).encode('latin-1')


def mess(text):
    """The same program, laid out badly: indents gone or tabs, spaces at the ends, CR LF."""
    out = []
    for k, ln in enumerate(text.decode('latin-1').split('\n')):
        s = ln.lstrip(' ')
        if k % 3 == 1: s = '\t' + s
        elif k % 3 == 2: s = '  ' + s + '   '
        out.append(s)
    return '\r\n'.join(out).encode('latin-1')


def sources():
    got = {}
    for f in sorted(os.listdir(SRC)):
        if f.upper().endswith(('.C', '.SC')): got[f.upper()] = open(os.path.join(SRC, f), 'rb').read()
    return got


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    import tsn
    srcs = sources()
    e = []
    # (without _OVID, the number of a program in parts: it is made from every character of the source, spaces too)
    comp = lambda b: re.sub(r'(?m)^_OVID +EQU.*\n', '', tsn.compile_text(b.decode('latin-1').replace('\r', '')))
    whole = dict(srcs)
    whole['RPN.C'] = srcs['RPNSTK.C'] + srcs['RPNIO.C'] + srcs['RPNMAIN.C']
    for f, d in sorted(whole.items()):
        if f.startswith('RPN') and f != 'RPN.C': continue
        try:
            a = comp(d)
        except SystemExit as x:
            e.append('%s: tsn.py: %s' % (f, x)); continue
        for label, t in (('laid out', cfmt(d)), ('messed up, laid out', cfmt(mess(d)))):
            if comp(t) != a: e.append('%s: %s - another .ASM' % (f, label))
        if cfmt(cfmt(d)) != cfmt(d): e.append('%s: laid out twice differs' % f)
        if cfmt(cfmt(mess(d))) != cfmt(mess(d)): e.append('%s: messed up, laid out twice differs' % f)
    tricky = (b'void main() {\n/* { not\n   counted } */ u16 a;\n  print("}{ \\" }");  // }\n'
              b"if (a) {\nputc('{');\n} else {\nputc('}');\n}\n}\n")
    if cfmt(tricky) != (b'void main() {\n    /* { not\n   counted } */ u16 a;\n    print("}{ \\" }");  // }\n'
                        b"    if (a) {\n        putc('{');\n    } else {\n        putc('}');\n    }\n}\n"):
        e.append('the tricky one: %r' % cfmt(tricky))
    report('the model: %d examples (RPN joined) - the same .ASM laid out, messed up then laid out; twice = once; '
           'strings, characters and comments left alone' % len([f for f in whole if not f.startswith('RPN') or f == 'RPN.C']), e)

    # ---- CFMT.PRG on the web Elf2K
    import verify_search as VS
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 16384
    cf, e2k, st = P1.installed(mem, n)
    names = sorted(srcs)
    wnames = names[::4]
    def put(m):
        for f in ('BIN', 'S'): os.makedirs(os.path.join(m, f), exist_ok=True)
        for p in ('cfmt', 'fsck'): open(os.path.join(m, 'BIN', p.upper() + '.PRG'), 'wb').write(build.prg(p))
        for f in names: open(os.path.join(m, 'S', f), 'wb').write(mess(srcs[f]))
        open(os.path.join(m, 'S', 'T.C'), 'wb').write(tricky)
    img, _ = P2.mac(V.image(cf, n), put)
    cmds = ['CFMT /S/%s > /S/%s.OUT' % (f, f.split('.')[0]) for f in names] + ['CFMT -w /S/%s' % f for f in wnames] + \
           ['CFMT -w /S/T.C', 'CFMT -w /S/T.C', 'CFMT /S/NOPE.C', 'CFMT', 'FSCK']
    res, out = VS.webrun(img, cmds, keep=True)
    e = ['stuck at %s' % res['_stuck']] if res.get('_stuck') else []
    files = {}
    def rd(m):
        for f in os.listdir(os.path.join(m, 'S')): files[f.upper()] = open(os.path.join(m, 'S', f), 'rb').read()
    P2.mac(out, rd)
    for f in names:
        w = cfmt(mess(srcs[f]))
        if files.get(f.split('.')[0] + '.OUT') != w: e.append('%s > .OUT: %r' % (f, (files.get(f.split('.')[0] + '.OUT') or b'')[:200]))
        if f in wnames:
            if files.get(f) != w: e.append('CFMT -w %s: %r' % (f, (files.get(f) or b'')[:200]))
            ms = mess(srcs[f]); nl = ms.count(b'\n') + (0 if ms.endswith(b'\n') else 1)   # (a last line with no LF counts)
            if res.get('CFMT -w /S/%s' % f) != ['/S/%s laid out: %d lines.' % (f, nl)]:
                e.append('CFMT -w %s said %r' % (f, res.get('CFMT -w /S/%s' % f)))
        elif files.get(f) != mess(srcs[f]): e.append('%s changed by CFMT without -w' % f)
    if files.get('T.C') != cfmt(tricky): e.append('T.C after -w twice: %r' % files.get('T.C'))
    if res.get('CFMT /S/NOPE.C') != ['CFMT: there is no file /S/NOPE.C']: e.append('no file: %r' % res.get('CFMT /S/NOPE.C'))
    if res.get('CFMT') != ['Usage: CFMT [-w] name   (a .C or .SC file laid out; -w: the file itself)']:
        e.append('usage: %r' % res.get('CFMT'))
    if 'No problems found.' not in '\n'.join(res.get('FSCK', [])): e.append('FSCK: %r' % res.get('FSCK'))
    report('CFMT.PRG on the web Elf2K: %d examples > file, %d with -w, the model\'s bytes; -w twice; mistakes; FSCK '
           'clean' % (len(names), len(wnames)), e)
    print('\nCFMT: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
