# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
# Its output: see COPYING.EXCEPTION.
"""tsn - Tiny Stellar C, native: the language of tsc (SC.PRG), compiled to 1802 code for LTOS instead of
STELLAR's. It writes a18 source (the language of LTOS's own ASM), so on the Elf2K it would go
NAME.C -> CC -> NAME.ASM -> ASM -> NAME.PRG (CC.PRG makes this same .ASM); here on the Mac a18 assembles it.
A .SC file (Tiny Stellar C, SC.PRG's) compiles too: CC's language is that, and u8 arrays, fopen, fgetc, fgets, key().

    python3 SC/tsn.py prog.c             -> prog.ASM beside it (and prog.PRG, with -p: a18 runs)
    -g: for DBG (not in the parts: it steps over them) - a line marker (DB 0C8H, DW line: an LSKP) where each line's code starts, each function's names
        after its code (D_name), the program's names at _DBGV, found from 'CDBG' just after HEAD

The same front end as tsc (its Lexer; the same names, rules and mistakes), a new back end:
  * an expression is worked out in R7-RC as a stack (6 deep: deeper is a mistake, as tsc's 11);
    RD carries a function's value, RF an address; RE.0 a byte for a moment (RE.1 is the BIOS's baud: never);
  * a comparison leaves its answer in DF or in D (zero / not) until something needs it as a number, as tsc
    leaves it in STELLAR's Test flag;
  * variables and arrays live in memory, after the code (static, as tsc's: no recursion);
  * calls are LTOS's SCRT (SEP R4 / DW, SEP R5); a call keeps the caller's working registers on the stack;
  * every branch is a long one (no page to think about), except in the runtime's EF tests, kept in one page;
  * print / printu / putc go through F_TYPE, so LTOS's > and >> take the output to a file; getc is F_READ;
    halt() and the end of main() go back to LTOS (K_MAIN);
    run("cmd") ends the program, running cmd as if typed (K_EXEC: no coming back);
    * / % are runtime routines (shift and add).
overlay n (1-9) before a function: it goes in part n of the program, NAMEn.OVL, not in the .PRG (OVL.LIB loads it when
it is called: PLANS/LTOS-OVERLAYS.md). Its print / fopen / run texts go with it; a text used as a value stays in the .PRG.
The program loads at $3000 (an LTOS .PRG: the 6-byte header before it); its code, strings and variables
must end below $6C00 (LTOS's buffers).
"""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from tsc import Lexer as TscLexer, Error, KEYW, BUILTINS as TSC_BUILTINS


class Lexer(TscLexer):
    def name(s):                                # (u8 is a word of the language too: not a name)
        if s.kind == 'id' and s.val in ('u8', 'int', 'extern', 'overlay'): s.err('a name expected')
        return TscLexer.name(s)


BUILTINS = TSC_BUILTINS + ('fopen', 'fgetc', 'fgets', 'key', 'printi', 'args', 'run')
KSYMS = os.path.join(HERE, '..', 'LTOS', 'out', 'ksyms.inc')


def ksyms():
    """The kernel's symbols (LTOS/out/ksyms.inc): the file calls use its routines, as LTOS's own programs do."""
    import re
    return dict((n, int(v, 16)) for n, v in re.findall(r'^(KS_\w+)\s+EQU\s+0*([0-9A-Fa-f]+)H', open(KSYMS).read(), re.M))

PRGORG, PTOP = 0x3000, 0x6C00
NT = 6                                          # working registers R7..RC
SIZE = {'LDI': 2, 'ADI': 2, 'ADCI': 2, 'SDI': 2, 'SDBI': 2, 'SMI': 2, 'SMBI': 2, 'XRI': 2, 'ORI': 2, 'ANI': 2,
        'LBR': 3, 'LBZ': 3, 'LBNZ': 3, 'LBDF': 3, 'LBNF': 3, 'BR': 2, 'BZ': 2, 'BNZ': 2,
        'B1': 2, 'B2': 2, 'B3': 2, 'B4': 2, 'BN1': 2, 'BN2': 2, 'BN3': 2, 'BN4': 2}


def T(k): return 'R%X' % (6 + k)               # working register k (1..6) -> R7..RC


