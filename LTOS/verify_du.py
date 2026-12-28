# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""DU (du.asm) in the simulator: every folder's bytes and files against the card's own list added up here.       python3 LTOS/verify_du.py
"""
import re, sys
import webcard as W


def want(tree, top):
    """-> ([(bytes, files, name)] biggest first, all)"""
    top = top.rstrip('/') + '/'; d = {}
    for p, n in tree.items():
        if p.startswith(top):
            rest = p[len(top):]; k = rest.split('/')[0] + '/' if '/' in rest else '(here)'
            b, f = d.get(k, (0, 0)); d[k] = (b + n, f + 1)
    return d, (sum(b for b, _ in d.values()), sum(f for _, f in d.values()))


def rows(got):
    return [(int(m[1]), int(m[2]), m[3].strip()) for m in (re.match(r' *(\d+) bytes? +(\d+) files?  (.*)', l) for l in got) if m]


def main():
    rep = W.Report('DU')
    files = {'/T/A.TXT': b'a' * 700, '/T/ONE/B.TXT': b'b' * 5000, '/T/ONE/DEEP/C.TXT': b'c' * 70000, '/T/ONE/DEEP/D.TXT': b'', '/T/TWO/E.TXT': b'e' * 71000, '/T/TWO/D/E/F/G/H.TXT': b'h', '/U/X.TXT': b'x' * 9}
    cmds = ['DU', 'DU /BIN', 'DU /T', 'DU T/ONE', 'DU /NOPE', 'DU -x', 'DU /T/A.TXT', 'DU /T | CHART -c 1 -n 5']
    got, after = W.run(files, ['MKDIR /T/NONE'] + cmds)
    tree = {p: after.im.where[p][1] for p in after.im.where}
    for c, top in (('DU', '/'), ('DU /BIN', '/BIN'), ('DU /T', '/T'), ('DU T/ONE', '/T/ONE')):
        d, tot = want(tree, top); r = rows(got[c]); w = dict(d)
        if top == '/T': w['NONE/'] = (0, 0)
        g = {n: (b, f) for b, f, n in r[:-1]}
        rep('%s: %d folders, the biggest first, and all of it' % (c, len(w)), g == w and [x[0] for x in r[:-1]] == sorted((x[0] for x in r[:-1]), reverse=True) and r[-1][:2] == tot, (got[c], w, tot))
    bad = [c for c in cmds[4:7] if rows(got[c]) or not got[c]]; rep('no such folder, a wrong option, a file: it says so', not bad, [got[c] for c in cmds[4:7]])
    rep('| CHART', any('TWO/' in l and '\x1b[7m' + ' ' * 24 in l for l in got[cmds[-1]]), got[cmds[-1]])
    return rep.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
