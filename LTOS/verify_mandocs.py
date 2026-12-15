# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""The example programs in /MAN's programming manuals (SC.MAN, CC.MAN, MAKE.MAN), each compiled and run: every
block that starts "  Example n: NAME.SC" (or .C), its code between two "  ----" lines (indented 4), then "  It
shows:" and the output (indented 4, to a blank line). .SC: tsc (SC's compiler, byte for byte) and run on STELLAR
V0061.37; .C: tsn (CC's) and run as 1802 code. A "  Keys: ..." line after the code gives what is typed (\\r: Enter).

    python3 LTOS/verify_mandocs.py [-v] [manual ...]
"""
import os, re, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'SC')); sys.path.insert(0, os.path.join(HERE, '..', 'Firmware-Math'))
import tsc, tsn, tsn_verify as TV


def examples(text):
    ls = text.replace('\r', '').split('\n')
    i = 0
    while i < len(ls):
        m = re.match(r'  Example \d+: (\S+)$', ls[i])
        if not m: i += 1; continue
        name = m.group(1); i += 1
        assert ls[i] == '  ----', name
        i += 1; code = []
        while ls[i] != '  ----': code.append(ls[i][4:]); i += 1
        i += 1; keys = b''
        if ls[i].startswith('  Keys: '): keys = ls[i][8:].encode().decode('unicode_escape').encode('latin-1'); i += 1
        assert ls[i] == '  It shows:', name
        i += 1; out = []
        while i < len(ls) and ls[i].startswith('    '): out.append(ls[i][4:]); i += 1
        yield name, '\n'.join(code) + '\n', keys, out


def main():
    v = '-v' in sys.argv
    only = [a.upper() for a in sys.argv[1:] if not a.startswith('-')]
    ok, n = True, 0
    tmp = tempfile.mkdtemp()
    for man in ('SC.MAN', 'CC.MAN', 'CC2.MAN', 'MAKE.MAN'):
        p = os.path.join(HERE, 'man', man)
        if not os.path.exists(p) or (only and man not in only): continue
        text = open(p).read()
        for l in text.split('\n'):
            if len(l) > 76: print('%s: a line over 76: %r' % (man, l)); ok = False
        for name, src, keys, want in examples(text):
            n += 1
            try:
                if name.endswith('.SC'): got, _ = TV.run_stl(tsc.compile_text(src), keys)
                else:
                    prg, _ = tsn.assemble(tsn.compile_text(src), os.path.join(tmp, name.split('.')[0]))
                    got, _ = TV.run_native(prg, keys, cap=300_000_000)
            except tsc.Error as e: got = 'COMPILE ERROR line %s: %s' % (e.line, e.msg)
            got_lines = (got or '').replace('\r', '').rstrip('\n').split('\n')
            good = [l.rstrip() for l in got_lines] == [l.rstrip() for l in want]
            print('%-9s %-12s %s' % (man, name, 'OK' if good else 'FAIL'))
            if not good or v:
                print('    got:  %r\n    want: %r' % (got_lines, want))
            ok &= good
    print('\nthe manuals\' %d examples: %s' % (n, 'ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