class Native:
    def __init__(s, src, g=False, name='PROG'):
        s.ov = 0                                # overlay n: the part of the function being made (0: the main part)
        s.ovs = []                              # the parts there are
        s.ovf = set()                           # the functions in parts
        s.home = {}                             # a text's label -> its part, if not the main one
        s.pname = name.upper()                  # the program's file name (NAME1.OVL: OVL.LIB looks for it)
        a = b = 0                               # a number for this source (in each part: one of another build is noticed)
        for c in src.replace('\r\n', '\n').replace('\r', '\n'): a = a + ord(c) & 255; b = b + a & 255
        s.sum = b << 8 | a
        s.lx = Lexer(src)
        s.g = g                                 # -g: DBG's line markers and names (see marker, dbgrec)
        s.asize = {}                            # an array's label -> its bytes (for -g's table)
        s.code = []                             # (label or None, op, arg, size)
        s.data = []                             # initialised data: (label, 'DW'/'DB', text, size)
        s.bss = []                              # (label, bytes)
        s.syms = []; s.nglob = 0; s.fn = None
        s.k = 0; s.flag = None                  # flag: None (a number in Tk), ('df', t): true when DF = t,
        s.loops = []; s.nl = 0; s.used = set()  #   ('z', t): true when D is zero (t = 1) / not zero (t = 0)
        s.nstr = 0; s.pend = None
        s.sg = [False] * 8                      # sg[k]: T(k) holds an int (signed: < > / % >> as signed)
        s.extfile = None                        # extern "NAME.LIB": copied into the .ASM, whole

    def err(s, msg): raise Error(s.lx.line, msg)

    # ---- output
    def op(s, op, arg=''):
        s.code.append((None, op, arg, SIZE.get(op, 1)))

    def call(s, where): s.code.append((None, 'SEP', 'R4', 1)); s.code.append((None, 'DW', where, 2))

    def marker(s):
        """-g: a line's start: LSKP + the line (run, it skips its own 2 bytes; CC makes no other LSKP)."""
        if s.g and not s.ov: s.code.append((None, 'DB', '0C8H', 1)); s.code.append((None, 'DW', '%d' % s.lx.line, 2))

    def dbgrec(s, e):
        """-g: a name's record for DBG: DB 'name',0,kind (1 u16/int, 2 an array, 3 a u8 array, 4 a function) and
        DW its label, how many (a function: where its code ends, D_name) - as lines."""
        k, lab = {'v': 1, 'a': 2, 'b': 3, 'f': 4}[e[1]], e[2]
        sz = 'D_' + e[0] if k == 4 else '%d' % {1: 1, 2: s.asize.get(lab), 3: e[3]}[k]
        return ["        DB      '%s',0,%d" % (e[0], k), '        DW      %s,%s' % (lab, sz)]

    def label(s, name=None):
        if name is None: s.nl += 1; name = 'L%d' % s.nl
        s.code.append((name, None, None, 0)); return name

    def new(s): s.nl += 1; return 'L%d' % s.nl

    def ldi16(s, r, v):
        s.op('LDI', 'HIGH(%s)' % v); s.op('PHI', r); s.op('LDI', 'LOW(%s)' % v); s.op('PLO', r)

    def ld(s, addr, r):
        s.ldi16('RF', addr); s.op('LDA', 'RF'); s.op('PHI', r); s.op('LDN', 'RF'); s.op('PLO', r)

    def st(s, r, addr):
        s.ldi16('RF', addr); s.op('GHI', r); s.op('STR', 'RF'); s.op('INC', 'RF'); s.op('GLO', r); s.op('STR', 'RF')

    def var(s, n, init=None):
        s.nstr += 1; lab = 'V%d_%s' % (s.nstr, n)
        if init is None: s.bss.append((lab, 2))
        else: s.data.append((lab, 'DW', '%d' % init, 2))
        return lab

    # ---- names (as tsc)
    def find(s, n):
        for e in reversed(s.syms):
            if e[0] == n: return e
        return None

    def add(s, n, kind, val, extra=0, sg=False):
        lo = s.nglob if s.fn else 0
        for e in s.syms[lo:]:
            if e[0] == n: s.err('%s defined twice' % n)
        s.syms.append([n, kind, val, extra, sg]); return s.syms[-1]

    def taketype(s):
        """u16 or int taken -> 'u16' / 'int' (None if neither)."""
        if s.lx.take('int'): return 'int'
        if s.lx.take('u16'): return 'u16'
        return None

    def cexpr(s):
        neg = s.lx.take('-')
        if s.lx.kind == 'num': v = s.lx.val; s.lx.next()
        elif s.lx.kind == 'id':
            e = s.find(s.lx.val)
            if not e or e[1] != 'c': s.err('%s is not a constant' % s.lx.val)
            v = e[2]; s.lx.next()
        else: s.err('a constant expected')
        return (-v if neg else v) & 0xFFFF

    # ---- working registers
    def push(s):
        if s.k >= NT: s.err('the expression is too deep')
        s.k += 1; s.sg[s.k] = False; return T(s.k)

    def two(s, a, b, lo, hi):
        """a = a (op) b, byte by byte through M(R2): lo for the low byte, hi for the high."""
        s.op('GLO', b); s.op('STR', 'R2'); s.op('GLO', a); s.op(lo); s.op('PLO', a)
        s.op('GHI', b); s.op('STR', 'R2'); s.op('GHI', a); s.op(hi); s.op('PHI', a)

    def value(s):
        """The flag's answer as a number in Tk: 1 true, 0 false."""
        if s.flag is None: return
        kind, t = s.flag; s.flag = None; r = T(s.k); yes, end = s.new(), s.new()
        s.op({('df', 1): 'LBDF', ('df', 0): 'LBNF', ('z', 1): 'LBZ', ('z', 0): 'LBNZ'}[(kind, t)], yes)
        s.op('LDI', '0'); s.op('LBR', end); s.label(yes); s.op('LDI', '1'); s.label(end)
        s.op('PLO', r); s.op('LDI', '0'); s.op('PHI', r)

    def test(s):
        """Tk (or the flag) -> a flag, Tk freed: (kind, t) - true when ..."""
        if s.flag is None:
            r = T(s.k); s.op('GLO', r); s.op('STR', 'R2'); s.op('GHI', r); s.op('OR'); f = ('z', 0)
        else: f = s.flag
        s.flag = None; s.k -= 1; return f

    def jump(s, f, when, to):
        """Branch to `to` when the flag f's answer is `when` (True / False)."""
        kind, t = f; t = t if when else 1 - t
        s.op({('df', 1): 'LBDF', ('df', 0): 'LBNF', ('z', 1): 'LBZ', ('z', 0): 'LBNZ'}[(kind, t)], to)

    def tojump(s):
        """A jump if the condition is false: its label (placed later)."""
        f = s.test(); to = s.new(); s.jump(f, False, to); return to

    # ---- expressions
    PREC = [('||',), ('&&',), ('==', '!='), ('<', '<=', '>', '>='), ('|',), ('^',), ('&',), ('<<', '>>'),
            ('+', '-'), ('*', '/', '%')]

    def expr(s, lvl=0):
        if lvl == len(s.PREC): return s.unary()
        if lvl <= 1: return s.logic(lvl)
        s.expr(lvl + 1)
        while s.lx.kind == 'op' and s.lx.val in s.PREC[lvl]:
            op = s.lx.val; s.lx.next(); s.value()
            if op in ('<<', '>>'):
                n = s.cexpr()
                if n > 15: s.err('a shift over 15')
                a = T(s.k)
                for _ in range(n):
                    if op == '<<': s.op('GLO', a); s.op('SHL'); s.op('PLO', a); s.op('GHI', a); s.op('SHLC'); s.op('PHI', a)
                    elif s.sg[s.k]:           # an int: its sign kept (arithmetic shift)
                        s.op('GHI', a); s.op('SHL'); s.op('GHI', a); s.op('SHRC'); s.op('PHI', a); s.op('GLO', a); s.op('SHRC'); s.op('PLO', a)
                    else: s.op('GHI', a); s.op('SHR'); s.op('PHI', a); s.op('GLO', a); s.op('SHRC'); s.op('PLO', a)
                continue
            v = s.immediate(op, lvl)
            if v is not None: s.binimm(op, T(s.k), v); continue
            s.expr(lvl + 1); s.value()
            b = T(s.k); a = T(s.k - 1); s.sg[s.k - 1] = s.sg[s.k - 1] or s.sg[s.k]; s.k -= 1
            s.binop(op, a, b)

    IMM = ('+', '-', '&', '|', '^', '==', '!=', '<', '<=', '>', '>=')

    def immediate(s, op, lvl):
        """op's right side a number or a constant, with no tighter operator after it -> its value (the 1802's
        immediate ops: ADI, XRI, SMI ...); else None (with a number taken: left for primary as s.pend)."""
        lx = s.lx
        if op not in s.IMM: return None
        if lx.kind == 'num': v = lx.val
        elif lx.kind == 'id' and (s.find(lx.val) or [0, ''])[1] == 'c': v = s.find(lx.val)[2]
        else: return None
        lx.next()
        if lx.kind == 'op' and any(lx.val in s.PREC[l] for l in range(lvl + 1, len(s.PREC))):
            s.pend = v; return None
        return v

    def binimm(s, op, a, v):
        """a = a (op) v, v a number: the immediate ops (no register for v)."""
        lo, hi = 'LOW(%d)' % v, 'HIGH(%d)' % v
        if op in ('+', '-', '&', '|', '^'):
            l, h = {'+': ('ADI', 'ADCI'), '-': ('SMI', 'SMBI'), '&': ('ANI', 'ANI'), '|': ('ORI', 'ORI'), '^': ('XRI', 'XRI')}[op]
            s.op('GLO', a); s.op(l, lo); s.op('PLO', a); s.op('GHI', a); s.op(h, hi); s.op('PHI', a)
        elif op in ('==', '!='):
            s.op('GLO', a); s.op('XRI', lo); s.op('PLO', 'RE'); s.op('GHI', a); s.op('XRI', hi); s.op('STR', 'R2')
            s.op('GLO', 'RE'); s.op('OR'); s.flag = ('z', 1 if op == '==' else 0)
        else:                                   # a - v (< >=), v - a (> <=): DF = 0 when it borrows
            l, h = ('SMI', 'SMBI') if op in ('<', '>=') else ('SDI', 'SDBI')
            if s.sg[s.k]:                       # signed: both high bytes' tops flipped, then unsigned
                v ^= 0x8000; lo, hi = 'LOW(%d)' % v, 'HIGH(%d)' % v
                s.op('GLO', a); s.op(l, lo); s.op('GHI', a); s.op('XRI', '80H'); s.op(h, hi)
            else: s.op('GLO', a); s.op(l, lo); s.op('GHI', a); s.op(h, hi)
            s.flag = ('df', 0 if op in ('<', '>') else 1)

    def binop(s, op, a, b):
        if op == '+': s.two(a, b, 'ADD', 'ADC')
        elif op == '-': s.two(a, b, 'SM', 'SMB')
        elif op in ('&', '|', '^'): o = {'&': 'AND', '|': 'OR', '^': 'XOR'}[op]; s.two(a, b, o, o)
        elif op == '*': s.runtime('MUL', a, b)
        elif op in ('/', '%'):
            if s.sg[s.k]: s.used.add('INT'); s.runtime({'/': 'SDIV', '%': 'SMOD'}[op], a, b)
            else: s.runtime({'/': 'DIV', '%': 'MOD'}[op], a, b)
        elif op in ('==', '!='):
            s.op('GLO', b); s.op('STR', 'R2'); s.op('GLO', a); s.op('XOR'); s.op('PLO', 'RE')
            s.op('GHI', b); s.op('STR', 'R2'); s.op('GHI', a); s.op('XOR'); s.op('STR', 'R2'); s.op('GLO', 'RE'); s.op('OR')
            s.flag = ('z', 1 if op == '==' else 0)
        else:                                   # unsigned: x - y, DF = 0 when x < y
            x, y = (a, b) if op in ('<', '>=') else (b, a)
            s.op('GLO', y); s.op('STR', 'R2'); s.op('GLO', x); s.op('SM')
            if s.sg[s.k]:                       # signed: the high bytes' tops flipped
                s.op('GHI', y); s.op('XRI', '80H'); s.op('STR', 'R2'); s.op('GHI', x); s.op('XRI', '80H'); s.op('SMB')
            else: s.op('GHI', y); s.op('STR', 'R2'); s.op('GHI', x); s.op('SMB')
            s.flag = ('df', 0 if op in ('<', '>') else 1)

    def runtime(s, name, a, b):
        """a = a (name) b by a routine: RF = a, RD = b in; RF out. The registers above a are free (b was the last)."""
        if name not in ('SDIV', 'SMOD'): s.used.add(name)
        s.saveregs(s.k - 1)                     # Tk-1 and below that are not a itself ... (a is Tk here)
        s.op('GHI', a); s.op('PHI', 'RF'); s.op('GLO', a); s.op('PLO', 'RF')
        s.op('GHI', b); s.op('PHI', 'RD'); s.op('GLO', b); s.op('PLO', 'RD')
        s.call('_' + name)
        s.restregs(s.k - 1)
        s.op('GHI', 'RF'); s.op('PHI', a); s.op('GLO', 'RF'); s.op('PLO', a)

    def saveregs(s, n):
        for i in range(1, n + 1): r = T(i); s.op('GLO', r); s.op('STXD'); s.op('GHI', r); s.op('STXD')

    def restregs(s, n):
        if n: s.op('IRX')
        for i in range(n, 0, -1):
            r = T(i); s.op('LDXA'); s.op('PHI', r); s.op('LDXA' if i > 1 else 'LDX'); s.op('PLO', r)

    def logic(s, lvl):
        s.expr(lvl + 1)
        op = ('||', '&&')[lvl]
        if not s.lx.is_(op): return
        out = s.new(); end = s.new()
        while s.lx.take(op):
            s.jump(s.test(), lvl == 0, out)
            s.expr(lvl + 1)
        s.jump(s.test(), lvl == 0, out)
        s.push()                                # (its answer: D 0 or 1, left as the flag - true when not 0)
        s.op('LDI', '0' if lvl == 0 else '1'); s.op('LBR', end)
        s.label(out); s.op('LDI', '1' if lvl == 0 else '0'); s.label(end)
        s.flag = ('z', 0)

    def unary(s):
        if s.pend is not None: return s.primary()   # (a number already taken: its - is a binary one)
        if s.lx.take('-'):
            s.unary(); s.value(); r = T(s.k); s.sg[s.k] = True
            s.op('GLO', r); s.op('SDI', '0'); s.op('PLO', r); s.op('GHI', r); s.op('SDBI', '0'); s.op('PHI', r); return
        if s.lx.take('~'):
            s.unary(); s.value(); r = T(s.k)
            s.op('GLO', r); s.op('XRI', '0FFH'); s.op('PLO', r); s.op('GHI', r); s.op('XRI', '0FFH'); s.op('PHI', r); return
        if s.lx.take('!'):
            s.unary()
            if s.flag is None:
                r = T(s.k); s.op('GLO', r); s.op('STR', 'R2'); s.op('GHI', r); s.op('OR'); s.flag = ('z', 1)
            else: s.flag = (s.flag[0], 1 - s.flag[1])
            return
        s.primary()

    def primary(s):
        lx = s.lx
        if lx.take('('): s.expr(); lx.need(')'); return
        if s.pend is not None: r = s.push(); s.ldi16(r, s.pend); s.pend = None; return     # (taken by immediate())
        if lx.kind == 'num': r = s.push(); s.ldi16(r, lx.val); lx.next(); return
        if lx.kind == 'str': r = s.push(); s.ldi16(r, s.string(lx.val)); lx.next(); return     # "text": its address
        if lx.kind != 'id': s.err('a value expected')
        n = lx.name()
        if lx.is_('('): return s.fcall(n, True)
        e = s.find(n)
        if not e: s.err('%s not defined' % n)
        if e[1] == 'c': r = s.push(); s.ldi16(r, e[2]); return
        if e[1] == 'v': r = s.push(); s.ld(e[2], r); s.sg[s.k] = e[4]; return
        if e[1] in ('a', 'b') and not lx.is_('['):     # an array's name alone: its address (for an extern)
            r = s.push(); s.ldi16(r, e[2]); return
        if e[1] == 'a':
            lx.need('['); s.expr(); s.value(); lx.need(']')
            r = T(s.k); s.element(r, e[2]); s.op('LDA', 'RF'); s.op('PHI', r); s.op('LDN', 'RF'); s.op('PLO', r); s.sg[s.k] = e[4]; return
        if e[1] == 'b':
            lx.need('['); s.expr(); s.value(); lx.need(']')
            r = T(s.k); s.belement(r, e[2]); s.op('LDN', 'RF'); s.op('PLO', r); s.op('LDI', '0'); s.op('PHI', r); return
        s.err('%s is a function: ( expected' % n)

    def element(s, r, base):
        """RF = base + 2 * r."""
        s.op('GLO', r); s.op('SHL'); s.op('PLO', 'RE'); s.op('GHI', r); s.op('SHLC'); s.op('PHI', 'RF')
        s.op('GLO', 'RE'); s.op('ADI', 'LOW(%s)' % base); s.op('PLO', 'RF')
        s.op('GHI', 'RF'); s.op('ADCI', 'HIGH(%s)' % base); s.op('PHI', 'RF')

    def belement(s, r, base):
        """RF = base + r (a u8 array's element)."""
        s.op('GLO', r); s.op('ADI', 'LOW(%s)' % base); s.op('PLO', 'RF')
        s.op('GHI', r); s.op('ADCI', 'HIGH(%s)' % base); s.op('PHI', 'RF')

    def fcall(s, n, want):
        lx = s.lx; lx.need('(')
        if n in BUILTINS: return s.builtin(n, want)
        e = s.find(n)
        if not e or e[1] != 'f': s.err('no function %s() (defined before this?)' % n)
        if e is s.fn: s.err('%s() calls itself: no recursion' % n)
        if want and not e[3][1]: s.err('%s() gives no value' % n)
        k0 = s.k; nargs, _, params = e[3]
        for j in range(nargs):
            if j: lx.need(',')
            s.expr(); s.value()
        lx.need(')')
        if s.k - k0 != nargs: s.err('%s() takes %d values' % (n, nargs))
        if params is None:                      # an extern: its values in RF, RD, RC; its answer in RD
            s.k = k0; s.saveregs(k0)
            for j in range(nargs):
                r, d = T(k0 + 1 + j), ('RF', 'RD', 'RC')[j]
                s.op('GHI', r); s.op('PHI', d); s.op('GLO', r); s.op('PLO', d)
            s.call(e[2]); s.restregs(k0)
            if want: r = s.push(); s.op('GHI', 'RD'); s.op('PHI', r); s.op('GLO', 'RD'); s.op('PLO', r); s.sg[s.k] = e[4]
            return
        for j in range(nargs): s.st(T(k0 + 1 + j), params[j])
        s.k = k0
        s.saveregs(k0); s.call(e[2]); s.restregs(k0)
        if want: r = s.push(); s.op('GHI', 'RD'); s.op('PHI', r); s.op('GLO', 'RD'); s.op('PLO', r); s.sg[s.k] = e[4]

    def string(s, text, here=False):
        """here: only this function uses it (print, fopen, run): in its part. Else in the main part: another part may get it."""
        s.nstr += 1; lab = 'S%d' % s.nstr
        if here and s.ov: s.home[lab] = s.ov
        s.data.append((lab, 'DB', ','.join(str(c) for c in text) + ',0' if text else '0', len(text) + 1)); return lab

    def builtin(s, n, want):
        lx = s.lx
        if n == 'print':
            if want: s.err('print() gives no value')
            if lx.kind == 'id':
                e = s.find(lx.val)
                if not e or e[1] != 'b': s.err('print(name): name must be a u8 array')
                lab = e[2]; lx.next(); lx.need(')')
            elif lx.kind != 'str': s.err('print("text") expected')
            else: lab = s.string(lx.val, True); lx.next(); lx.need(')')
            s.used.add('PUTS'); s.saveregs(s.k); s.ldi16('RF', lab); s.call('_PUTS'); s.restregs(s.k); return
        if n in ('printu', 'putc', 'printi'):
            if want: s.err('%s() gives no value' % n)
            s.expr(); s.value(); lx.need(')'); r = T(s.k); s.k -= 1
            s.saveregs(s.k)
            if n == 'printu': s.used.add('PRINTU'); s.op('GHI', r); s.op('PHI', 'RF'); s.op('GLO', r); s.op('PLO', 'RF'); s.call('_PRINTU')
            elif n == 'printi': s.used.add('INT'); s.op('GHI', r); s.op('PHI', 'RF'); s.op('GLO', r); s.op('PLO', 'RF'); s.call('_PRINTI')
            else: s.used.add('PUTC'); s.op('GLO', r); s.call('_PUTC')
            s.restregs(s.k); return
        if n in ('q', 'ef', 'waitef', 'rtc'):
            if want and n in ('q', 'waitef'): s.err('%s() gives no value' % n)
            v = s.cexpr(); lx.need(')')
            lo, hi = {'q': (0, 3), 'ef': (1, 4), 'waitef': (1, 4), 'rtc': (0, 7)}[n]
            if v < lo or v > hi: s.err('n out of range: q 0-3, ef 1-4, rtc 0-7')
            if n == 'rtc':
                s.used.add('RTC'); s.saveregs(s.k); s.op('LDI', str(v)); s.call('_RTC'); s.restregs(s.k)
                r = s.push(); s.op('GHI', 'RD'); s.op('PHI', r); s.op('GLO', 'RD'); s.op('PLO', r)
                if not want: s.k -= 1
                return
            if n == 'q':
                if v < 2: s.op('SEQ' if v else 'REQ'); return
                s.used.add('BLINK'); s.saveregs(s.k); s.op('LDI', str(v - 1)); s.call('_BLINK'); s.restregs(s.k); return
            s.used.add('EF'); s.saveregs(s.k)
            s.op('LDI', str(v)); s.call('_WAITEF' if n == 'waitef' else '_EF'); s.op('PLO', 'RD')
            s.restregs(s.k)
            if n == 'ef':
                r = s.push(); s.op('GLO', 'RD'); s.op('PLO', r); s.op('LDI', '0'); s.op('PHI', r)
                if not want: s.k -= 1
            return
        if n == 'fopen':                        # fopen("name") or fopen(b): the name in a u8 array
            e = s.find(lx.val) if lx.kind == 'id' else None
            if e and e[1] == 'b': lab = e[2]; lx.next(); lx.need(')')
            elif lx.kind != 'str': s.err('fopen("name") expected')
            else: lab = s.string(lx.val, True); lx.next(); lx.need(')')
            s.used.add('FILE'); s.saveregs(s.k); s.ldi16('RF', lab); s.call('_FOPEN'); s.restregs(s.k)
            r = s.push(); s.op('GLO', 'RD'); s.op('PLO', r); s.op('LDI', '0'); s.op('PHI', r)
            if not want: s.k -= 1
            return
        if n == 'run':                          # run("cmd") or run(b): the line run as if typed (K_EXEC) - it does not come back
            if want: s.err('run() gives no value')
            e = s.find(lx.val) if lx.kind == 'id' else None
            if e and e[1] == 'b': lab = e[2]; lx.next(); lx.need(')')
            elif lx.kind != 'str': s.err('run("cmd") expected')
            else: lab = s.string(lx.val, True); lx.next(); lx.need(')')
            s.used.add('FILE'); s.used.add('ARGS'); s.saveregs(s.k); s.ldi16('RF', lab); s.call('_RUN'); s.restregs(s.k)
            return
        if n in ('fgets', 'args'):              # fgets(b): a line into the u8 array b -> its length, 65535 at the end
            e = s.find(lx.val) if lx.kind == 'id' else None     # args(b): the command line's words into b -> its length
            if not e or e[1] != 'b': s.err('the name of a u8 array expected')
            lx.next(); lx.need(')')
            s.used.add('FILE'); s.used.add('FGETS' if n == 'fgets' else 'ARGS'); s.saveregs(s.k); s.ldi16('RF', e[2]); s.ldi16('RC', e[3] - 1)
            s.call('_FGETS' if n == 'fgets' else '_ARGS'); s.restregs(s.k)
            r = s.push(); s.op('GHI', 'RD'); s.op('PHI', r); s.op('GLO', 'RD'); s.op('PLO', r)
            if not want: s.k -= 1
            return
        lx.need(')')
        if n == 'fgetc':
            if not want: s.err('fgetc() gives a value: use it')
            s.used.add('FILE'); s.saveregs(s.k); s.call('_FGETC'); s.restregs(s.k)
            r = s.push(); s.op('GHI', 'RD'); s.op('PHI', r); s.op('GLO', 'RD'); s.op('PLO', r)
            return
        if n in ('getc', 'key'):                # key(): the key waiting, or 0 (no wait) - in GETC's part
            s.used.add('GETC'); s.saveregs(s.k); s.call('_GETC' if n == 'getc' else '_KEY'); s.restregs(s.k)
            r = s.push(); s.op('GLO', 'RD'); s.op('PLO', r); s.op('LDI', '0'); s.op('PHI', r)
            if not want: s.k -= 1
            return
        if want: s.err('halt() gives no value')
        s.call('K_MAIN')

    # ---- statements (as tsc)
    def stmt(s):
        lx = s.lx; s.k = 0; s.flag = None
        if lx.take('{'):
            while not lx.take('}'):
                if lx.kind == 'eof': s.err('} expected')
                s.stmt()
            return
        if lx.take(';'): return
        s.marker()
        if lx.take('u8'): s.err('u8 arrays are declared outside functions')
        ty = s.taketype()
        if ty:
            while True:
                n = lx.name()
                if lx.is_('['): s.err('arrays are declared outside functions')
                a = s.var(n); s.add(n, 'v', a, 0, ty == 'int')
                if lx.take('='): s.k = 0; s.expr(); s.value(); s.st(T(1), a); s.k = 0
                if not lx.take(','): break
            lx.need(';'); return
        if lx.take('if'):
            lx.need('('); s.expr(); lx.need(')'); at = s.tojump()
            s.stmt()
            if lx.take('else'):
                end = s.new(); s.op('LBR', end); s.label(at); s.stmt(); s.label(end)
            else: s.label(at)
            return
        if lx.take('while'):
            top = s.label(); s.marker(); lx.need('(')
            if lx.kind == 'num':                    # while (1): no test; while (0): never
                v = lx.val; lx.next()
                if lx.is_(')'):
                    lx.need(')'); at = s.new()
                    if not v: s.op('LBR', at)
                else: s.pend = v; s.expr(); lx.need(')'); at = s.tojump()
            else: s.expr(); lx.need(')'); at = s.tojump()
            s.loops.append([at, top]); s.stmt()
            s.op('LBR', top); s.label(s.loops.pop()[0]); return
        if lx.take('for'):
            lx.need('(')
            if not lx.is_(';'): s.simple()
            lx.need(';'); top = s.label(); s.marker(); end = s.new()
            if not lx.is_(';'): s.k = 0; s.expr(); s.jump(s.test(), False, end)
            lx.need(';')
            body = s.new(); s.op('LBR', body)
            step = s.label()
            if not lx.is_(')'): s.simple()
            lx.need(')'); s.op('LBR', top); s.label(body)
            s.loops.append([end, step]); s.stmt()
            s.op('LBR', step); s.label(s.loops.pop()[0]); return
        if lx.take('break'):
            if not s.loops: s.err('break outside a loop')
            lx.need(';'); s.op('LBR', s.loops[-1][0]); return
        if lx.take('continue'):
            if not s.loops: s.err('continue outside a loop')
            lx.need(';'); s.op('LBR', s.loops[-1][1]); return
        if lx.take('return'):
            if not lx.is_(';'):
                if not s.fn[3][1]: s.err('a void function returns no value')
                s.expr(); s.value(); r = T(s.k); s.op('GHI', r); s.op('PHI', 'RD'); s.op('GLO', r); s.op('PLO', 'RD')
            elif s.fn[3][1]: s.err('return: a value expected')
            lx.need(';'); s.op('SEP', 'R5'); return
        s.simple(); lx.need(';')

    def simple(s):
        lx = s.lx; s.k = 0; s.flag = None
        n = lx.name()
        if lx.is_('('): return s.fcall(n, False)
        e = s.find(n)
        if not e or e[1] not in ('v', 'a', 'b'): s.err('%s is not a variable' % n)
        if e[1] == 'b':
            lx.need('['); s.expr(); s.value(); lx.need(']')
            r = T(1); s.belement(r, e[2]); s.op('GHI', 'RF'); s.op('PHI', r); s.op('GLO', 'RF'); s.op('PLO', r)
            def ld():
                d = T(s.k); s.op('GHI', T(1)); s.op('PHI', 'RF'); s.op('GLO', T(1)); s.op('PLO', 'RF')
                s.op('LDN', 'RF'); s.op('PLO', d); s.op('LDI', '0'); s.op('PHI', d)
            def sv():
                v = T(s.k); s.op('GHI', T(1)); s.op('PHI', 'RF'); s.op('GLO', T(1)); s.op('PLO', 'RF')
                s.op('GLO', v); s.op('STR', 'RF')
        elif e[1] == 'a':
            lx.need('['); s.expr(); s.value(); lx.need(']')
            r = T(1); s.element(r, e[2]); s.op('GHI', 'RF'); s.op('PHI', r); s.op('GLO', 'RF'); s.op('PLO', r)   # T1 = the address
            def ld():
                d = T(s.k); s.op('GHI', T(1)); s.op('PHI', 'RF'); s.op('GLO', T(1)); s.op('PLO', 'RF')
                s.op('LDA', 'RF'); s.op('PHI', d); s.op('LDN', 'RF'); s.op('PLO', d)
            def sv():
                v = T(s.k); s.op('GHI', T(1)); s.op('PHI', 'RF'); s.op('GLO', T(1)); s.op('PLO', 'RF')
                s.op('GHI', v); s.op('STR', 'RF'); s.op('INC', 'RF'); s.op('GLO', v); s.op('STR', 'RF')
        else:
            ld = lambda: s.ld(e[2], T(s.k))
            sv = lambda: s.st(T(s.k), e[2])
        if lx.take('='): s.expr(); s.value(); return sv()
        op = lx.val if lx.kind == 'op' else ''
        if op not in ('++', '--', '+=', '-=', '*=', '/=', '%=', '&=', '|=', '^='): s.err('= expected')
        lx.next()
        r = s.push(); ld(); s.sg[s.k] = e[1] != 'b' and e[4]
        if op in ('++', '--'): s.op('INC' if op == '++' else 'DEC', r); return sv()
        s.expr(); s.value(); b = T(s.k); s.sg[s.k - 1] = s.sg[s.k - 1] or s.sg[s.k]; s.k -= 1
        s.binop(op[0], r, b); sv()

    # ---- the program
    def program(s):
        lx = s.lx
        while lx.kind != 'eof':
            if lx.take('const'):
                n = lx.name(); lx.need('='); s.add(n, 'c', s.cexpr()); lx.need(';'); continue
            if lx.take('void'): s.function(lx.name(), False); continue
            if lx.take('extern'): s.extern(); continue
            if lx.take('overlay'):
                s.ov = s.cexpr()
                if not 1 <= s.ov <= 9: s.err('overlay: a part 1-9 expected')
                if lx.take('void'): s.function(lx.name(), False)
                else:
                    ty = s.taketype()
                    if not ty: s.err('overlay n: a function expected')
                    n = lx.name()
                    if not lx.is_('('): s.err('overlay n: a function expected')
                    s.function(n, True, ty == 'int')
                s.ov = 0; continue
            if lx.take('u8'):
                while True:
                    n = lx.name(); lx.need('[')
                    sz = s.cexpr(); lx.need(']')
                    if not 1 <= sz <= 16000: s.err('a u8 array of 1-16000 expected')
                    s.nstr += 1; lab = 'B%d_%s' % (s.nstr, n); s.bss.append((lab, sz)); s.add(n, 'b', lab, sz)
                    if not lx.take(','): break
                lx.need(';'); continue
            ty = s.taketype()
            if not ty: s.err('u16, int, u8, void or const expected')
            sg = ty == 'int'
            n = lx.name()
            if lx.is_('('): s.function(n, True, sg); continue
            while True:
                if lx.take('['):
                    sz = s.cexpr(); lx.need(']')
                    if not 1 <= sz <= 2000: s.err('an array of 1-2000 expected')
                    s.nstr += 1; lab = 'A%d_%s' % (s.nstr, n); s.bss.append((lab, 2 * sz)); s.add(n, 'a', lab, 0, sg)
                    s.asize[lab] = sz
                else:
                    init = s.cexpr() if lx.take('=') else None
                    s.add(n, 'v', s.var(n, init), 0, sg)
                if not lx.take(','): break
                n = lx.name()
            lx.need(';')
        m = s.find('main')
        if not m or m[1] != 'f': raise Error(lx.line, 'no main()')
        return s.asm(m[2])

    def extern(s):
        """extern "NAME.LIB";  or  extern u16 name(u16, int b);  (void, u16 or int; 3 values at most, their names
        not needed): a routine in that file, its label the name - its values come in RF, RD, RC, its answer in RD."""
        lx = s.lx
        if lx.kind == 'str':
            if s.extfile is not None: s.err('one extern file only')
            s.extfile = lx.val.decode('latin-1'); lx.next(); lx.need(';'); return
        if lx.take('void'): val, sg = False, False
        else:
            ty = s.taketype()
            if not ty: s.err('void, u16 or int expected')
            val, sg = True, ty == 'int'
        n = lx.name(); lx.need('(')
        k = 0
        if not lx.is_(')'):
            while True:
                if not s.taketype(): s.err('u16 or int expected')
                if lx.kind == 'id': lx.name()
                k += 1
                if not lx.take(','): break
        lx.need(')')
        if k > 3: s.err('an extern takes 3 values at most')
        lx.need(';')
        s.add(n, 'f', n, (k, val, None), sg)

    def function(s, n, val, sg=False):
        lx = s.lx; lx.need('(')
        params = []
        if not lx.is_(')'):
            while True:
                ty = s.taketype()
                if not ty: s.err('u16 or int expected')
                params.append((lx.name(), ty == 'int'))
                if not lx.take(','): break
        lx.need(')')
        labs = [s.var('') for p in params]           # (V12_: a parameter's - numbered only)
        e = s.add(n, 'f', 'F_' + n, (len(params), val, labs), sg)
        s.nglob = len(s.syms); s.fn = e
        for (p, psg), lab in zip(params, labs): s.add(p, 'v', lab, 0, psg)
        if not lx.is_('{'): s.err('{ expected')
        if s.ov:
            s.op('PART', '%d' % s.ov); s.ovf.add(n)
            if s.ov not in s.ovs: s.ovs.append(s.ov); s.op('DB', '%d' % s.ov); s.op('DW', '_OVID')
        s.label(('P_' if s.ov else 'F_') + n)
        s.marker()
        s.stmt()
        s.op('SEP', 'R5')
        if s.g and not s.ov:                    # its parameters' and variables' records (never run: after SEP R5)
            s.label('D_' + n)
            for x in s.syms[s.nglob:]:
                if x[1] == 'v': s.code += [(None, None, l, 0) for l in s.dbgrec(x)]
            s.op('DB', '0')
        if s.ov:                                # its stub, in the main part: what the others call
            s.op('ENDP'); s.label('F_' + n); s.call('_OVCALL'); s.op('DB', '%d' % s.ov); s.op('DW', 'P_' + n); s.op('SEP', 'R5')
        del s.syms[s.nglob:]; s.fn = None

    # ---- the runtime: only what the program uses, from LTOS/cc.lib (CC.PRG's CC.LIB: the same text)
    PARTS = ('PUTS', 'PUTC', 'GETC', 'PRINTU', 'MUL', 'DIV', 'MOD', 'DM', 'BLINK', 'RTC', 'FILE', 'FGETS', 'EF', 'INT', 'ARGS')
    KS = ('KS_MNTCHK', 'KS_FINDN', 'KS_DATTR', 'KS_FOPEN', 'KS_FREAD', 'KS_DATBUF', 'KS_STAMPV', 'KS_ARGP',
          'KS_RCLOSE', 'KS_LINE')

    def asm(s, main):
        """The .ASM, in the order a one-pass compiler (CC.PRG) can write it: HEAD; the code; the runtime's parts used
        (the kernel's names after FILE); the strings and initial values; the variables (zeroed by HEAD)."""
        lib = lib_parts()
        need = set(s.used)
        if need & {'DIV', 'MOD'}: need.add('DM')
        if 'INT' in need: need |= {'PRINTU', 'DM'}       # (_PRINTI ends in _PRINTU; _SDIV / _SMOD use _DM)
        lines = list(lib['HEAD'])
        if s.g: lines += ["        DB      'CDBG'", '        DW      _DBGV,_DBGE']
        for lab, op, arg, _ in s.code:
            if op is None and lab is None: lines.append(arg)
            elif op is None: lines.append('%s:' % lab)
            else: lines.append('        %-7s %s' % (op, arg) if arg else '        %s' % op)
        for name in s.PARTS:
            if name not in need: continue
            lines += lib[name]
            if name == 'FILE':                  # its calls are the kernel's own routines (it checks the kernel)
                ks = ksyms(); lines += ['%-9s EQU     0%04XH' % (n, ks[n]) for n in s.KS]
                s.bss += [('_FCNT', 2), ('_FPTR', 2), ('_FEOF', 1), ('_FN11', 11)]
        if s.extfile is not None: lines += ext_lines(s.extfile, s.lx.line)
        if s.ovs:                               # parts: what calls and loads them, their files' name
            lines += ext_lines('OVL.LIB', s.lx.line)
            lines += ["_OVN:   DB      '%sOVL'" % (s.pname + '1').ljust(8)[:8], '_OVNL   EQU     %d' % len(s.pname)]
        def data(part):
            for lab, kind, text, _ in s.data:
                if s.home.get(lab, 0) != part: continue
                parts = text.split(',')
                step = 16 if kind == 'DB' else 8
                for i in range(0, len(parts), step):
                    lines.append('%-7s %s      %s' % ((lab + ':') if i == 0 else '', kind, ','.join(parts[i:i + step])))
        data(0)
        if s.g:                                 # the program's names, for DBG
            lines.append('_DBGV:')
            for e in s.syms:
                if e[1] in 'vabf' and not (e[1] == 'f' and (not e[2].startswith('F_') or e[0] in s.ovf)): lines += s.dbgrec(e)
            lines.append('        DB      0')
        for p in sorted(set(s.home.values())):  # the parts' own texts
            lines.append('        PART    %d' % p); data(p); lines.append('        ENDP')
        lines.append('_BSS:')
        for lab, n in s.bss: lines.append('%-7s DS      %d' % (lab + ':', n))
        if s.ovs: lines.append('_OVV:   DS      36')
        lines.append('_BEND:')
        if s.g: lines.append('_DBGE   EQU     _BEND' + ('+8000H' if s.ovs else ''))    # (the top bit: in parts, for DBG)
        if s.ovs: lines.append('_OVID   EQU     %d+_BSS' % s.sum)
        lines.append('        END')
        return '\n'.join(lines) + '\n'


