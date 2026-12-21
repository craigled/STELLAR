# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""fopen() fgets() fgetc() fname() - reading the file LTOS attached - on STELLAR V0061.37 in the simulator, with a
model of the card and of ATTACH's note at $7EA0 (no LTOS boot: seconds, not minutes; LTOS/verify_scfiles.py runs
the real thing). Each case: what the program prints = a Python model of the same reading.

  * files of 0, 1, 511, 512, 513 and 18,560 bytes; CR LF and LF line ends; empty lines; a line longer than the
    array (the rest lost); no line end at the end; a CR alone inside a line kept;
  * fgetc(): every byte and their sum, after fgets read the file (fopen() starts from the top again);
  * fname(): the name, and cut to a small array;
  * no note (no file typed), a note STELLAR.PRG cleared ('LW' gone), a new STWRITER document (no name yet);
  * a big card: the file's sectors cross sector 65,535 (the note's third byte, +62, and the carry);
  * no card answering: fgets ends (65535) instead of hanging;
  * mistakes: fgets(x) with x not a u8 array; fopen(1); a file call in a program with tasks.

    python3 SC/files_verify.py [-v]
"""
import os, sys, subprocess, tempfile, multiprocessing as mp
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..', 'Firmware-Math'))
sys.path.insert(0, os.path.join(HERE, '..', 'LTOS'))
import scc

PROG = r'''
u8 line[81];
u8 nm[13];
u8 tiny[4];
void main() {
    u16 n, lines, c, sum, count;
    print("[");
    if (!fopen()) {
        print("no file]");
        n = fname(nm);
        printu(n);
        print(" (");
        print(nm);
        print(")\r\n");
        n = fgets(line);
        printu(n);
        print("\r\n");
        return;
    }
    n = fname(nm);
    print(nm); print(" "); printu(n); print("]");
    n = fname(tiny);
    print(tiny); print("\r\n");
    lines = 0;
    while (1) {
        n = fgets(line);
        if (n == 65535) break;
        lines++;
        printu(n); print(":"); print(line); print("|\r\n");
    }
    printu(lines); print(" lines\r\n");
    n = fgets(line);
    printu(n); print(" after the end\r\n");
    if (!fopen()) print("fopen again: 0\r\n");
    sum = 0; count = 0;
    while (1) {
        c = fgetc();
        if (c == 65535) break;
        sum += c;
        count++;
    }
    printu(count); print(" bytes, sum "); printu(sum); print("\r\n");
}
'''


def expect(name, data, attached=True):
    """What PROG prints, worked out in Python."""
    if not attached: return '[no file]0 ()\r\n65535\r\n'
    nm = name.encode()
    out = '[%s %d]%s\r\n' % (name, len(nm), name[:3])
    lines, p = [], 0
    while p < len(data):
        j = data.find(b'\n', p)
        seg = data[p:j] if j >= 0 else data[p:]
        p = j + 1 if j >= 0 else len(data)
        s = seg[:80]
        if s.endswith(b'\r'): s = s[:-1]
        lines.append(s)
    for s in lines: out += '%d:%s|\r\n' % (len(s), s.decode('latin1'))
    out += '%d lines\r\n65535 after the end\r\n' % len(lines)
    out += '%d bytes, sum %d\r\n' % (len(data), sum(data) & 0xFFFF)
    return out


def compile_prog(src):
    d = tempfile.mkdtemp()
    p = os.path.join(d, 'files.sc')
    open(p, 'w').write(src)
    r = subprocess.run([sys.executable, os.path.join(HERE, 'scc.py'), p], capture_output=True, text=True)
    if r.returncode: return None, r.stdout + r.stderr
    return open(os.path.join(d, 'files.lst')).read(), r.stdout


def run_case(args):
    label, lst, name, data, note, d0, present = args
    import verify_phase0 as V
    import cftest_verify as CV
    import opcode_sweep as S
    cf = CV.CF(present=present, sectors=1 << 20)
    cf.bit8 = True                                      # as LTOS leaves the card
    for k in range(0, max(len(data), 1), 512):
        cf.disk[d0 + k // 512] = data[k:k + 512].ljust(512, b'\x1a')
    b = V.Elf2K(cf)
    m = b.c.M
    for a, v in S.parse_dlines(lst.splitlines()): m[a] = v
    m[0x7EA0:0x7F00] = bytes(96)
    if note == 'lw':
        n = bytearray(96)
        n[0:3] = b'LW\x00'
        n[3:5] = len(data).to_bytes(2, 'big')
        n[5:7] = (d0 & 0xFFFF).to_bytes(2, 'big')
        n[7] = 128
        n[49:49 + len(name) + 1] = name.encode() + b'\x00'
        n[62] = d0 >> 16
        m[0x7EA0:0x7F00] = n
    elif note == 'cleared':                             # what STELLAR.PRG leaves when no file is typed
        m[0x7EA0:0x7F00] = b'\x00\x00' + b'X' * 94
    elif note == 'noname':                              # STWRITER alone: a note with no name yet
        m[0x7EA0:0x7EA2] = b'LW'
    c = b.c
    c.R[0] = 0; c.P = 0; c.X = 0; c.R[1] = 0x7E90
    st = b.run(400_000_000, stop=0x7E90)
    return label, st, b.text()


def main():
    verbose = '-v' in sys.argv
    ok = True
    lst, msg = compile_prog(PROG)
    if lst is None: print('compile: FAIL\n' + msg); return False
    print('compile: ' + msg.strip())
    crlf = b''.join(b'Line %04d of the test file.\r\n' % i for i in range(1, 641))      # 18,560 bytes
    long = b'short\r\n' + b'x' * 100 + b'\r\nafter the long one\r\n' + b'A' * 80 + b'\r\n' + b'B' * 79 + b'\r\r\n'
    mixed = b'one\n\ntwo\r\n\r\nthree, a CR\rinside\nno end'
    cases = [
        ('18,560 bytes, CR LF', 'BIG.TXT', crlf, 'lw', 3000, True),
        ('empty file', 'EMPTY.TXT', b'', 'lw', 3000, True),
        ('1 byte', 'ONE.TXT', b'A', 'lw', 3000, True),
        ('511 bytes', 'N511.TXT', (b'abcdefghi\n' * 52)[:510] + b'\n', 'lw', 3000, True),
        ('512 bytes', 'N512.TXT', (b'abcdefghi\n' * 52)[:511] + b'\n', 'lw', 3000, True),
        ('513 bytes', 'N513.TXT', (b'abcdefghi\n' * 52)[:512] + b'\n', 'lw', 3000, True),
        ('long lines (80, 81, 100)', 'LONG.TXT', long, 'lw', 3000, True),
        ('LF, empty lines, a CR inside, no end', 'MIX.TXT', mixed, 'lw', 3000, True),
        ('a big card: past sector 65,535', 'BIGCARD.TXT', crlf[:3000], 'lw', 0xFFFE, True),
        ('no file typed (no note)', '', b'', None, 3000, True),
        ('a note STELLAR.PRG cleared', '', b'', 'cleared', 3000, True),
        ('a new STWRITER document (no name)', '', b'', 'noname', 3000, True),
    ]
    jobs = [(c[0], lst, c[1], c[2], c[3], c[4], c[5]) for c in cases]
    jobs.append(('no card answering', lst, 'DEAD.TXT', b'line one\r\n', 'lw', 3000, False))
    with mp.Pool(min(4, len(jobs))) as pool:
        res = pool.map(run_case, jobs)
    for (label, st, out), c in zip(res, jobs):
        name, data, note = c[2], c[3], c[4]
        if label == 'no card answering':
            want = '[DEAD.TXT 8]DEA\r\n0 lines\r\n65535 after the end\r\n0 bytes, sum 0\r\n'
        else:
            want = expect(name, data, note == 'lw')
        good = st == 'stop' and out == want
        ok &= good
        print('%s: %s' % (label, 'OK' if good else 'FAIL (%s)' % st))
        if not good or verbose:
            if not good:
                i = next((k for k in range(min(len(out), len(want))) if out[k] != want[k]), min(len(out), len(want)))
                print('    first difference at %d:\n    got  %r\n    want %r' % (i, out[max(0, i - 60):i + 60],
                                                                               want[max(0, i - 60):i + 60]))
    # ---- mistakes
    for label, src, want in [
        ('fgets(n), n not an array', 'u16 n; void main() { fopen(); fgets(n); }',
         'fgets(b): b must be a u8 array declared outside any function'),
        ('fgets(w), w a u16 array', 'u16 w[9]; void main() { fopen(); fgets(w); }',
         'fgets(b): b must be a u8 array declared outside any function'),
        ('fopen(1)', 'void main() { fopen(1); }', 'fopen() takes no arguments'),
        ('fgets() with nothing', 'u8 b[9]; void main() { fopen(); fgets(); }', 'fgets() takes one: a u8 array'),
        ('in a program with tasks', 'task t() { } void main() { fopen(); task(t); }',
         "can't read a file (yet)"),
    ]:
        l, m = compile_prog(src)
        good = l is None and want in m
        ok &= good
        print('mistake, %s: %s' % (label, 'OK' if good else 'FAIL: %r' % m.strip()[-200:]))
    # ---- a program that defines its own fopen keeps it; one without the calls has no library
    l, m = compile_prog('u16 fopen() { return 7; } void main() { printu(fopen()); }')
    good = l is not None and '_fbuf' not in l
    ok &= good
    print('its own fopen(), no library added: %s' % ('OK' if good else 'FAIL'))
    print('ALL PASS' if ok else 'SOME FAILED')
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
