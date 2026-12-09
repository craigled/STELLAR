# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""RCBASIC.PRG (Mike Riley's Rc/Basic L2, under LTOS) on the simulated Elf2K: direct mode, a stored program
(FOR/NEXT, GOSUB, IF, strings, arrays, DATA/READ), SAVE to the card and LOAD back (the file read by the Mac too),
LOAD of a file that is not there (an error, BASIC still running), Esc stopping a running program, BYE back to LTOS.

    python3 LTOS/verify_rcbasic.py [-v]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build

PROG = ['10 REM SQUARES',
        '20 FOR I=1 TO 5',
        '30 PRINT I*I;" ";',
        '40 NEXT I',
        '50 PRINT',
        '60 GOSUB 200',
        '70 A$="HELLO"+" WORLD"',
        '80 PRINT A$;" ";LEN(A$);" ";LEFT$(A$,4)',
        '90 DIM B(4)',
        '100 FOR I=0 TO 4: B(I)=I*10: NEXT I',
        '110 PRINT B(3)+B(4)',
        '120 READ X,Y: PRINT X-Y',
        '130 IF Y<X THEN PRINT "BIGGER"',
        '140 END',
        '200 PRINT "SUB ";7/2;" ";1-32767',
        '210 RETURN',
        '300 DATA 50,8']
WANT_RUN = ['1 4 9 16 25', 'SUB 3 -32766', 'HELLO WORLD 11 HELL', '70', '42', 'BIGGER']


SPROG = ['NEW', '10 A$="AB"', '20 A$=A$+"C": PRINT A$', '30 B$=A$: A$=A$+"D": PRINT A$;" ";B$',
         '40 A$=LEFT$(A$,2): PRINT A$', '50 DIM C(3): C(0)=3: C(1)=1000: C(1)=7: PRINT C(0);" ";C(1)',
         '60 I=0: F=FRE(): FOR I=1 TO 200: A$=A$+"X": A$=LEFT$(A$,2): NEXT I: PRINT A$;" ";FRE()-F',
         '70 B$=B$: PRINT B$', 'RUN']
WANT_STR = ['ABC', 'ABCD ABC', 'AB', '3 7', 'AB 0', 'ABC']


TTXT = b'#1\r\nAA\r\n#2\r\nBB\r\nCC\r\n#3\r\nDD\r\n'
LTXT = b'PP\nQQ\nRR\n'                                   # NANO's way: LF only
TPROG = ['NEW', '10 TYPE "/D/T.TXT",2', '20 PRINT "X":TYPE 3:TYPE 1', '30 TYPE "/D/T.TXT",0:PRINT "Y"', '40 TYPE "/D/T.TXT"',
         '50 TYPE "/D/L.TXT"']
WANT_TYPE = ['BB', 'CC', 'X', 'DD', 'AA', 'Y', '#1', 'AA', '#2', 'BB', 'CC', '#3', 'DD', 'PP', 'QQ', 'RR']