LIB = os.path.join(HERE, '..', 'LTOS', 'cc.lib')


def lib_parts():
    """cc.lib -> {part: [lines]} (a part starts at its ;@NAME line)."""
    parts, cur = {}, None
    for l in open(LIB).read().split('\n'):
        if l.startswith(';@'): cur = l[2:]; parts[cur] = []
        elif cur: parts[cur].append(l.expandtabs(8))     # (CC.LIB's tabs: spaces to the next 8th column)
    return parts


EXTDIRS = [os.path.join(HERE, '..', 'LTOS'), os.path.join(HERE, '..', 'LTOS', 'out')]       # (out: FILE.LIB) where an extern file is looked for on the Mac (then the name as given)


def ext_lines(name, line):
    """An extern file's lines as CC copies them: CRs left out, Tabs as spaces to the next 8th column, up to its first
    line starting ";@"; 126 characters a line at most. A line ";@+NAME" goes on with the file NAME (found the same way)."""
    base = name.rsplit('/', 1)[-1]
    for d in EXTDIRS:
        for f in (base, base.lower()):
            p = os.path.join(d, f)
            if os.path.exists(p): break
        else: continue
        break
    else:
        p = name
        if not os.path.exists(p): raise Error(line, 'the extern file is not in /LIB or here')
    out = []
    for l in open(p, encoding='latin-1').read().replace('\r', '').split('\n'):
        if l.startswith(';@+'): out += ext_lines(l[3:].strip(), line); break     # it goes on in that file
        if l.startswith(';@'): break
        out.append(l[:126].expandtabs(8))
    if out and out[-1] == '': out.pop()
    return out


