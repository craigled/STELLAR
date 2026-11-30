# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""The web BIOS (webbios.asm) against the real Elf2K ROM: the same LTOS sessions, the same screens and cards.

LTOS on the web cannot use Spare Time Gizmos' ROM, so webbios.asm stands in for it: our own code for the BIOS
calls LTOS uses (F_BOOT F_TYPE F_READ F_MSG F_INPUTL F_IDEREAD F_INITCALL) at the ROM's addresses. Each session
below runs twice - once on the real ROM, once on the web BIOS - from the same card, and must give exactly the
same text on the terminal, the same card afterwards, and the same ending:

  * commands and their output: VER, DIR, HELP (its '-- more' answered), TYPE, ECHO > a file, scripts with
    functions / case / $( ) / RAWK, line editing at the prompt (Backspace, Ctrl-C), TIME, DATE
  * a STELLAR app (STELLAR.PRG loads the firmware, the app prints and halts; STELLAR's way back is F_BOOT, which
    loads the kernel again) and the prompt after it
  * MON: the ROM's monitor at $8003 (the web BIOS has none - both stop there)
  * RCBASIC's BIOS calls (F_MUL16 F_DIV16 F_ATOI F_HEXIN F_UINTOUT F_INTOUT F_LTRIM F_ISALPHA F_ISALNUM F_IDNUM
    F_FINDTKN F_INPUT), each called on both with the same registers and memory (about 650 cases): the same
    registers back that RCBASIC uses, the same memory

    python3 LTOS/verify_webbios.py [-v]
"""
import os, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, '..', 'SC'))
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase3 as P3
import verify_redir as R
import verify_sh4 as SH4
import build

HELLO_SC = b'void main() { print("Hello from a STELLAR app.\\r\\n"); }\n'


def webbios():
    m, s = build.assemble('webbios')
    img = bytearray(b'\xFF' * 0x8000)
    for a, b in m.items(): img[a - 0x8000] = b
    return bytes(img)


class WebElf2K(V.Elf2K):
    """The simulator's Elf2K with the web BIOS where the ROM was."""
    BIOS = None
    def __init__(s, cf, keys=b'', later=()):
        super().__init__(cf, keys=keys, later=later)
        s.c.M[0x8000:0x10000] = WebElf2K.BIOS


def hello_stl():
    import scc
    d = tempfile.mkdtemp()
    p = os.path.join(d, 'hello.sc'); open(p, 'wb').write(HELLO_SC)
    c, em, labels, data = scc.compile_file(p)
    scc.write_lst(p, p.replace('.sc', '.lst'), c, em, labels, data)
    return build.stl_of(open(p.replace('.sc', '.lst')).read())


def run(cls, img, later, stop=0x8003):
    cf = V.CV.CF(sectors=16384); P1.load_image(cf, img)
    b = cls(cf, later=later); b.rtc = P3.clock()
    c = b.c
    c.R[2] = 0x7EF0; c.X = 2; c.R[0xE] = 0x0100; c.R[3] = 0xFF00; c.P = 3
    st = b.run(900_000_000, stop=stop)
    return st, b.text(), V.image(cf, 16384)


def bios_call(cls, addr, regs, d=0, mem=None, keys=b''):
    """A BIOS call on the simulated Elf2K: LDI d / ADI or SMI 0 (DF) / SEP R4 / DW addr / IDL at the monitor's
    CALL stub, the registers and memory given -> D, DF, R7-RF, $6000-$61FF, what it printed."""
    b = cls(V.CV.CF(sectors=64), keys=keys)
    c, M = b.c, b.c.M
    for a, bs in (mem or {}).items(): M[a:a + len(bs)] = bs
    M[V.STUB:V.STUB + 8] = bytes([0xF8, d, 0xFC, 0x00, 0xD4, addr >> 8, addr & 0xFF, 0x00])
    for r, v in regs.items(): c.R[r] = v
    c.R[2] = 0x7EF0; c.X = 2; c.R[6] = V.STUB; c.R[3] = 0xFF3F; c.P = 3
    st = b.run(20_000_000)
    out = {'st': st, 'D': c.D, 'DF': c.DF, 'mem': bytes(M[0x6000:0x6200]), 'tty': b.text()}
    for r in range(7, 16): out['R%X' % r] = c.R[r]
    return out


