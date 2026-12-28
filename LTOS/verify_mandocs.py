# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""The example programs in /MAN's programming manuals (SC.MAN, CC.MAN, MAKE.MAN), each compiled and run: every
block that starts "  Example n: NAME.SC" (or .C), its code between two "  ----" lines (indented 4), then "  It
shows:" and the output (indented 4, to a blank line). .SC: tsc (SC's compiler, byte for byte) and run on STELLAR
V0061.37; .C: tsn (CC's) and run as 1802 code. A "  Keys: ..." line after the code gives what is typed (\\r: Enter); "  The file X holds:" a file it needs; "  Type: ..."
its command line (else its name); "  It shows something like:" - any other digits will do; \\e in the output: Esc.

    python3 LTOS/verify_mandocs.py [-v] [-c CARD.img] [manual ...]

-c: the .C examples on the web Elf2K under Node (websteps.cjs) with a copy of that card, made by its own CC and ASM.
Without it the ones that need LTOS (keys, files, args, run, the clock) are only compiled, by tsn.
"""
import json, os, re, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'SC')); sys.path.insert(0, os.path.join(HERE, '..', 'Firmware-Math'))
import tsc, tsn, tsn_verify as TV


LTOS_ONLY = re.compile(r'\b(key|getc|args|fopen|run|rtc|extern|overlay)\b')


class Ex:
    """One example: name, src, keys, files {name: text}, cmd (its line), out (lines), like (digits may differ)."""


def examples(text):
    ls = text.replace('\r', '').split('\n')
    i = 0
    while i < len(ls):
        m = re.match(r'  Example \d+: (\S+)$', ls[i])
        if not m: i += 1; continue
        e = Ex(); e.name = m.group(1); e.cmd = e.name.split('.')[0]; e.keys = b''; e.files = {}; i += 1
        assert ls[i] == '  ----', e.name
        i += 1; code = []
        while ls[i] != '  ----': code.append(ls[i][4:]); i += 1
        e.src = '\n'.join(code) + '\n'; i += 1
        while True:
            f = re.match(r'  The file (\S+) holds:$', ls[i])
            if ls[i].startswith('  Keys: '): e.keys = ls[i][8:].encode().decode('unicode_escape').encode('latin-1'); i += 1
            elif ls[i].startswith('  Type: '): e.cmd = ls[i][8:]; i += 1
            elif f:                                                 # (to the next line that is not indented 4, or empty)
                i += 1; b = []
                while ls[i].startswith('    ') or not ls[i]: b.append(ls[i][4:]); i += 1
                e.files[f.group(1)] = '\r\n'.join(b) + '\r\n'
            else: break
        assert ls[i] in ('  It shows:', '  It shows something like:'), e.name
        e.like = 'like' in ls[i]; i += 1; e.out = []
        while i < len(ls) and ls[i].startswith('    '): e.out.append(ls[i][4:].replace('\\e', '\x1b')); i += 1
        yield e


def same(e, got):
    a, b = [[l.rstrip() for l in x] for x in (got, e.out)]
    if e.like: a, b = [[re.sub(r'\d', '9', l) for l in x] for x in (a, b)]
    return a == b


def on_card(card, exs):
    """Each example made by CC and ASM on the web Elf2K, and run there -> its output lines (or what CC or ASM said)."""
    import glob, build, verify_phase2 as P2
    node = (sorted(glob.glob(os.path.expanduser('~/.nvm/versions/node/*/bin/node'))) or ['node'])[-1]
    def put(m):
        for d in ('W', 'LIB'): os.makedirs(os.path.join(m, d), exist_ok=True)
        open(m + '/LIB/STD.LIB', 'wb').write(open(os.path.join(HERE, 'std.lib'), 'rb').read())
        open(m + '/LIB/FILE.LIB', 'wb').write(open(os.path.join(HERE, 'out', 'FILE.LIB'), 'rb').read())
        for f in ('FORM', 'CLOCK'): open(m + '/LIB/%s.LIB' % f, 'wb').write(build.form_lib() if f == 'FORM' else open(os.path.join(HERE, 'clock.lib'), 'rb').read())
        open(m + '/LIB/OVL.LIB', 'wb').write(build.ovl_lib())
        for p in ('CC', 'ASM'): open(m + '/BIN/%s.PRG' % p, 'wb').write(build.prg(p.lower()))    # (this build's)
        open(m + '/LIB/CC1.OVL', 'wb').write(build.cc_ovl()); open(m + '/LIB/CC.LIB', 'wb').write(open(os.path.join(HERE, 'cc.lib'), 'rb').read())
        for e in exs:
            for n, d in [(e.name, e.src.replace('\n', '\r\n'))] + list(e.files.items()):
                open(os.path.join(m, 'W', n), 'w', newline='').write(d)
    img, _ = P2.mac(open(card, 'rb').read(), put)
    f = os.path.join(tempfile.mkdtemp(), 'c.img'); open(f, 'wb').write(img)
    st, last = [['LTOS> ', 'CD /W\r']], 'LTOS /W> '
    for e in exs:
        n = e.name.split('.')[0]
        st += [[last, 'CC %s\r' % n], [last, 'ASM %s\r' % n], [last, e.cmd + '\r']]
        if e.keys:                                                  # (each piece once the line before it shows its prompt)
            st += [['? ', k] for k in re.findall(r'[^\r]*\r|[^\r]+', e.keys.decode('latin-1'))]
    st.append([last, '', 900])
    r = json.loads(subprocess.run(['nice', node, os.path.join(HERE, 'websteps.cjs'), f, ''], input=json.dumps(st),
                                  capture_output=True, text=True, check=True).stdout)
    parts = r['text'].replace('\r', '').split(last)[1:]
    out = []
    for k, e in enumerate(exs):
        p = parts[3 * k:3 * k + 3]
        if len(p) < 3: out.append(['(it stopped: %r)' % r['stuck']]); continue
        bad = [x for x, w in zip(p, ('.ASM', '.PRG')) if 'Saved ' + e.name.split('.')[0] + w not in x]
        out.append((bad[0] if bad else p[2].split('\n', 1)[1]).strip('\n').split('\n'))
    return out


def main():
    v, card = '-v' in sys.argv, None
    args = sys.argv[1:]
    if '-c' in args: k = args.index('-c'); card = args[k + 1]; del args[k:k + 2]
    only = [a.upper() for a in args if not a.startswith('-')]
    ok, n = True, 0
    tmp = tempfile.mkdtemp(); tsn.EXTDIRS.append(tmp)      # (an example's extern file)
    for man in ('SC.MAN', 'CC.MAN', 'CC2.MAN', 'CC3.MAN', 'CC4.MAN', 'CC5.MAN', 'MAKE.MAN'):
        p = os.path.join(HERE, 'man', man)
        if not os.path.exists(p) or (only and man not in only): continue
        text = open(p).read()
        for l in text.split('\n'):
            if len(l) > 76: print('%s: a line over 76: %r' % (man, l)); ok = False
        exs = list(examples(text)); cs = [e for e in exs if e.name.endswith('.C')]
        done = dict(zip([e.name for e in cs], on_card(card, cs))) if card and cs else {}
        for e in exs:
            n += 1; said = 'OK'
            try:
                if e.name in done: got = done[e.name]
                elif e.name.endswith('.SC'): got = TV.run_stl(tsc.compile_text(e.src), e.keys)[0]
                else:
                    for f, d in e.files.items(): open(os.path.join(tmp, f), 'w').write(d)
                    asm = tsn.compile_text(e.src, False, e.name.split('.')[0])
                    if LTOS_ONLY.search(e.src): got, said = e.out, 'OK (compiled only: -c runs it)'
                    else:
                        prg, _ = tsn.assemble(asm, os.path.join(tmp, e.name.split('.')[0]))
                        got, _ = TV.run_native(prg, e.keys, cap=300_000_000)
            except tsc.Error as x: got = 'COMPILE ERROR line %s: %s' % (x.line, x.msg)
            if not isinstance(got, list): got = (got or '').replace('\r', '').rstrip('\n').split('\n')
            good = same(e, got)
            print('%-9s %-12s %s' % (man, e.name, said if good else 'FAIL'))
            if not good or v: print('    got:  %r\n    want: %r' % (got, e.out))
            ok &= good
    print('\nthe manuals\' %d examples: %s' % (n, 'ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
