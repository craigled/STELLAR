# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""awk2clib.py - makes out/AWK2C.LIB, the runtime of the C programs AWK2C makes (CC copies it in: extern):
awk2clib.asm, with awk.asm's lines between >>LIB and <<LIB at ;#AWK, tools.inc and flist.inc at their INCLs, the
names of the kernel it uses as EQUs (not those CC writes itself), comments, trailing blanks and runs of spaces left out, every short branch\nmade long (the runtime goes wherever CC puts it).

    python3 LTOS/awk2clib.py        -> LTOS/out/AWK2C.LIB, AWK2C2.LIB .. (13 KB each at most: one bundle part)
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, 'out')
CCNAMES = {'R2', 'R3', 'R4', 'R5', 'R6', 'R7', 'R8', 'R9', 'RA', 'RB', 'RC', 'RD', 'RE', 'RF',
           'F_TYPE', 'F_READ', 'K_MAIN', 'K_PIN', 'K_PARSE', 'K_STAMP'}     # the EQUs every CC program has
OPS = {'ADC', 'ADCI', 'ADD', 'ADI', 'AND', 'ANI', 'B1', 'B2', 'B3', 'B4', 'BDF', 'BGE', 'BL', 'BM', 'BN1', 'BN2', 'BN3',
       'BN4', 'BNF', 'BNQ', 'BNZ', 'BPZ', 'BQ', 'BR', 'BZ', 'DEC', 'DIS', 'GHI', 'GLO', 'IDL', 'INC', 'INP', 'IRX',
       'LBDF', 'LBNF', 'LBNQ', 'LBNZ', 'LBQ', 'LBR', 'LBZ', 'LDA', 'LDI', 'LDN', 'LDX', 'LDXA', 'LSDF', 'LSIE', 'LSKP',
       'LSNF', 'LSNQ', 'LSNZ', 'LSQ', 'LSZ', 'MARK', 'NBR', 'NLBR', 'NOP', 'OR', 'ORI', 'OUT', 'PHI', 'PLO', 'REQ', 'RET',
       'SAV', 'SD', 'SDB', 'SDBI', 'SDI', 'SEP', 'SEQ', 'SEX', 'SHL', 'SHLC', 'SHR', 'SHRC', 'SKP', 'SM', 'SMB', 'SMBI',
       'SMI', 'STR', 'STXD', 'XOR', 'XRI', 'RSHL', 'RSHR', 'LOAD', 'EQU', 'DB', 'DW', 'DS', 'ORG', 'END', 'CPU', 'HIGH',
       'LOW', 'INCL', 'BYTE', 'WORD', 'SET', 'IF', 'ENDI', 'ELSE', 'NOT', 'MOD', 'SHL', 'SHR', 'GT', 'LT', 'EQ', 'NE',
       'GE', 'LE', 'R0', 'R1'}


def strip(line):
    """a line without its comment (outside quotes) and trailing blanks"""
    q = False
    for i, c in enumerate(line):
        if c == "'": q = not q
        elif c == ';' and not q: return line[:i].rstrip()
    return line.rstrip()


def squeeze(line):
    """one space between a line's parts (none in quotes changed): "        LDI     0" -> " LDI 0" - a smaller file,
    quicker for CC to copy and ASM to read"""
    out, q, sp = [], False, False
    for c in line:
        if c == "'": q = not q
        if c == ' ' and not q:
            if not sp: out.append(' ')
            sp = True; continue
        sp = False; out.append(c)
    return ''.join(out)


def lines_of(name):
    return open(os.path.join(HERE, name), encoding='latin-1').read().split('\n')


def awk_parts():
    out, on = [], False
    for l in lines_of('awk.asm'):
        if l.startswith('; >>LIB'): on = True; continue
        if l.startswith('; <<LIB'): on = False; continue
        if on and not re.match(r'\s+(IF\s+AWKRUN|ENDI)\b', l): out.append(l)
    return out