def bios_cases():
    """(name, address, registers, memory, D, keys, what must match) - RCBASIC's calls."""
    import random
    rnd = random.Random(7)
    def R(**kw):
        b = {r: 0x1111 * r for r in range(7, 16)}
        for k, v in kw.items(): b[int(k[1:], 16)] = v
        return b
    tab = (bytes([ord('+') | 0x80]) + b'<' + bytes([ord('=') | 0x80, ord('<') | 0x80]) + b'PRIN' + bytes([ord('T') | 0x80]) +
           b'LE' + bytes([ord('T') | 0x80]) + b'GOT' + bytes([ord('O') | 0x80]) + b'T' + bytes([ord('O') | 0x80]) + b'LEN' +
           bytes([ord('(') | 0x80]) + b'\0')
    keep = ['R7', 'R8', 'R9', 'RA', 'RB', 'RC']
    out = []
    for a, b in [(1234, 56), (65535, 65535), (0, 5), (300, 300)] + [(rnd.randrange(65536), rnd.randrange(65536)) for _ in range(8)]:
        out.append(('F_MUL16 %d*%d' % (a, b), 0xFF30, R(RF=a, RD=b), {}, 0, b'', ['RB', 'R7', 'R8', 'R9', 'RA']))
    for a, b in ([(1234, 56), (65535, 7), (5, 9), (100, 0), (65535, 40000), (65535, 1), (40000, 65535), (0, 3)] +
                 [(rnd.randrange(65536), rnd.randrange(1, 65536)) for _ in range(8)] + [(rnd.randrange(65536), rnd.randrange(1, 300)) for _ in range(6)]):
        out.append(('F_DIV16 %d/%d' % (a, b), 0xFF33, R(RF=a, RD=b), {}, 0, b'', ['RB', 'RF', 'DF', 'D', 'R7', 'RA', 'RC']))
    for t in [b'123 X', b'0', b'65535', b'-45', b'7A', b'', b'40000Z', b'99999', b'-', b'-X', b' 5'] + [str(rnd.randrange(70000)).encode() + b';' for _ in range(5)]:
        out.append(('F_ATOI %r' % t, 0xFF5D, R(RF=0x6000), {0x6000: t + b'\0'}, 0, b'', ['RD', 'RF', 'DF'] + keep))
    for t in [b'1F,', b'ffff', b'G', b'12345', b'aBcD)', b'0', b'']:
        out.append(('F_HEXIN %r' % t, 0xFF45, R(RF=0x6000), {0x6000: t + b'\0'}, 0, b'', ['RD', 'RF', 'DF'] + keep))
    for v in [0, 7, 10, 1234, 32767, 32768, 65535, 40000, 100, 9999] + [rnd.randrange(65536) for _ in range(6)]:
        for n, a in (('F_UINTOUT', 0xFF60), ('F_INTOUT', 0xFF63)):
            out.append(('%s %d' % (n, v), a, R(RF=0x6100, RD=v), {}, 0, b'', ['RF', 'RD', 'mem'] + keep))
    for t in [b'   AB', b'X', b'\t Y', b'', b'  ', b' \t\t Q']:
        out.append(('F_LTRIM %r' % t, 0xFF15, R(RF=0x6000), {0x6000: t + b'\0'}, 0, b'', ['RF', 'DF', 'RD', 'R7', 'RB', 'RC']))
    for c in range(256):
        out.append(('F_ISALPHA $%02X' % c, 0xFF72, R(), {}, c, b'', ['DF', 'D', 'R7', 'RD', 'RF']))
        out.append(('F_ISALNUM $%02X' % c, 0xFF78, R(), {}, c, b'', ['DF', 'D', 'R7', 'RD', 'RF']))
    for t in [b'12 ', b'$1F', b'0x', b'A1', b'-5', b'5A', b'9', b'1F ', b'1FH', b'12H', b'ABH', b'0', b'12;', b'12A', b'1fh',
              b'12h ', b'', b' 1', b'12.5', b'7H7', b'3[', b'3{', b'10G', b'0FFH', b'99E', b'9E2', b'1E)']:
        out.append(('F_IDNUM %r' % t, 0xFF7B, R(RF=0x6000), {0x6000: t + b'\0'}, 0, b'', ['DF', 'RF', 'RD', 'R7', 'RB', 'RC', 'D?']))
    for t in [b'PRINT X', b'LET', b'GOTOX', b'print', b'LETTER', b'XYZ', b'PR', b'<=3', b'<3', b'+', b'LEN(A$)', b'TO 5', b'TOP', b'', b'Print', b'GO', b'<']:
        out.append(('F_FINDTKN %r' % t, 0xFF6F, R(RF=0x6000, R7=0x6100), {0x6000: t + b'\0', 0x6100: tab}, 0, b'', ['DF', 'D', 'RF', 'R7', 'RD', 'RC', 'RB']))
    for k in [b'HELLO\r', b'AB\x08C\r', b'\x08\x08X\r', b'AB\x03', b'x' * 300 + b'\r', b'\r', b'A\tB\r']:
        out.append(('F_INPUT %r' % k[:12], 0xFF0F, R(RF=0x6000, RE=0x0100), {}, 0, k, ['DF', 'RF', 'RC', 'RD', 'mem', 'tty', 'R7', 'RB']))
    return out


