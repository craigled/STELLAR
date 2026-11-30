# The 7 games' fixes; fixed/RC-NAME.txt. WOLF1/WOLF2 are also slimmed (REMs that nothing jumps to dropped, :REM tails cut).
import re
import os
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'work') + '/'   # (fixed/ conv/: the work, made here)
for _d in ('fixed', 'conv'): os.makedirs(D + _d, exist_ok=True)
def load(n): return [l.rstrip('\r\n') for l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'original', 'RC-%s.txt' % n), encoding='latin-1') if l.strip()]
def sub(ls, old, new, nth=0):
    hits = [i for i, l in enumerate(ls) if l == old]; assert hits, old; ls[hits[nth]] = new
def save(n, ls): open(D + 'fixed/RC-%s.txt' % n, 'w', encoding='latin-1').write('\n'.join(ls) + '\n')
def slim(ls):
    code = ' '.join(re.sub(r'"[^"]*"', '', l) for l in ls)
    tg = set()
    for m in re.finditer(r'(GOTO|GOSUB|THEN|RESTORE)\s*([\d,\s]+)', code): tg |= set(re.findall(r'\d+', m.group(2)))
    out = []
    for l in ls:
        n, rest = l.split(' ', 1)
        if rest.startswith('REM'):
            if n in tg: out.append(n + ' REM')
            continue
        q = 0; cut = None                                   # a :REM outside quotes
        for i, c in enumerate(rest):
            if c == '"': q ^= 1
            elif not q and rest[i:i+4] == ':REM': cut = i; break
        out.append(n + ' ' + (rest[:cut] if cut is not None else rest))
    return out
t = load('TRAP')
sub(t, '245 PRINT "Games played: ";P;"  Games won: ";W;"  Games Lost:";P-W;"  WIN ratio: ";(W*100)/P;"%"',
       '245 IF P>0 PRINT "Games played: ";P;"  Games won: ";W;"  Games Lost:";P-W;"  WIN ratio: ";(W*100)/P;"%"')
sub(t, '530 PRINT "Here are your status:"', '525 PRINT "Here are your stats:"')
save('TRAP', t)
s = load('SLOTS'); sub(s, '80 REM ** UPDATED BY: DAVE RUNKLE, 11-29-2015 **', '85 REM ** UPDATED BY: DAVE RUNKLE, 11-29-2015 **'); save('SLOTS', s)
b = load('BLACKJACK'); sub(b, '995 PRINT "NOT BAD! YOU WON";F-Fl;" DOLLARS AT THE EDUSYSTEM CASINO."', '995 PRINT "NOT BAD! YOU WON ";F-F1;" DOLLARS AT THE EDUSYSTEM CASINO."'); save('BLACKJACK', b)
save('23MATCHES', load('23MATCHES')); save('LETTERS', load('LETTERS'))
for n, f in (('WEREWOLVES1', 'WOLF1'), ('WEREWOLVES2', 'WOLF2')):
    w = load(n)
    sub(w, '4130 PRINT "East      - Moves seat."', '4135 PRINT "East      - Moves east."')
    if n == 'WEREWOLVES1':
        sub(w, '2090 GOSUB 5030', '2490 GOSUB 5030')
        i = [k for k, l in enumerate(w) if l.startswith('3190 ')][0]; w[i] = w[i].replace('FOOD=INT(FOOD/4)', 'FOOD=FOOD/4')
    save(f, slim(w))
    print(f, sum(len(l) for l in w), '->', sum(len(l) for l in slim(w)), 'chars')
