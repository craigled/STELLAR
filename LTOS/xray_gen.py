# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""XRAY's lessons: xray/1LOAD.ASM .. 9TIMES.ASM, assembled -> out/xlesson.inc (each: its title, what to watch, its bytes).
The first comment line of a lesson is "; NAME - title", the second what to watch."""
import glob, os
HERE = os.path.dirname(os.path.abspath(__file__))


def lessons():
    """[(name, title, about, bytes)], in order."""
    import build
    out = []
    for p in sorted(glob.glob(os.path.join(HERE, 'xray', '[1-9]*.ASM'))):
        name = os.path.basename(p)[:-4]
        l = open(p).read().split('\n')
        title, about = l[0].split(' - ', 1)[1].strip(), l[1][2:].strip()
        mem, _ = build.assemble('xray_' + name.lower(), p)
        b = bytes(mem.get(a, 0) for a in range(max(mem) + 1))
        assert min(mem) == 0 and len(title) + len(about) + 3 + len(b) <= 170 and len(title) <= 60 and len(about) <= 77, 'xray/%s.ASM' % name
        out.append((name, title, about, b))
    assert [n[0] for n, *_ in out] == list('123456789')[:len(out)]
    return out


def write():
    t = ['; out/xlesson.inc - made by xray_gen.py from xray/*.ASM']
    ls = lessons()
    assert len(ls) == 9                                       # (NLESS in xray.asm)
    t.append('LTAB:   DW      ' + ','.join('LES%d' % (i + 1) for i in range(len(ls))))
    for i, (n, title, about, b) in enumerate(ls):
        assert "'" not in title + about
        t += ["LES%d:   DB      '%s',0" % (i + 1, title), "        DB      '%s',0" % about, '        DB      %d' % len(b)]
        for k in range(0, len(b), 16): t.append('        DB      ' + ','.join('0%02XH' % x for x in b[k:k + 16]))
    m = ['; out/xlesst2.inc - made by xray_gen.py: the menu\'s lines'] + ["        DB      1BH,'[%d;5H%d  %s'" % (i + 4, i + 1, title) for i, (n, title, about, b) in enumerate(ls)]
    with open(os.path.join(HERE, 'out', 'xlesst2.inc'), 'w') as f: f.write('\n'.join(m) + '\n')
    k = open(os.path.join(HERE, 'xray', 'KEYS.TXT')).read(); assert "'" not in k and k.count('\n') < 24
    with open(os.path.join(HERE, 'out', 'xkeys.inc'), 'w') as f:      # the ? screen
        f.write('; out/xkeys.inc - made by xray_gen.py from xray/KEYS.TXT\n' + ''.join("        DB      %s0AH\n" % ("'%s'," % l if l else '') for l in k.split('\n')[:-1]) + "        DB      '%s',0\n" % k.split('\n')[-1])
    with open(os.path.join(HERE, 'out', 'xlesson.inc'), 'w') as f: f.write('\n'.join(t) + '\n')


if __name__ == '__main__': write()