def main():
    ok = True
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    WebElf2K.BIOS = webbios()
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e]; ok &= not e

    R.TEXTS.update(SH4.FILES)
    R.TEXTS['T.SH'] = b'echo "Testing the batch feature"\necho 1\necho 2\nexit\n'
    R.TEXTS['HI.STL'] = hello_stl()
    cf = R.card(mem)
    img = V.image(cf, 16384)

    P = 'LTOS> '
    cmds = ['VER', 'DIR', 'DIR -t /', 'TYPE LIST.TXT', 'ECHO hi there > X.TXT', 'TYPE X.TXT', 'T', 'F4 one two',
            'C one two', 'ECHO abcd\b\b\bxyz', 'nonsense\x03', 'TIME', 'DATE', 'HELP SCRIPTS', 'HI', 'VER']
    later = []
    for k in cmds:
        later.append((P, (k + ('' if k.endswith('\x03') else '\r')).encode('latin1')))
        if k == 'HI': P = 'Hello from a STELLAR app.'      # (then the kernel again, and its prompt)
        else: P = 'LTOS> '
    later.insert(3, ('LTOS> ', b'HELP\r')); later.insert(4, ('-- more', b'q'))
    later.append(('LTOS> ', b'MON\r'))
    e = []
    cases = bios_cases()
    for name, addr, regs, mem, d, keys, want in cases:
        a = bios_call(V.Elf2K, addr, dict(regs), d, mem, keys); w = bios_call(WebElf2K, addr, dict(regs), d, mem, keys)
        want = [k for k in want if k != 'D?'] + (['D'] if 'D?' in want and not a['DF'] else [])   # (D: only for a number)
        bad = [k for k in want if a[k] != w[k]] + (['the ending'] if a['st'] != w['st'] else [])
        if bad: e.append('%s: %s' % (name, ', '.join(bad)))
    report('RCBASIC\'s BIOS calls, %d cases on the ROM and on the web BIOS: the same results' % len(cases), e[:12])

    rom = run(V.Elf2K, img, list(later))
    web = run(WebElf2K, img, list(later))
    e = []
    if rom[0] != 'stop': e.append('the real ROM: %s, %r' % (rom[0], rom[1][-300:]))
    if web[0] != rom[0]: e.append('the web BIOS: %s, %r' % (web[0], web[1][-300:]))
    if web[1] != rom[1]:
        i = next((i for i in range(min(len(web[1]), len(rom[1]))) if web[1][i] != rom[1][i]), min(len(web[1]), len(rom[1])))
        e.append('the screens part at character %d: ROM %r, web %r' % (i, rom[1][max(0, i - 80):i + 80], web[1][max(0, i - 80):i + 80]))
    if web[2] != rom[2]: e.append('the cards differ afterwards')
    for w in ('Testing the batch feature', 'hello world args 1', 'Hello from a STELLAR app.', 'gamma', 'xyz'):
        if w not in rom[1]: e.append('the session never showed %r' % w)
    if '-v' in sys.argv: print(web[1])
    report('%d commands (HELP paged, a script, functions, RAWK, Backspace, Ctrl-C, a STELLAR app and back, '
           'MON): the web BIOS gives the real ROM\'s screen (%d characters) and card' % (len(cmds) + 2, len(rom[1])), e)

    # the web BIOS's own monitor stand-in at $8003: says so, a key boots LTOS again
    cf2 = V.CV.CF(sectors=16384); P1.load_image(cf2, img)
    b = WebElf2K(cf2, later=[('LTOS> ', b'MON\r'), ('start LTOS again', b'x'), ('LTOS> ', b'VER\r')]); b.rtc = P3.clock()
    c = b.c; c.R[2] = 0x7EF0; c.X = 2; c.R[0xE] = 0x0100; c.R[3] = 0xFF00; c.P = 3
    b.run(300_000_000)
    t = b.text(); e = []
    if 'ROM monitor is not part of the web version' not in t or t.count('LTOS> ') < 2 or 'Kernel:' not in t.split('start LTOS again')[-1]:
        e.append(repr(t[-400:]))
    report('MON on the web: no monitor, a key boots LTOS again (VER after it)', e)

    print('\nWEB BIOS: %s' % ('ALL PASS' if ok else 'FAILURES'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
