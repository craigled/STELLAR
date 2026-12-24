# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""HELP.PRG in the simulator: HELP (the list, paged), ?, HELP name (any case, other names), no such command.

    python3 LTOS/verify_help.py [-v]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build


def main():
    ok = True
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e]; ok &= not e

    cf, e2k, st = P1.installed_full(mem, 16384)
    cmds = ['HELP', '?', 'HELP dir', 'help DEL', 'HELP PATHS', 'HELP NOSUCH', 'HELP LTPLAN', 'help ltpsync', 'HELP LTWRITER', 'MKDIR X', 'CD X', 'HELP CD']
    pauses = build.help_list().count('\n') // 22            # (a pause after every 22 lines, the last too)
    keys = b''.join(c.encode() + b'\r' + (b' ' * pauses if c in ('HELP', '?') else b' ' if c == 'HELP LTWRITER' else b'') for c in cmds) + b'MON\r'
    b, st, t = P3.session(cf, keys, rtc=P3.clock())
    if '-v' in sys.argv: print(t)
    def out(c):
        m = re.search(r'LTOS(?: /X)?> ' + re.escape(c) + r'\r\r\n(.*?)LTOS(?: /X)?> ', t, re.S)
        return re.sub(r'-- more: a key goes on, Q stops --.\r {34}\r', '', m.group(1), flags=re.S) if m else None
    e = []
    want = build.help_list().replace('\n', '\r\n')
    for c in ('HELP', '?'):
        if out(c) != want: e.append('%s: %r' % (c, (out(c) or '')[:300]))
    recs = {n: r for r in build.help_records() if r[0] == 'c' for n in r[1]}
    pw = 2 * pauses + (2 + len(recs['LTWRITER'][3])) // 22    # HELP LTWRITER's page is long enough for a pause too
    if t.count('-- more: a key goes on') != pw: e.append('pauses: %d (want %d)' % (t.count('-- more: a key goes on'), pw))
    for c, nm in (('HELP dir', 'DIR'), ('help DEL', 'RM'), ('HELP PATHS', 'PATHS'), ('HELP CD', 'CD'), ('HELP LTPLAN', 'LTPLAN'), ('help ltpsync', 'LTPLAN'), ('HELP LTWRITER', 'LTWRITER')):
        r = recs[nm]
        w = ', '.join(r[1]) + ' - ' + r[2] + '\r\n' + ('\r\n' + ''.join(l + '\r\n' for l in r[3]) if r[3] else '')
        if out(c) != w: e.append('%s: %r (want %r)' % (c, (out(c) or '')[:200], w[:200]))
    if out('HELP NOSUCH') != 'There is no help for NOSUCH. HELP alone lists the commands.\r\n':
        e.append('HELP NOSUCH: %r' % out('HELP NOSUCH'))
    if st != 'stop': e.append('MON: %s' % st)
    report('HELP and ? list every command (a pause each screen); HELP dir / help DEL (the other name) / HELP PATHS / '
           'HELP CD from a folder, HELP LTPLAN, HELP LTWRITER show that page; HELP NOSUCH says so', e)
    # HELP.IDX: every name in it, at its own record; the last command read straight from it (few sectors), and no index, one
    # for other parts, or rubbish: the parts read in order, the same page
    e, d, idx, seen = [], [p for _, p in build.help_dats()], build.help_idx(), []
    at = 0
    while idx[at]:
        end = idx.index(0, at); k, o = idx[end + 1], idx[end + 2] << 8 | idx[end + 3]
        if d[k - 1][o:o + 2 + end - at] != b'\x02' + idx[at:end] + b'\0': e.append('HELP.IDX: %r' % idx[at:end])
        seen += idx[at:end].decode().split(','); at = end + 4
    if seen != [n for r in build.help_records() if r[0] == 'c' for n in r[1]] or at != len(idx) - 1: e.append('HELP.IDX: its names')
    last = [r for r in build.help_records() if r[0] == 'c'][-1]
    w = ', '.join(last[1]) + ' - ' + last[2] + '\r\n' + ('\r\n' + ''.join(l + '\r\n' for l in last[3]) if last[3] else '')
    img, reads = V.image(cf, 16384), {}
    import re as _re
    for how, new in (('the index', idx), ('no index', None), ('rubbish', b'\xff' * 9000),
                     ('an old index', _re.sub(rb'\0([\1-\7])(.)(.)', lambda m: b'\0' + bytes([m[1][0] % 7 + 1, m[2][0] & 0x1F, m[3][0] ^ 0x55]), idx, flags=_re.S))):
        def put(m):
            p = os.path.join(m, 'HELP.IDX')
            if new is None: os.remove(p)
            else: open(p, 'wb').write(new)
        i2 = P2.mac(img, put)[0]
        P1.load_image(cf, i2); del cf.log[:]
        b, st, t = P3.session(cf, b'HELP ' + last[1][0].encode() + b'\rMON\r', rtc=P3.clock())
        reads[how] = sum(1 for x in cf.log if x[0] == 'read')
        if w not in t or st != 'stop': e.append('%s: %r' % (how, t[-400:]))
    if not reads['the index'] + 100 < min(v for k, v in reads.items() if k != 'the index'): e.append('sectors read: %r' % reads)
    report('HELP.IDX has every name at its place; HELP %s with it, without it, with an old one and with rubbish (sectors read: %s)'
           % (last[1][0], ', '.join('%s %d' % x for x in reads.items())), e)
    print('HELP: %s' % ('ALL PASS' if ok else 'FAILURES'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
