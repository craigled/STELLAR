# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""HELP.PRG in the simulator: HELP (the list, paged), ?, HELP name (any case, other names), no such command, HELP.IDX (the right one, none,
rubbish, an old one: the same page, the sectors read), HELP -f words against the same search done here.

    python3 LTOS/verify_help.py
"""
import re, sys
import webcard as W, build


def page(r): return [', '.join(r[1]) + ' - ' + r[2]] + ([''] + r[3] if r[3] else [])


def names(rep):
    recs = {n: r for r in build.help_records() if r[0] == 'c' for n in r[1]}; e = []
    cmds = ['HELP', '?', 'HELP dir', 'help DEL', 'HELP PATHS', 'HELP NOSUCH', 'HELP LTPLAN', 'help ltpsync', 'HELP LTWRITER', 'CD /BIN/OFFICE', 'HELP CD']
    got, _ = W.run({}, cmds, env={'WEBRUN_COUNT': '1'}); want = build.help_list().split('\n')[:-1]
    for c in ('HELP', '?'):
        if got[c] != want: e.append('%s: %r' % (c, [x for x in zip(got[c], want) if x[0] != x[1]][:3]))
        if got['_count'][c][1] != len(want) // 22: e.append('pauses: %d (want %d)' % (got['_count'][c][1], len(want) // 22))
    rep('HELP and ? list every command (a pause each screen)', not e, e); e = []
    for c, nm in (('HELP dir', 'DIR'), ('help DEL', 'RM'), ('HELP PATHS', 'PATHS'), ('HELP CD', 'CD'), ('HELP LTPLAN', 'LTPLAN'), ('help ltpsync', 'LTPLAN'), ('HELP LTWRITER', 'LTWRITER')):
        w = page(recs[nm]); p = got['_count'][c][1]
        if got[c] != w or p != len(w) // 22: e.append('%s: %r (want %r) %d' % (c, got[c][:3], w[:3], p))
    if got['HELP NOSUCH'] != ['There is no help for NOSUCH. HELP alone lists the commands.']: e.append('HELP NOSUCH: %r' % got['HELP NOSUCH'])
    rep('HELP name, in small letters, by its other name, from a folder; no such one', not e, e)


def index(rep):
    """HELP.IDX: every name in it, at its own record; the last command read straight from it (few sectors), and with no index, one for
    other parts, or rubbish: the parts read in order, the same page"""
    e, d, idx, seen, at = [], [p for _, p in build.help_dats()], build.help_idx(), [], 0
    while idx[at]:
        end = idx.index(0, at); p, o = idx[end + 1], idx[end + 2] << 8 | idx[end + 3]
        if d[p - 1][o:o + 2 + end - at] != b'\x02' + idx[at:end] + b'\0': e.append('HELP.IDX: %r' % idx[at:end])
        seen += idx[at:end].decode().split(','); at = end + 4
    if seen != [n for r in build.help_records() if r[0] == 'c' for n in r[1]] or at != len(idx) - 1: e.append('HELP.IDX: its names')
    last = [r for r in build.help_records() if r[0] == 'c'][-1]; c = 'HELP ' + last[1][0]; reads = {}
    old = re.sub(rb'\0([\1-\7])(.)(.)', lambda m: b'\0' + bytes([m[1][0] % 7 + 1, m[2][0] & 0x1F, m[3][0] ^ 0x55]), idx, flags=re.S)
    for how, new in (('the index', None), ('no index', b''), ('rubbish', b'\xff' * 9000), ('an old index', old)):
        got, _ = W.run({'/HELP.IDX': new} if new else {}, [c], env={'WEBRUN_COUNT': '1'}, remove=['/HELP.IDX'] if new == b'' else [])
        reads[how] = got['_count'][c][0]
        if got[c] != page(last): e.append('%s: %r' % (how, got[c][:4]))
    if not reads['the index'] + 100 < min(v for k, v in reads.items() if k != 'the index'): e.append('sectors read: %r' % reads)
    rep('HELP.IDX has every name at its place; %s with it, without, rubbish, an old one (sectors: %s)' % (c, ' '.join(str(x) for x in reads.values())), not e, e)


def finds(rep):
    recs = [r for r in build.help_records() if r[0] == 'c']; e = []
    def want(words):
        w = words.replace('"', '').lower().split()
        row = lambda r: '  ' + (' '.join(r[1]).ljust(11) + ' ') + r[2]
        hit = [row(r) for r in recs if all(x in (','.join(r[1]) + '\0' + r[2] + '\0' + ' '.join(r[4])).lower() for x in w)]
        if hit: return hit
        hit = [row(r) for r in recs if all(x in (','.join(r[1]) + '\0' + r[2] + '\0' + '\n'.join(r[3])).lower() for x in w)]
        return ['Looking in the pages ...'] + (hit or ['Nothing in the help has that. HELP alone lists the commands.'])
    find = ['rename', 'RENAME', 'find  bible', 'game', 'clock', 'sum', 'chart', 'folder', 'DS12887', 'qqzz', 'e', 'sort lines', 'disk usage', 'cursor']
    got, after = W.run({}, ['HELP -f ' + f for f in find] + ['HELP -k rename', 'HELP -f', 'HELP -f rename > F.TXT', 'HELP DU'])
    for f in find:
        g = got['HELP -f ' + f]
        if g != want(f): e.append('-f %s: %r' % (f, [x for x in zip(g, want(f)) if x[0] != x[1]][:3] or (len(g), len(want(f)))))
    if got['HELP -k rename'] != want('rename') or len(want('rename')) != 2: e.append('-k: %r' % got['HELP -k rename'])
    if 'Usage' not in got['HELP -f'][0]: e.append('no word: %r' % got['HELP -f'])
    if after.read('/F.TXT').decode().split() != ' '.join(want('rename')).split(): e.append('> F.TXT')
    if got['HELP DU'][0] != 'DU - How much each folder holds, the biggest first': e.append('HELP DU: %r' % got['HELP DU'][:2])
    rep('HELP -f: %d searches, as done here; -k, no word, > a file' % len(find), not e, e)


def main():
    rep = W.Report('HELP'); names(rep); index(rep); finds(rep); return rep.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
