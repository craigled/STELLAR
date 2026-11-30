# Werewolves: printed text moves to conv/NAME.BTX (part k: "#k" then its lines); in the program it becomes
# TYPE "/BASIC/NAME.BTX",k. (1) a run of whole PRINT lines (split where a GOTO/GOSUB lands) -> one TYPE line;
# (2) inside a line, a run of PRINT statements (PRINT, PRINT "x"; the first may follow THEN) -> one TYPE, if long enough.
import re, sys
import os
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'work') + '/'   # (fixed/ conv/: the work, made here)
for _d in ('fixed', 'conv'): os.makedirs(D + _d, exist_ok=True)
MIN = int(sys.argv[1]); names = sys.argv[2:]
def stmts(body):
    out, q, cur = [], 0, ''
    for c in body:
        if c == '"': q ^= 1
        if c == ':' and not q: out.append(cur); cur = ''
        else: cur += c
    return out + [cur]
PR = re.compile(r'^(\s*(?:.*\bTHEN\s*)?)PRINT\s*(?:"([^"]*)")?\s*$')
for name in names:
    ls = [l.rstrip('\n') for l in open(D + 'fixed/RC-%s.txt' % name, encoding='latin-1')]
    code = ' '.join(re.sub(r'"[^"]*"', '', l) for l in ls)
    tg = set()
    for m in re.finditer(r'(GOTO|GOSUB|THEN|RESTORE)\s*([\d,\s]+)', code): tg |= set(re.findall(r'\d+', m.group(2)))
    parts = []
    def typ(run): parts.append(run); return 'TYPE %d' % len(parts)
    def text(l):
        m = re.match(r'(\d+) PRINT ?(?:"([^"]*)")?$', l)
        return None if not m else (m.group(2) or '')
    out, i = [], 0
    while i < len(ls):
        j = i
        while j < len(ls) and text(ls[j]) is not None and (j == i or ls[j].split()[0] not in tg): j += 1
        run = [text(l) for l in ls[i:j]]
        if j - i >= 2 and sum(len(t) for t in run) > 40:
            out.append('%s %s' % (ls[i].split()[0], typ(run))); i = j; continue
        n, body = ls[i].split(' ', 1)
        if body.startswith(('REM', 'DATA')): out.append(ls[i]); i += 1; continue
        ss, new, k = stmts(body), [], 0
        while k < len(ss):
            m = PR.match(ss[k])
            if not m: new.append(ss[k]); k += 1; continue
            pre, run, e = m.group(1), [m.group(2) or ''], k + 1
            while e < len(ss):
                m2 = PR.match(ss[e])
                if not m2 or m2.group(1).strip(): break
                run.append(m2.group(2) or ''); e += 1
            if sum(len(t) for t in run) >= MIN: new.append(pre + typ(run))
            else: new += ss[k:e]
            k = e
        out.append(n + ' ' + ':'.join(new)); i += 1
    assert not ls[0].startswith('1 '); out.insert(0, '1 TYPE "/BASIC/%s.BTX",0' % name)
    assert not any(t.startswith('#') for p in parts for t in p)
    open(D + 'conv/RC-%s.txt' % name, 'w', encoding='latin-1').write('\n'.join(out) + '\n')
    open(D + 'conv/%s.BTX' % name, 'w', encoding='latin-1', newline='').write(''.join('#%d\r\n' % (k + 1) + ''.join(t + '\r\n' for t in p) for k, p in enumerate(parts)))
    print(name, len(ls), '->', len(out), 'lines;', sum(len(l) for l in ls), '->', sum(len(l) for l in out), 'chars;', len(parts), 'parts')
