# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""FORM.LIB (form.lib.in) and CLOCK.LIB (clock.lib) in the simulator: a program compiled on the Mac (tsn, CC's reference; verify_srccmd compiles
/SRC's on the card), its keys typed, its screen looked at.       python3 LTOS/verify_formlib.py

  keys    waitkey(): the arrows, Home ... Del, sent as fast as the line brings them; Esc alone; letters
  menu    down, up, past both ends, Home End, a letter; Enter's and Esc's answers; the bar on the one chosen
  form    typing, in the middle too, the room of a field, Backspace Del, the fields' order; Enter at the last, Esc; ask()
  friends /SRC/FRIENDS.C: a friend added, shown, in its file
  clock   setrtc(): each part, in the clock's four ways of keeping it
"""
import os, sys, tempfile
import webcard as W, build
sys.path.insert(0, os.path.join(W.HERE, '..', 'SC'))
import tsn
U, D, R, L, HOME, END, PGUP, PGDN, DEL = '\x1b[A', '\x1b[B', '\x1b[C', '\x1b[D', '\x1b[1~', '\x1b[4~', '\x1b[5~', '\x1b[6~', '\x1b[3~'
HEAD = '''extern "FORM.LIB"; extern void cls(); extern void at(u16 r, u16 c); extern void box(u16 h, u16 w); extern u16 menu(u16 i);
extern u16 ask(u16 q); extern void field(u16 l, u16 t, u16 n); extern u16 form(); extern u16 waitkey(); extern u16 len(u16 t);
u8 a[6], b[31], c[200]; u16 i, k;
'''
KEYS = HEAD + 'void main() { print("go"); for (i = 0; i < 19; i++) { k = waitkey(); printu(k); putc(32); } }'
MENU = HEAD + 'void main() { cls(); while (1) { at(3, 10); k = menu("One|Two|Three|a longer one|Twenty"); at(20, 1); print("= "); printu(k); print("\\e[K"); if (!k) return; } }'
FORM = HEAD + '''void main() { cls(); a[0] = 0; b[0] = 'h'; b[1] = 'i'; b[2] = 0; for (i = 0; i < 199; i++) c[i] = 'x'; c[199] = 0;
 at(2, 3); field("A", a, 6); field("Longer", b, 31); field("C", c, 200); k = form(); print("form "); printu(k); at(10, 1);
 print(a); putc('/'); print(b); putc('/'); printu(len(c)); at(12, 1); printu(ask("Sure?")); printu(ask("And now?")); at(15, 1); printu(form()); print("end"); }'''
CLOCK = '''extern "CLOCK.LIB"; extern void setrtc(u16 p, u16 n); u16 i, bad;
u16 r(u16 p) { if (p == 0) return rtc(0); if (p == 1) return rtc(1); if (p == 2) return rtc(2); if (p == 4) return rtc(4); if (p == 5) return rtc(5); return rtc(6); }
void t(u16 p, u16 n) { setrtc(p, n); if (r(p) != n) { bad++; printu(p); putc('='); printu(r(p)); putc(' '); } }
void main() { t(6, 2000); t(5, 1); t(4, 1); for (i = 0; i < 24; i++) t(2, i); for (i = 0; i < 60; i++) { t(1, i); t(0, i); } t(2, 13);
 for (i = 2000; i < 2100; i += 7) t(6, i); for (i = 1; i < 13; i++) t(5, i); for (i = 1; i < 32; i++) t(4, i); setrtc(3, rtc(3)); setrtc(7, 9); printu(bad); print(" bad\\r\\n"); }'''


def prg(src): return tsn.assemble(tsn.compile_text(src), os.path.join(tempfile.mkdtemp(), 'T'))[0]


def main():
    rep = W.Report('FORM.LIB, CLOCK.LIB'); build.file_lib(); build.form_lib(); go = ('LTOS> ', 'T\r')
    keys = [U + D + R + L, HOME + END + PGUP + PGDN + DEL, '\x1b', 'xY 1\r', '\x1b[H', '\x1b[F', '\x1bOA', '\x7f']
    t, _ = W.steps({'/T.PRG': prg(KEYS)}, [go, ('go', '')] + [('@0.5', k) for k in keys] + [('LTOS> ', '')])
    rep('waitkey: 19 keys', t.rsplit('go', 1)[1].split('LTOS')[0].split() == '128 129 130 131 132 133 134 135 136 27 120 89 32 49 13 132 133 128 127'.split(), t[-200:])

    def play(src, st):
        """-> the screen after each step"""
        out = []
        for n in range(1, len(st) + 1):
            if st[n - 1][2]: t, _ = W.steps({'/T.PRG': prg(src)}, [go, ('@0.6', '')] + [('@0.4', k) for k, *_ in st[:n]] + [('@0.4', '')]); out.append((st[n - 1], W.Screen(t[t.rindex('\x1b[2J'):])))
        return out
    want = {1: ' One          ', 2: ' Two          ', 3: ' Three        ', 4: ' a longer one ', 5: ' Twenty       '}
    m = [('', 0, 1), (D, 0, 2), (D + D + D, 0, 5), (D, 0, 1), (U, 0, 5), (HOME, 0, 1), (END, 0, 5), ('t', 0, 2), ('T', 0, 3), ('ttt', 0, 3), ('z', 0, 3), ('A', 0, 4), ('\r', 4, 1), (D + '\r', 2, 1), ('\r', 1, 1)]
    bad = []
    for (k, ans, sel), s in play(MENU, m):
        if s.rev() != [(2 + sel, 10, want[sel])] or [s.text()[2 + i] for i in range(5)] != [(' ' * 9 + want[i + 1]).rstrip() for i in range(5)] or (ans and s.text()[19] != '= %d' % ans) or not s.hid: bad.append((k, s.rev(), s.text()[1:8], s.text()[19]))
    rep('menu: %d keys, the bar and the answers' % len(m), not bad, bad[:2])
    t, _ = W.steps({'/T.PRG': prg(MENU)}, [go, ('@0.6', D + '\x1b'), ('LTOS> ', '')]); s = W.Screen(t[t.rindex('\x1b[2J'):])
    rep('menu: Esc is 0, the cursor shown again', s.text()[19] == '= 0LTOS>' and not s.hid, s.text()[18:21])
    row = lambda n, v, w: '  %-6s [%-*s]' % (n, w, v)
    f = [('', ('', 'hi', 60), (2, 11)), ('abcdefg', ('abcde', 'hi', 60), (2, 16)), (L + L + '\b' + 'X', ('abXde', 'hi', 60), (2, 14)), (DEL + DEL + DEL, ('abX', 'hi', 60), (2, 14)),
         (HOME + 'Q' + END + 'Z', ('QabXZ', 'hi', 60), (2, 16)), (HOME + '\b' + L + R + R, ('QabXZ', 'hi', 60), (2, 13)), ('\r', ('QabXZ', 'hi', 60), (3, 13)), (' you' + '\t', ('QabXZ', 'hi you', 60), (4, 71)),
         ('\b\by', ('QabXZ', 'hi you', 59), (4, 70)), (D, ('QabXZ', 'hi you', 59), (2, 16)), (U, ('QabXZ', 'hi you', 59), (4, 70)), (U + U, ('QabXZ', 'hi you', 59), (2, 16))]
    bad = []
    for (k, (x, y, z), cur), s in play(FORM, [(k, v, c) for k, v, c in f]):
        w = [row('A', x, 5), row('Longer', y, 30), row('C', 'x' * 60 if z == 60 else 'x' * 58 + 'y', 60)]
        if s.text()[1:4] != w or (s.row, s.col) != cur: bad.append((k, s.text()[1:4], (s.row, s.col), cur))
    rep('form: %d lots of keys, the fields and the cursor' % len(f), not bad, bad[:2])
    k = [('@0.4', x[0]) for x in f]
    for how, more, ans in (('Enter at the last', '\r\r\r', 1), ('Esc', '\x1b', 0)):
        t, _ = W.steps({'/T.PRG': prg(FORM)}, [go, ('@0.6', '')] + k + [('@0.4', more), ('Sure?', 'qy'), ('now?', 'n'), ('end', '')]); s = W.Screen(t[t.rindex('\x1b[2J'):]).text()
        rep('form: %s; ask; form() with no fields' % how, s[4] == '  form %d' % ans and s[9] == 'QabXZ/hi you/59' and s[11] == 'Sure? (Y/N) Yes' and s[12] == 'And now? (Y/N) No' and s[13] == '0' and s[14].startswith('0end'), s[4:15])
    t, c = W.steps({'/FRIENDS.PRG': build.c_prg('friends'), '/DOCS/X.TXT': b'x'}, [('LTOS> ', 'FRIENDS\r'), ('Quit', ''), ('@0.5', '\r'), ('Town', ''), ('@0.5', 'Ann Other\r'), ('@0.5', '01-555\t'), ('@0.5', 'Dublin\r'), ('(Y/N)', 'y'), ('Quit', ''), ('@0.5', 's'), ('@0.3', '\r'), ('Friends: 1', ' '), ('Quit', '\x1b'), ('LTOS> ', '')])
    rep('FRIENDS.C: a friend added, shown and in the file', c.read('/DOCS/FRIENDS.TXT') == b'Ann Other, 01-555, Dublin\r\n' and 'Ann Other, 01-555, Dublin\r\n' in t, c.read('/DOCS/FRIENDS.TXT'))
    for b in ('00', '02', '04', '06'):
        g, _ = W.run({'/T.PRG': prg(CLOCK)}, ['T '], env={'WEBRUN_CLOCK': b}); rep('setrtc, the clock in %s, %s hours' % ('binary' if int(b) & 4 else 'BCD', '24' if int(b) & 2 else '12'), g['T '] == ['0 bad'], g)
    return rep.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