def expand():
    out = []
    for l in lines_of('awk2clib.asm'):
        if l.startswith(';#AWK'): out += awk_parts(); continue
        m = re.match(r'\s+INCL\s+"(.*)"', l)
        if m: out += lines_of(m.group(1)); continue
        out.append(l)
    return out


def equs():
    """the kernel's names: {name: its EQU line}"""
    d = {}
    for f in ('ltos.inc', 'kapi.inc', os.path.join('out', 'ksyms.inc')):
        for l in lines_of(f):
            m = re.match(r'([A-Za-z_]\w*)\s+EQU\s', l)
            if m: d[m.group(1).upper()] = strip(l)
    return d


def make():
    body = [strip(l) for l in expand()]
    body = [squeeze(l.expandtabs(8)) for l in body if l.strip()]
    # every short branch long: the runtime sits wherever CC puts it (AWK's short ones were for its own pages)
    body = [re.sub(r'^(\S*\s+)(BR|BZ|BNZ|BDF|BNF|BQ|BNQ)(\s)', lambda m: m.group(1) + 'L' + m.group(2) + m.group(3), l) for l in body]
    defined = set()
    for l in body:
        m = re.match(r'([A-Za-z_]\w*)(:|\s+EQU\b)', l)
        if m: defined.add(m.group(1).upper())
    used = set()
    for l in body:
        t = re.sub(r"'[^']*'", '', l)
        for w in re.findall(r'\b[A-Za-z_]\w*\b', t): used.add(w.upper())
    k = equs()
    need, extra = [], set()
    todo = sorted(used - defined - CCNAMES - OPS)
    while todo:                                 # (an EQU of the kernel's may name another)
        n = todo.pop(0)
        if n in extra or n not in k: continue
        extra.add(n); need.append(squeeze(k[n]))
        for w in re.findall(r'\b[A-Za-z_]\w*\b', k[n].split('EQU', 1)[1]):
            w = w.upper()
            if w not in defined and w not in CCNAMES and w not in OPS and w not in extra: todo.append(w)
    missing = sorted(n for n in used - defined - CCNAMES - OPS - extra if n not in ('_BEND',) and not re.fullmatch(r'[0-9A-F]+H', n))
    clash = sorted(n for n in defined if re.fullmatch(r'(L|S)\d+|[VBA]\d+_.*|F_.*|_.*', n))
    head = ['; AWK2C.LIB - the runtime of the programs AWK2C makes (awk2clib.py: from awk.asm and awk2clib.asm).',
            '; CC copies it into a program that says  extern "AWK2C.LIB";  - see awk2clib.asm.']
    text = '\n'.join(head + need + body) + '\n'
    return text, len(defined | extra), missing, clash


PART = 12800                                    # a file's bytes at most (one part of the LTOS-SYSTEM bundle: 13 KB)


def files(text=None):
    """the library in files of PART bytes at most: AWK2C.LIB, AWK2C2.LIB .. each but the last ending ";@+" the next
    one's name (CC and tsn go on there) -> [(name, text)]"""
    text = text or make()[0]
    out, cur = [], []
    def name(k): return 'AWK2C%s.LIB' % ('' if k == 0 else k + 1)
    for l in text.split('\n')[:-1]:
        if sum(len(x) + 1 for x in cur) + len(l) + 1 + 20 > PART:
            out.append(cur); cur = []
        cur.append(l)
    out.append(cur)
    return [(name(k), '\n'.join(c + ([';@+' + name(k + 1)] if k + 1 < len(out) else [])) + '\n') for k, c in enumerate(out)]


def main():
    text, names, missing, clash = make()
    os.makedirs(OUT, exist_ok=True)
    for n, t in files(text): open(os.path.join(OUT, n), 'w', encoding='latin-1').write(t)
    print('AWK2C.LIB: %d lines, %d names%s%s' % (text.count('\n'), names,
          ('; not defined: ' + ' '.join(missing)) if missing else '', ('; names CC uses too: ' + ' '.join(clash)) if clash else ''))
    return 1 if missing or clash else 0


if __name__ == '__main__':
    sys.exit(main())