def compile_text(src, g=False, name='PROG'):
    return Native(src, g, name).program()


A18 = os.path.join(HERE, '..', 'Firmware-Math', 'scratchpad', 'a18')


def assemble(asm_text, base):
    """a18 the text -> (the .PRG bytes, {symbol: address}) - base: the file name to use (without extension)."""
    src, lst, hexf = base + '.ASM', base + '.LST', base + '.HEX'
    open(src, 'w').write(asm_text)
    r = subprocess.run([A18, src, '-l', lst, '-o', hexf], capture_output=True, text=True)
    listing = open(lst).read()
    bad = [l for l in listing.split('\n') if l[:1].isalpha() and l[1:3] == '  ']
    if bad or 'No Errors' not in r.stdout and not ' 0 Error' in r.stdout and 'Error' in r.stdout:
        raise SystemExit('a18: ' + r.stdout + '\n'.join(bad[:10]))
    mem = {}
    for ln in open(hexf).read().split('\n'):
        ln = ln.strip()
        if not ln.startswith(':') or ln[7:9] != '00': continue
        n, a = int(ln[1:3], 16), int(ln[3:7], 16)
        for i in range(n): mem[a + i] = int(ln[9 + 2 * i:11 + 2 * i], 16)
    import re
    syms = dict((n, int(v, 16)) for v, n in re.findall(r'([0-9a-fA-F]{4})  ([A-Za-z_][A-Za-z0-9_]*)', listing))
    hdr = bytes(mem[a] for a in range(0x2FFA, 0x3000))
    size = hdr[2] << 8 | hdr[3]
    if syms['_BEND'] > PTOP: raise SystemExit('the program runs to $%04X: past $6BFF' % syms['_BEND'])
    return hdr + bytes(mem.get(0x3000 + i, 0) for i in range(size)), syms


