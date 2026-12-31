# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""MAN in the simulator: a manual, one in parts and a HELP page written to files (> name) and checked against the
files they come from; the viewer on the screen (its status line, PgDn, End, a find, a find in the next part, a find
that fails, Esc), from another folder; a name with no manual or help page; MAN alone: every manual in /MAN, in order, with its title and its number of parts, on
the screen (a page at a time) and in a file.

    python3 LTOS/verify_man.py [-v]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build


def text_of(d):
    """As MAN puts a file out to a file: CR dropped, a LF after the last line."""
    d = d.replace(b'\r', b'')
    return d if d.endswith(b'\n') else d + b'\n'


def help_page(name):
    for r in build.help_records():
        if r[0] != 'h' and name in r[1]:
            return (r[2] + '\n\n' + ''.join(l + '\n' for l in r[3])).encode()


def the_list(mans):
    """What MAN alone shows: a line for each manual (NAME2.MAN ... with NAME.MAN)."""
    names = sorted(f[:-4] for f in mans)
    out = ['The manuals (MAN name shows one):']
    for n in names:
        if n[-1] in '23456789' and n[:-1] in names: continue
        k = 1
        while k < 9 and n + str(k + 1) in names: k += 1
        first = mans[n + '.MAN'].decode().replace('\r', '').split('\n')[0][:62]
        out.append('  %-12s%s%s' % (n, first.split(' - ', 1)[-1], '  (%d parts)' % k if k > 1 else ''))
    return out + ['A command with no manual: MAN name shows its HELP page.']


def main():
    ok = True
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    PRG = build.prg('man')
    MANS = {f: open(os.path.join(HERE, 'man', f), 'rb').read() for f in os.listdir(os.path.join(HERE, 'man'))}
    cf, e2k, st = P1.installed_full(mem, 16384)
    def put(m):
        os.makedirs(os.path.join(m, 'BIN'), exist_ok=True); os.makedirs(os.path.join(m, 'MAN'), exist_ok=True)
        os.makedirs(os.path.join(m, 'DOCS'), exist_ok=True)
        open(os.path.join(m, 'BIN', 'MAN.PRG'), 'wb').write(PRG)
        for f, d in MANS.items(): open(os.path.join(m, 'MAN', f), 'wb').write(d.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n'))
        for nm, d in build.help_dats() + [(b'HELP    IDX', build.help_idx())]:
            n = nm.decode()
            open(os.path.join(m, n[:8].strip() + '.' + n[8:]), 'wb').write(d)
    img, _ = P2.mac(V.image(cf, 16384), put)
    P1.load_image(cf, img)
    nano = text_of(MANS['NANO.MAN']).split(b'\n')[:-1]
    n = len(nano)
    k = next(i for i, l in enumerate(nano) if b'CUT, COPY' in l.upper() and i > 0)
    L = lambda i: ' line %d of %d' % (i, n)
    steps = [('LTOS> ', b'MAN ltwriter > O1.OUT\r'), ('LTOS> ', b'MAN LTPLAN > O2.OUT\r'), ('LTOS> ', b'MAN uniq > O3.OUT\r'),
             ('LTOS> ', b'MAN LTPSYNC > O4.OUT\r'), ('LTOS> ', b'MAN NOSUCH\r'), ('LTOS> ', b'MAN\r'), ('LTOS> ', b'MAN > O5.OUT\r'),
             ('LTOS> ', b'CD DOCS\r'), ('LTOS /DOCS> ', b'MAN NANO\r'),
             (L(1), b' '), (L(23), b'\x1b[F'), (L(n - 22), b'/zzqqxx\r'),
             ('   Not found  ', b'\x1b[H'), (L(1), b'/cut, copy\r'), (L(k + 1), b'?'), ('Any key: back', b' '), (L(k + 1), b'\x11'),
             ('LTOS /DOCS> ', b'MAN LTPLAN\r'), (' part 1/2  line 1 of ', b'/LTPSYNC\r'), (' part 2/2  line ', b'\x11'),
             ('LTOS /DOCS> ', b'CD /\r'), ('LTOS> ', b'MON\r')]
    b = V.Elf2K(cf, keys=b'', later=steps); b.rtc = P3.clock()
    st = b.boot_rom(12_000_000_000)
    t = b.text()
    if '-v' in sys.argv: print(re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', ' ', t)[-4000:])
    _, got = P2.mac(V.image(cf, 16384), lambda m: {f[:-4]: open(os.path.join(m, f), 'rb').read()
                                                   for f in os.listdir(m) if f.endswith('.OUT')})
    e = []
    if st != 'stop': e.append('the session did not end: %s' % st)
    for k, want in [('O1', text_of(MANS['LTWRITER.MAN'])), ('O2', text_of(MANS['LTPLAN.MAN']) + text_of(MANS['LTPLAN2.MAN'])),
                    ('O3', help_page('UNIQ')), ('O4', help_page('LTPSYNC'))]:
        if got.get(k) != want:
            g = got.get(k) or b''
            i = next((j for j in range(min(len(g), len(want))) if g[j] != want[j]), min(len(g), len(want)))
            e.append('%s: %d bytes, want %d; first difference at %d: %r / %r' % (k, len(g), len(want), i, g[i:i + 40], want[i:i + 40]))
    if 'No manual or help page for NOSUCH' not in P2.session_out(t, 'MAN NOSUCH\r'): e.append('MAN NOSUCH: %r' % P2.session_out(t, 'MAN NOSUCH\r'))
    want = the_list(MANS)
    s = [l.rstrip() for l in P2.session_out(t, 'MAN\r').replace('\r', '').split('\n') if l.strip()]
    if s != want: e.append('MAN alone: %r, want %r' % (s, want))
    s = (got.get('O5') or b'').decode('latin-1').replace('\r', '').split('\n')[:-1]
    if s != want: e.append('MAN > O5.OUT: %r' % s)
    if any(len(l) > 79 for l in want): e.append('a line over 79')
    print('\n'.join('    ' + l for l in want))
    nano = text_of(MANS['NANO.MAN']).split(b'\n')[:-1]
    n = len(nano)
    want_end = ' line %d of %d' % (n - 22, n)
    if want_end not in t: e.append('End: no %r on the status line' % want_end)
    k = next(i for i, l in enumerate(nano) if b'CUT, COPY' in l.upper() and i > 0)
    if ' line %d of %d' % (k + 1, n) not in t: e.append('/cut, copy: no " line %d of %d"' % (k + 1, n))
    p2 = text_of(MANS['LTPLAN2.MAN']).split(b'\n')
    p1 = text_of(MANS['LTPLAN.MAN']).split(b'\n')
    if not any(b'LTPSYNC' in l.upper() for l in p1[1:]):
        k2 = next(i for i, l in enumerate(p2) if b'LTPSYNC' in l.upper())
        if ' part 2/2  line %d of ' % (k2 + 1) not in t: e.append('/LTPSYNC in LTPLAN: not found in part 2 at line %d' % (k2 + 1))
    [print('    ' + x) for x in e]
    print('\nMAN (files, parts, HELP pages, the viewer): %s' % ('ALL PASS' if not e else 'FAIL'))
    return not e


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