def prg():
    mem, _ = build.assemble('rcbasic')
    hdr = bytes(mem[a] for a in range(0x2FFA, 0x3000))
    n = hdr[2] << 8 | hdr[3]
    return hdr + bytes(mem.get(0x3000 + i, 0) for i in range(n))


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 16384
    cf, e2k, st = P1.installed_full(mem, n)
    code = prg()
    def put(m):
        open(os.path.join(m, 'RCBASIC.PRG'), 'wb').write(code)
        os.makedirs(os.path.join(m, 'D'), exist_ok=True)
        open(os.path.join(m, 'D', 'T.TXT'), 'wb').write(TTXT)
        open(os.path.join(m, 'D', 'L.TXT'), 'wb').write(LTXT)
    img, _ = P2.mac(V.image(cf, n), put)
    P1.load_image(cf, img)
    b_ = lambda x: ('>', x.encode() + b'\r')
    later = [('LTOS> ', b'RCBASIC\r'), b_('PRINT 2+3*4'), b_('A=10'), b_('PRINT A*A-1')]
    later += [b_(l) for l in PROG] + [b_('RUN'), b_('SAVE "SQ.BAS"'), b_('NEW'), b_('LIST'), b_('LOAD "SQ.BAS"'),
                                       b_('LIST 20'), b_('RUN'), b_('LOAD "NOPE.BAS"'), b_('PRINT 99'),
                                       b_('10 PRINT "LOOP"'), b_('20 GOTO 10'), b_('RUN'), ('LOOP', b'\x1b'),
                                       b_('PRINT 123')] + [b_(l) for l in SPROG] + [b_(l) for l in TPROG] + [b_('RUN')] + \
             [b_('NEW')] + [b_('%d PRINT "%s"' % (10 * k + 10, 'M' * 240)) for k in range(32)] + [b_('PRINT 7'), b_('LIST 10'),
              b_('BYE'), ('LTOS> ', b'DIR SQ.BAS\r'), ('LTOS> ', b'MON\r')]
    b = V.Elf2K(cf, keys=b'', later=later)
    b.rtc = P3.clock()
    s = b.boot_rom(12_000_000_000)
    t = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', b.text().replace('\r', ''))
    if v: print(t[-3000:])
    got = {}
    P2.mac(V.image(cf, n), lambda m: got.update(sq=open(os.path.join(m, 'SQ.BAS'), 'rb').read()
                                                  if os.path.exists(os.path.join(m, 'SQ.BAS')) else None))
    lines = [l.strip() for l in t.split('\n')]
    def after(cmd, k=1):
        i = next((j for j, l in enumerate(lines) if l.endswith(cmd)), None)
        return lines[i + 1:i + 1 + k] if i is not None else ['(%s not seen)' % cmd]

    e = []
    if s != 'stop': e.append('the end: %s %r' % (s, t[-300:]))
    if 'RC/Basic L2' not in t: e.append('no banner: %r' % t[-500:])
    if after('PRINT 2+3*4') != ['14']: e.append('PRINT 2+3*4: %r' % after('PRINT 2+3*4'))
    if after('PRINT A*A-1') != ['99']: e.append('PRINT A*A-1: %r' % after('PRINT A*A-1'))
    report('RCBASIC starts; direct mode', e)

    e = []
    runs = [i for i, l in enumerate(lines) if l.endswith('>RUN') or l == 'RUN']
    for k, i in enumerate(runs[:2]):
        out = [re.sub(r'\s+', ' ', l).strip() for l in lines[i + 1:i + 1 + len(WANT_RUN)]]
        if out != WANT_RUN: e.append('RUN %d: %r, wanted %r' % (k + 1, out, WANT_RUN))
    if len(runs) < 2: e.append('RUN seen %d times' % len(runs))
    report('a program: FOR/NEXT, GOSUB, strings, LEN/LEFT$, DIM, DATA/READ, IF; again after SAVE, NEW, LOAD', e)

    e = []
    if not got.get('sq') or b'SQUARES' not in got['sq']: e.append('SQ.BAS on the card: %r' % (got.get('sq') or b'')[:40])
    if not any('20' in l and 'FOR' in l for l in after('LIST 20', 2)): e.append('LIST 20 after LOAD: %r' % after('LIST 20', 2))
    nope = after('LOAD "NOPE.BAS"', 2)
    if not any('rror' in l or 'ERR' in l.upper() for l in nope): e.append('LOAD "NOPE.BAS": %r' % nope)
    if after('PRINT 99') != ['99']: e.append('still in BASIC after the bad LOAD: %r' % after('PRINT 99'))
    report('SAVE "SQ.BAS" to the card (the Mac reads it), LOAD it back; LOAD of no file: an error, BASIC goes on', e)

    e = []
    if after('PRINT 123') != ['123']: e.append('after Esc: %r' % after('PRINT 123'))
    if 'SQ      BAS' not in t and 'SQ.BAS' not in t.split('BYE')[-1]: e.append('BYE, DIR: %r' % t.split('BYE')[-1][:300])
    report('Esc stops a running program; BYE goes back to LTOS', e)
    e = []
    i = max(j for j, l in enumerate(lines) if l.endswith('RUN'))
    out = [l for l in lines[i + 1:i + 1 + len(WANT_TYPE)]]
    if out != WANT_TYPE: e.append('TYPE: %r, wanted %r' % (out, WANT_TYPE))
    if '\nPP\r\nQQ\r\nRR\r\n' not in b.text(): e.append('LF-only file: no CR before each LF')
    report('TYPE "/D/T.TXT",n prints part n; TYPE n the file named last; ,0 names it; no part: all of it; a LF-only file (as NANO saves) gets CR LF', e)

    e = []
    i = next((j for j, l in enumerate(lines) if l.endswith(SPROG[-2])), None)
    i = next((j for j in range(i, len(lines)) if lines[j].endswith('RUN')), None) if i is not None else None
    out = [re.sub(r'\s+', ' ', l).strip() for l in lines[i + 1:i + 1 + len(WANT_STR)]] if i is not None else ['(not seen)']
    if out != WANT_STR: e.append('strings: %r, wanted %r' % (out, WANT_STR))
    report('A$=A$+"C" (the old string freed after, not before); B$ sharing A$ kept; A(0)=3 no "string"; no leak', e)

    e = []
    full = t.count('ERROR:10')
    if not 5 <= full <= 20: e.append('ERROR:10 seen %d times (the 240-character lines that did not fit)' % full)
    if after('PRINT 7') != ['7']: e.append('after memory ran out: %r' % after('PRINT 7'))
    if not any(l.startswith('10 PRINT "MMM') for l in after('LIST 10')): e.append('LIST 10: %r' % after('LIST 10'))
    report('lines past BASIC\'s memory: ERROR:10, and BASIC goes on with what fitted', e)
    print('RCBASIC: ALL PASS' if ok else 'RCBASIC: FAILURES')
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