def main():
    a = [x for x in sys.argv[1:] if not x.startswith('-')]
    if not a: print(__doc__); return 1
    src = open(a[0], encoding='latin-1').read()
    try: text = compile_text(src, '-g' in sys.argv, os.path.splitext(os.path.basename(a[0]))[0])
    except Error as e: print('%s %s' % (a[0], e)); return 1
    base = os.path.splitext(a[0])[0]
    open(base + '.ASM', 'w').write(text)
    if '-p' in sys.argv and '\n        PART ' in text:       # in parts: NAME.PRG, NAME1.OVL ...
        sys.path.insert(0, os.path.join(HERE, '..', 'LTOS'))
        import asmparts
        if len(os.path.basename(base)) > 7: raise SystemExit('7 letters at most in the name of a program with parts (NAME1.OVL)')
        files, syms = asmparts.assemble(text)
        if syms['_BEND'] > asmparts.WIN: raise SystemExit('The main part is %d bytes too big' % (syms['_BEND'] - asmparts.WIN))
        for k, d in files.items():
            f = base + ('%d.OVL' % k if k else '.PRG'); open(f, 'wb').write(d); print('%s: %d bytes' % (f, len(d)))
        print('the main part: %d of %d bytes, with its variables' % (syms['_BEND'] - PRGORG, asmparts.WIN - PRGORG))
    elif '-p' in sys.argv:
        prg, syms = assemble(text, base)
        open(base + '.PRG', 'wb').write(prg)
        print('%s -> %s.PRG: %d bytes (code and strings), to $%04X with the variables' % (a[0], base, len(prg) - 6, syms['_BEND']))
    else: print('%s -> %s.ASM' % (a[0], base))
    return 0


if __name__ == '__main__':
    sys.exit(main())
