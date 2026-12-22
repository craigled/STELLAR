# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""ASM's parts (PART n / ENDP: overlays, PLANS/LTOS-OVERLAYS.md) on the simulated Elf2K.
OVT.C split into parts by hand (step 0's: PLANS/overlays-step0/ovl0.py) - ASM's OVT.PRG, OVT1.OVL and OVT2.OVL are
the Mac's, byte for byte, and OVT runs; SPREAD.ASM (a part in several places, names both ways, a DS at a part's end,
buffers past the window) as asmparts.py has it; -l, -o and a path; a part of just 4,096 bytes; each mistake said,
nothing saved; a source with no part says nothing about parts; fsck clean.

    python3 LTOS/verify_asmparts.py [-v]
"""
import os, re, sys, tempfile, time
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, '..', 'PLANS', 'overlays-step0')]
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build, asmparts, ovl0

HEAD = '        ORG     2FFAH\n        DW      3000H, PEND - 3000H, START\n        ORG     3000H\n'
SPREAD = 'RC      EQU     12\nRD      EQU     13\nR6      EQU     6\n' + HEAD + '''START:  LOAD    RD, ONE         ; a name in a part, further on
        LOAD    RC, TWO
        SEP     5
        PART    1
        DB      1
ONE:    LOAD    RD, MSG         ; ... and back
        LBR     TWO
        BR      ONE
        ENDP
MSG:    DB      'main',0
        PART    2
        DB      2
TWO:    LOAD    RD, LAST
        DW      $, ONE2
HERE2   EQU     $
        ENDP
        part    2 - 1           ; part 1 goes on; lower case, a sum
ONE2:   DB      'more of 1'
        ENDP
        IF      0
        PART    3
        DB      3
        ENDP
        ENDI
        PART    2
LAST:   LDI     LOW(HERE2)
        DS      300
        DB      'z'
TAIL2:  DS      7
        endp
        LBR     TWO
PEND:
VAR1:   DS      100
        PART    9
        DB      9
        ENDP
VAR2:   DS      10
        ORG     7700H
FAR:    DS      200
        END
'''
F254 = '        FILL    0AAH, 254\n'
def filled(n, size): return '        PART    %d\n' % n + F254 * (size // 254) + '        FILL    0BBH, %d\n' % (size % 254) + '        ENDP\n'
FULL = HEAD + 'START:  SEP     5\nPEND:\n' + filled(1, 4096) + '        END\n'
ONELINE = 'START:  SEP     5\nPEND:\n'
Q = 'PART / ENDP out of order, or ORG in a PART'
BAD = [('Q1', HEAD + ONELINE + '        PART 1\n        PART 2\n        ENDP\n        END\n', 'Q1.ASM 7: ' + Q),
       ('Q2', HEAD + ONELINE + '        ENDP\n        END\n', 'Q2.ASM 6: ' + Q),
       ('Q3', HEAD + ONELINE + '        PART 1\n        ORG 5D00H\n        ENDP\n        END\n', 'Q3.ASM 7: ' + Q),
       ('Q4', HEAD + ONELINE + '        PART 1\n        DB 1\n        END\n', 'Q4.ASM 8: ' + Q),
       ('Q5', HEAD + ONELINE + '        PART 0\n        END\n', 'Q5.ASM 6: a value out of range'),
       ('Q6', HEAD + ONELINE + '        PART 10\n        END\n', 'Q6.ASM 6: a value out of range'),
       ('Q7', HEAD + ONELINE + '        PART LATER\nLATER   EQU 1\n        END\n', 'Q7.ASM 6: a name defined only further on'),
       ('Q8', HEAD + ONELINE + '        PART 1\n        DB 1\n        LDI NOPE\n        ENDP\n        END\n', 'Q8.ASM 8: a name not defined'),
       ('BIG1', HEAD + ONELINE + '        PART 1\n        DB 1\n        ENDP\n' + filled(2, 4096 + 410) + '        END\n', 'Part 2 is 410 bytes too big'),
       ('BIG2', HEAD + ONELINE + '        DS 11264\n        PART 1\n        DB 1\n        ENDP\n        END\n', 'The main part is 1 bytes too big'),
       ('BIG3', HEAD + ONELINE + '        DS 20000\n        PART 1\n        DB 1\n        ENDP\n        END\n', 'The main part is 8737 bytes too big'),
       ('LONGNAME', SPREAD, '7 letters at most')]


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:15]]; ok &= not e

    tmp = tempfile.mkdtemp()                                # OVT: ovl0's IF PARTSEL blocks -> PART / ENDP
    parts = {'sq': 1, 'b': 2, 'a': 2}
    ovtc = os.path.join(HERE, '..', 'PLANS', 'overlays-step0', 'OVT.C')
    ovt, _, _ = ovl0.build(ovtc, parts, tmp)
    text, _ = ovl0.split(open(ovtc).read(), 'OVT', parts)
    ovtasm = re.sub(r'        IF      PARTSEL = (\d)\n        ORG     WINDOW\n(.*?)        ENDI\n', r'        PART    \1\n\2        ENDP\n', text, flags=re.S)
    e = []
    mac, _ = asmparts.assemble(ovtasm)
    for k, d in mac.items():
        f = 'OVT%s' % ('%d.OVL' % k if k else '.PRG')
        if d != ovt[f]: e.append('%s: %d bytes, step 0 %d' % (f, len(d), len(ovt[f])))
    spread, _ = asmparts.assemble(SPREAD.replace('2 - 1', '1'))
    full, _ = asmparts.assemble(FULL)
    if sorted(mac) != [0, 1, 2] or sorted(spread) != [0, 1, 2, 9] or len(full[1]) != 4096: e.append('%r %r %d' % (sorted(mac), sorted(spread), len(full[1])))
    report('asmparts.py (a18, parts from its listing): step 0\'s files for OVT', e)

    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 32768
    cf, e2k, st = P1.installed(mem, n)
    def put(m):
        b = os.path.join(m, 'BIN'); os.makedirs(b, exist_ok=True)
        for p in ('ASM', 'CD', 'TYPE'): open(os.path.join(b, p + '.PRG'), 'wb').write(build.prg(p.lower()))
        d = os.path.join(m, 'SRC'); os.mkdir(d); os.mkdir(os.path.join(d, 'SUB'))
        for f, x in [('OVT', ovtasm), ('SPREAD', SPREAD), ('SUB/S', SPREAD), ('FULL', FULL), ('PLAIN', HEAD + ONELINE + '        END\n')] + [(a, x) for a, x, _ in BAD]:
            open(os.path.join(d, f + '.ASM'), 'w').write(x)
        for f in ('BIG1.PRG', 'BIG11.OVL', 'OVT1.OVL'): open(os.path.join(d, f), 'wb').write(b'old')
    img, _ = P2.mac(V.image(cf, n), put)
    P1.load_image(cf, img)
    cmds = ['ASM OVT', 'OVT', 'ASM SPREAD', 'ASM -l SPREAD > L.LST', 'ASM -o OTHER.PRG SPREAD', 'ASM SUB/S', 'ASM FULL', 'ASM PLAIN'] + \
           ['ASM ' + a for a, _, _ in BAD]
    later = [('LTOS> ', b'CD SRC\r')] + [('/SRC> ', x.encode() + b'\r') for x in cmds + ['MON']]
    b = V.Elf2K(cf, keys=b'', later=later)
    b.rtc = P3.clock()
    stat, at = [], []
    f0 = b.u.feed
    def feed():
        k = len(b.u.later)
        f0()
        if len(b.u.later) < k: stat.append(b.c.M[0x033F]); at.append((time.time(), later[len(stat) - 1][1]))
    b.u.feed = feed
    s = b.boot_rom(3_000_000_000_000)
    t = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', b.text().replace('\r', ''))
    if v:
        print(t[-9000:])
        for (a, _), (z, c) in zip(at, at[1:]): print('%5.1f s before %s' % (z - a, c))
    out = re.split(r'(?m)^LTOS /SRC> ', t)[1:]
    res = dict((c, (out[k].partition('\n')[2] if k < len(out) else '', stat[k + 2] if k + 2 < len(stat) else None)) for k, c in enumerate(cmds))
    got = {}
    def rd(m):
        d = os.path.join(m, 'SRC')
        for r, _, fs in os.walk(d):
            for f in fs:
                if f.endswith(('.PRG', '.OVL', '.LST')): got[os.path.relpath(os.path.join(r, f), d)] = open(os.path.join(r, f), 'rb').read()
    P2.mac(V.image(cf, n), rd)

    def same(name, want, cmd):
        e = [] if s == 'stop' else ['the end: %s' % s]
        for k, d in want.items():
            f = name + ('%d.OVL' % k if k else '.PRG'); g = got.get(f)
            if g != d: e.append('%s: %r bytes, want %d; first difference %s' % (f, g and len(g), len(d), next((i for i in range(min(len(g or b''), len(d))) if g[i] != d[i]), None)))
            line = 'Saved %s: %d of 4096 bytes' % (f, len(d)) if k else 'Saved %s: %d bytes' % (f, len(d))
            if cmd and line not in res[cmd][0]: e.append('%r not in %r' % (line, res[cmd][0]))
        extra = sorted(x for x in got if re.fullmatch(re.escape(name) + r'\d\.OVL', x) and int(x[-5]) not in want)
        if extra: e.append('too many: %r' % extra)
        if cmd and res[cmd][1] != 0: e.append('$? %r' % res[cmd][1])
        return e
    report('ASM OVT: OVT.PRG, OVT1.OVL, OVT2.OVL the Mac\'s, byte for byte (an old OVT1.OVL replaced)', same('OVT', mac, 'ASM OVT'))
    r = res['OVT'][0]
    want = ('A ', 'B <1>16', 'C <1>0 <1>1 <1>4 <1>9 <1>16', 'E')
    report('OVT runs with them', [] if all(w in r for w in want) else [repr(r)])
    e = same('SPREAD', spread, 'ASM SPREAD')
    if 'The main part: %d of 11264 bytes, with its variables.' % (len(spread[0]) - 6 + 110) not in res['ASM SPREAD'][0]: e.append(repr(res['ASM SPREAD'][0]))
    report('SPREAD: a part in several places, names both ways, DS at the end, IF 0, buffers past the window', e)
    e = same('OTHER', spread, 'ASM -o OTHER.PRG SPREAD') + same('SUB/S', spread, 'ASM SUB/S') + same('FULL', full, 'ASM FULL')
    report('-o OTHER.PRG (OTHER1.OVL), SUB/S (SUB/S1.OVL), a part of exactly 4096 bytes', e)
    e = []
    lst = got.get('L.LST', b'').decode('latin1').replace('\r', '').split('\n')
    for w in (r'5C00 01 +DB      1$', r'5C01 F830\w{4}  ONE:', r'5C00 02 +DB      2$', r'5C00 09 +DB      9$', r' {15} +DB      3$'):
        n_ = sum(1 for l in lst if re.match(w, l))
        if n_ != 1: e.append('%s: %d lines' % (w, n_))
    report('-l: each line once, a part\'s at its own address', e)
    r = res['ASM PLAIN']
    report('no parts: nothing said of them, one file', [] if r[1] == 0 and 'art' not in r[0].replace('Part', 'art') and not [x for x in got if re.match(r'PLAIN\d', x)] else [repr(r)])
    e = []
    for a, _, w in BAD:
        body, rc = res['ASM ' + a]
        if body.count(w) != 1 or 'nothing saved' not in body or rc != 1: e.append('%s: %r $? %r (want %r)' % (a, body[-200:], rc, w))
        for f, d in got.items():
            if re.fullmatch(a + r'\d?\.(PRG|OVL)', f) and d != b'old': e.append('%s made all the same' % f)
    if got.get('BIG1.PRG') != b'old' or got.get('BIG11.OVL') != b'old': e.append('the old files of BIG1 are gone')
    report('each mistake said once, $? 1, nothing saved, old files left', e)
    rc, _ = P2.fsck_free(V.image(cf, n))
    report('fsck_msdos: the card clean', ['fsck_msdos: %d' % rc] if rc else [])
    print('\nASM PARTS: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
