# Each saved game LOADed into RCBASIC on the simulated Elf2K and played to its end by a little player: when the game
# has gone quiet at a question (cue in the new output), the next answer is typed. Transcript: play/NAME.txt
#   play.py NAME [NAME ...]
import os, re, sys, itertools
L = os.path.expanduser('~/Projects/stellar-1802/LTOS'); sys.path.insert(0, L); os.chdir(L)
import build, verify_phase0 as V, verify_phase1 as P1, verify_phase2 as P2, verify_phase3 as P3, verify_rcbasic as R
G = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'work')   # (fixed/ conv/ out/ play/: the work, made here)
OUT = os.path.join(G, 'out'); PD = os.path.join(G, 'play'); os.makedirs(PD, exist_ok=True)
def cyc(*a): c = itertools.cycle(a); return lambda t: next(c)
def letters():
    st = {'lo': 65, 'hi': 90, 'g': None}
    def f(t):
        if st['g'] is not None:
            if 'TOO LOW' in t: st['lo'] = st['g'] + 1
            elif 'TOO HIGH' in t: st['hi'] = st['g'] - 1
            else: st['lo'], st['hi'] = 65, 90
        st['g'] = (st['lo'] + st['hi']) // 2; return chr(st['g'])
    return f
def wolf():
    moves = itertools.cycle('I N E S W U D H C P F R T N W S E D U M F R'.split()); st = {'n': 0}
    def f(t):
        st['n'] += 1; return 'Q' if st['n'] > 140 else next(moves)
    return f
WOLF = [('YOUR NAME', cyc('CRAIG')), ('WANT TO DO', wolf()), ('ITEM REQUIRED', cyc('1', '4', '2', '0')), ('UNITS OF FOOD', cyc('3')),
        ('WHICH WEAPON', cyc('1', '2')), ('?', cyc('1'))]
GAMES = {   # cue -> answer (a function of the new output); the first cue found wins
 'TRAP':     [('INSTRUCTIONS', cyc('Y')), ('Hit enter', cyc('')), ('Guess #', cyc('1,100', '20,80', '90,10', '50,50', '30,40', '60,60')), ('Try again', cyc('Y', 'N'))],
 '23MATCHE': [('READY', cyc('')), ('REMOVE', cyc('1', '2', '3', '5', '1')), ('ANOTHER', cyc('Y', 'N'))],
 'LETTERS':  [('BEGIN', cyc('')), ('guess', letters()), ('Try again', cyc('Y', 'N'))],
 'BLACKJAC': [('1 AND 100', cyc('42')), ('STARTING WITH', cyc('200')), ('WAGER', cyc('20', '500', '5', '30')), ('HIT', cyc('Y', 'N', 'N')), ('PLAY AGAIN', cyc('Y', 'Y', 'N'))],
  'WOLF1': WOLF, 'WOLF2': WOLF,
 'SLOTS':    [('BEGIN', cyc('')), ('quit', cyc('N', 'Y')), ('[1;48H', cyc('10', '20', '100', '200', '0', '50', '0'))],
}
class Bot:
    def __init__(s, u, rules, limit):
        s.u, s.rules, s.pos, s.n, s.quiet, s.limit, s.sent = u, rules, 0, -1, 0, limit, 0
    def __call__(s):
        u = s.u
        if u.q: return
        if u.later: return s.orig()
        if len(u.out) != s.n: s.n = len(u.out); s.quiet = 0; return
        s.quiet += 1
        if s.quiet < 300 or s.sent >= s.limit: return
        t = bytes(u.out[s.pos:]).decode('latin1')
        best = max(s.rules, key=lambda r: t.rfind(r[0]) + len(r[0]) - (999 if r[0] == '?' else 0))   # the cue printed last ('?': if none)
        if best[0] in t:
                cue, ans = best
                u.q = list(ans(t).encode() + b'\r'); s.pos = len(u.out); s.sent += 1; s.quiet = 0; return
kimg, _ = build.kernel(); mem, _, _ = build.build(kimg)
cf0, _, _ = P1.installed_full(mem, 16384)
def put(m):
    open(os.path.join(m, 'RCBASIC.PRG'), 'wb').write(R.prg())
    for f in os.listdir(OUT):
        if f.endswith('.BAS'): open(os.path.join(m, f), 'wb').write(open(os.path.join(OUT, f), 'rb').read())
    os.makedirs(os.path.join(m, 'BASIC'), exist_ok=True)
    for f in ('WOLF1.BTX', 'WOLF2.BTX'): open(os.path.join(m, 'BASIC', f), 'wb').write(open(os.path.join(G, 'conv', f), 'rb').read())
img0, _ = P2.mac(V.image(cf0, 16384), put)
for name in sys.argv[1:]:
    cf = __import__('cftest_verify').CF(sectors=16384); P1.load_image(cf, img0)
    later = [('LTOS> ', b'RCBASIC\r'), ('Riley', b'LOAD "%s.BAS"\r' % name.encode()), ('BAS"\r\n\r\n\r>', b'RUN\r')]
    b = V.Elf2K(cf, keys=b'', later=later); b.rtc = P3.clock(); b.STALL = 6
    bot = Bot(b.u, GAMES[name], 200); bot.orig = b.u.feed; b.u.feed = bot
    s = b.boot_rom(int(os.environ.get('CAP', '1500000000')))
    t = b.text(); open(os.path.join(PD, name + '.raw'), 'w').write(repr(t[-1500:])); i = t.find('RUN\r')
    tr = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', t[i:]).replace('\r', '').replace('\x07', '')
    open(os.path.join(PD, name + '.txt'), 'w').write(tr)
    errs = re.findall(r'ERROR:\d+[^\n]*', tr)
    print('%-9s %s; %d answers; ends %r; errors: %s' % (name, s, bot.sent, tr.strip()[-60:], errs or 'none'))
