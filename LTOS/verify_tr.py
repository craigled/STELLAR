# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""TR in the simulator, against a Python model of it (and the model against the Mac's own tr where they mean the
same): each run with > On.OUT, the file read back; then the usage line and a missing file.

    python3 LTOS/verify_tr.py [-v]
"""
import os, re, sys, subprocess
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build

CLASSES = {'upper': [(65, 90)], 'lower': [(97, 122)], 'alpha': [(65, 90), (97, 122)], 'digit': [(48, 57)],
           'alnum': [(48, 57), (65, 90), (97, 122)], 'space': [(9, 13), (32, 32)], 'blank': [(9, 9), (32, 32)],
           'punct': [(33, 47), (58, 64), (91, 96), (123, 126)], 'xdigit': [(48, 57), (65, 70), (97, 102)]}


def expand(w):
    """A set as TR reads it (the word without its quotes) -> [bytes], 255 at most."""
    out, i = [], 0
    def getc():
        nonlocal i
        if i >= len(w): return None
        c = w[i]; i += 1
        if c != 92 or i >= len(w): return c
        c = w[i]; i += 1
        if c in b'nrt': return {110: 10, 114: 13, 116: 9}[c]
        if 48 <= c <= 55:
            v, k = c - 48, 0
            while k < 2 and i < len(w) and 48 <= w[i] <= 55: v = (v * 8 + w[i] - 48) & 255; i += 1; k += 1
            return v
        return c
    while True:
        m = re.match(rb'\[:([a-z]+):\]', w[i:])
        if m and m.group(1).decode() in CLASSES:
            for lo, hi in CLASSES[m.group(1).decode()]: out += range(lo, hi + 1)
            i += m.end(); continue
        c = getc()
        if c is None: break
        if i < len(w) and w[i] == 45:
            i += 1; d = getc()
            if d is None: out += [c, 45]; break
            out += range(c, d + 1)
        else: out.append(c)
    return out[:255]


def tr(data, c=False, d=False, s=False, s1=b'', s2=None):
    a = expand(s1); b = expand(s2) if s2 is not None else None
    if c: a = [x for x in range(256) if x not in a][:255]
    mp = list(range(256))
    if not d and b:
        for k, x in enumerate(a): mp[x] = b[min(k, len(b) - 1)]
    dl = set(a) if d else set()
    sq = set(b if b is not None else a) if s else set()
    out, last = bytearray(), None
    for x in data.replace(b'\r', b''):
        if x in dl: continue
        y = mp[x]
        if y in sq and y == last: continue
        out.append(y); last = y
    return bytes(out)


TEXT = (b'Hello, World!  The quick brown fox\r\njumps over   the lazy dog.\r\n\r\n\r\n'
        b'Tabs\there\tand there; digits 0123456789 (x-y)\r\nlast line with no end')
CASES = [  # (the command's words after TR, the model's arguments, the Mac's tr arguments or None)
    ('a-z A-Z', dict(s1=b'a-z', s2=b'A-Z'), ['a-z', 'A-Z']),
    ('[:upper:] [:lower:]', dict(s1=b'[:upper:]', s2=b'[:lower:]'), ['[:upper:]', '[:lower:]']),
    ('-d [:digit:]', dict(d=True, s1=b'[:digit:]'), ['-d', '[:digit:]']),
    ('-d aeiou', dict(d=True, s1=b'aeiou'), ['-d', 'aeiou']),
    ('-s " "', dict(s=True, s1=b' '), ['-s', ' ']),
    ('-s \\n', dict(s=True, s1=b'\\n'), ['-s', '\\n']),
    ('" " \\n', dict(s1=b' ', s2=b'\\n'), [' ', '\\n']),
    ('-s " \\t" _', dict(s=True, s1=b' \\t', s2=b'_'), ['-s', ' \t', '_']),
    ('abc x', dict(s1=b'abc', s2=b'x'), ['abc', 'x']),
    ('-cd [:alpha:]\\n', dict(c=True, d=True, s1=b'[:alpha:]\\n'), ['-cd', '[:alpha:]\n']),
    ('-c [:alnum:] .', dict(c=True, s1=b'[:alnum:]', s2=b'.'), ['-c', '[:alnum:]', '.']),
    ('-ds [:punct:] " "', dict(d=True, s=True, s1=b'[:punct:]', s2=b' '), ['-ds', '[:punct:]', ' ']),
    ('\\101-\\132 *', dict(s1=b'\\101-\\132', s2=b'*'), ['\\101-\\132', '*']),
    ("'x-' ab", dict(s1=b'x-', s2=b'ab'), None),
    ('-d z-a', dict(d=True, s1=b'z-a'), None),      # a range backwards: nothing (the Mac's tr says it is wrong)
]


def mac_tr(args, data):
    return subprocess.run(['/usr/bin/tr'] + args, input=data.replace(b'\r', b''), capture_output=True,
                          env={'LC_ALL': 'C'}).stdout


def main():
    ok = True
    for words, kw, margs in CASES:                     # the model against the Mac's tr
        if margs and tr(TEXT, **kw) != mac_tr(margs, TEXT):
            print('model != Mac tr for %s: %r / %r' % (words, tr(TEXT, **kw), mac_tr(margs, TEXT))); ok = False
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    PRG = build.prg('tr')
    cf, e2k, st = P1.installed_full(mem, 16384)
    def put(m):
        open(os.path.join(m, 'T.TXT'), 'wb').write(TEXT)
        os.makedirs(os.path.join(m, 'BIN'), exist_ok=True)
        open(os.path.join(m, 'BIN', 'TR.PRG'), 'wb').write(PRG)
    img, _ = P2.mac(V.image(cf, 16384), put)
    P1.load_image(cf, img)
    keys = ''.join('TR %s T.TXT > O%d.OUT\r' % (w, i) for i, (w, _, _) in enumerate(CASES))
    b, st, t = P3.session(cf, keys.encode() + b'TR\r' + b'TR -d x NONE.TXT\r' + b'TR -q a b T.TXT\r' + b'MON\r',
                          rtc=P3.clock(), cap=6_000_000_000)
    if '-v' in sys.argv: print(t[-3000:])
    _, got = P2.mac(V.image(cf, 16384), lambda m: {f[:-4]: open(os.path.join(m, f), 'rb').read()
                                                   for f in os.listdir(m) if f.endswith('.OUT')})
    bad = 0
    for i, (w, kw, _) in enumerate(CASES):
        want, g = tr(TEXT, **kw), got.get('O%d' % i)
        if g != want:
            bad += 1; print('  TR %s: got %r\n      want %r' % (w, g, want))
    print('TR: %d runs - %s' % (len(CASES), 'OK' if not bad else '%d FAIL' % bad))
    ok &= not bad
    e = []
    if 'TR [-c] [-d] [-s] set1' not in P2.session_out(t, 'TR\r'): e.append('TR alone: %r' % P2.session_out(t, 'TR\r'))
    if 'TR [-c]' not in P2.session_out(t, 'TR -q a b T.TXT\r'): e.append('TR -q: %r' % P2.session_out(t, 'TR -q a b T.TXT\r'))
    o = P2.session_out(t, 'TR -d x NONE.TXT\r')
    if 'no file' not in o.lower(): e.append('TR on a missing file: %r' % o)
    print('the usage line (alone, a wrong option); a missing file: %s' % ('OK' if not e else 'FAIL'))
    [print('    ' + x) for x in e]
    ok &= not e
    print('\nTR: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
