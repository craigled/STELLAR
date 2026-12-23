# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""shortbr.py - make a program's jumps short where they can be (and long where they must be), to save room.

    python3 LTOS/shortbr.py cc            LTOS/cc.asm rewritten in place (a copy kept in out/cc.asm.bak)

A long jump (LBR LBZ LBNZ LBDF LBNF: 3 bytes) whose target is in the page of its own address byte can be a short
one (BR BZ BNZ BDF BNF: 2 bytes). Shortening moves the code after it, so a short jump that was fine may then cross
a page: those are made long again, and it goes round until nothing changes (a jump made long stays long, so it
ends). Jumps written short that end up crossing a page after an edit are made long too, so run it after editing:
the program assembles again. A line with ';L' in its comment is left as it is (not one with a label: put the label on
a line of its own).

    python3 LTOS/shortbr.py kernel        the kernel: kernel.asm, fat.asm, fatw.asm and redir.asm together (run it after
                                          every edit of these). ide.asm, cons.asm and nums.asm stay as they are: the
                                          installer, the boot sector and LOGIN have them too, at other addresses
"""
import os, re, subprocess, sys, shutil
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build

LONG = {'LBR': 'BR', 'LBZ': 'BZ', 'LBNZ': 'BNZ', 'LBDF': 'BDF', 'LBNF': 'BNF'}
SHORT = dict((v, k) for k, v in LONG.items())
RX = re.compile(r'^(\w+:)?(\s+)(LBR|LBZ|LBNZ|LBDF|LBNF|BR|BZ|BNZ|BDF|BNF)(\s+)([A-Za-z_]\w*)(\s*(;.*)?)$')


KPARTS = ('fat', 'fatw', 'redir')                    # the kernel's own INCLs


def addresses(lines, name):
    """Assemble with a label on every jump line -> {line index: address}, {symbol: address}."""
    tagged = []
    tags = {}
    for i, l in enumerate(lines):
        m = RX.match(l)
        if m and not m.group(1) and ';L' not in (m.group(7) or ''):
            tags[i] = 'QJ%d' % i
            l = 'QJ%d:' % i + l
        elif m and m.group(1): tags[i] = m.group(1)[:-1]
        tagged.append(l)
    tmp = os.path.join(HERE, '_shortbr_%s.asm' % name)
    open(tmp, 'w').write('\n'.join(tagged) + '\n')
    lst = os.path.join(build.OUT, '_shortbr.lst'); hexf = os.path.join(build.OUT, '_shortbr.hex')
    subprocess.run([build.A18, tmp, '-l', lst, '-o', hexf], capture_output=True, text=True, cwd=HERE)
    os.remove(tmp)
    syms = {}
    for ln in open(lst).read().split('\n'):
        if re.fullmatch(r'(\s*[0-9a-fA-F]{4}  [A-Za-z_][A-Za-z0-9_]*)+\s*', ln):
            for v, n in re.findall(r'([0-9a-fA-F]{4})  ([A-Za-z_][A-Za-z0-9_]*)', ln): syms[n.upper()] = int(v, 16)
    return dict((i, syms.get(t.upper())) for i, t in tags.items()), syms


def run(name):
    path = os.path.join(HERE, name + '.asm')
    parts = KPARTS if name == 'kernel' else ()
    text = open(path).read()
    for n in (name,) + parts: shutil.copy(os.path.join(HERE, n + '.asm'), os.path.join(build.OUT, n + '.asm.bak'))
    for n in parts:                             # in one text while it goes round, between two marks
        inc = '        INCL    "%s.asm"\n' % n; assert text.count(inc) == 1, n
        text = text.replace(inc, ';@@<%s\n%s;@@>%s\n' % (n, open(os.path.join(HERE, n + '.asm')).read(), n))
    lines = text.split('\n')
    keep_long = set()
    for rnd in range(60):
        at, syms = addresses(lines, name)
        changed = 0
        for i, a in at.items():
            m = RX.match(lines[i])
            if a is None or not m: continue
            op, tgt = m.group(3), m.group(5).upper()
            if tgt not in syms: continue
            t = syms[tgt]
            if op in SHORT:                     # short: still in its page?
                if (a + 1) >> 8 != t >> 8:
                    lines[i] = lines[i][:m.start(3)] + SHORT[op] + lines[i][m.end(3):]
                    lines[i] = fixpad(lines[i], m, SHORT[op]); keep_long.add(i); changed += 1
            elif i not in keep_long and (a + 1) >> 8 == t >> 8:
                lines[i] = fixpad(lines[i][:m.start(3)] + LONG[op] + lines[i][m.end(3):], m, LONG[op]); changed += 1
        if not changed: break
    text = '\n'.join(lines)
    for n in parts:
        a, b = ';@@<%s\n' % n, ';@@>%s\n' % n; i, j = text.index(a), text.index(b)
        open(os.path.join(HERE, n + '.asm'), 'w').write(text[i + len(a):j])
        text = text[:i] + '        INCL    "%s.asm"\n' % n + text[j + len(b):]
    open(path, 'w').write(text)
    mem, syms = build.assemble(name)
    print('%s: %d rounds; ends at $%04X' % (name, rnd + 1, max(a for a in mem)))


def fixpad(l, m, new):
    """Keep the operand's column: the spaces after the op grow or shrink with its length."""
    m2 = RX.match(l)
    pad = len(m.group(3)) + len(m.group(4)) - len(new)
    return l[:m2.start(4)] + ' ' * max(1, pad) + l[m2.end(4):]


if __name__ == '__main__':
    run(sys.argv[1] if len(sys.argv) > 1 else 'cc')
