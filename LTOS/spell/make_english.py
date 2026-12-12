# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""spell/make_english.py - english.txt, SPELL's English words (one a line, lower case), from SCOWL 2020.12.07 size 35:
its english-, american- and british-words and contractions (so color and colour, realize and realise all pass), and
the capitalised words (names and places: Ireland, Dublin) at size 50. No possessives (dog's): SPELL tries a word
without its 's. SCOWL is Kevin Atkinson's (http://wordlist.aspell.net); its notice is SCOWL-COPYRIGHT.txt,
which must go with the list.

    python3 make_english.py PATH-TO/scowl-2020.12.07     -> english.txt (build.py makes ENGLISH.DIC from it)
"""
import glob, os, sys
TOP = 35
KINDS = ('english-words', 'american-words', 'british-words', 'english-upper', 'american-upper', 'british-upper',
         'english-contractions', 'american-contractions', 'british-contractions')
words = set()
for f in glob.glob(os.path.join(sys.argv[1], 'final', '*')):
    kind, _, lvl = os.path.basename(f).rpartition('.')
    if kind in KINDS and lvl.isdigit() and int(lvl) <= (50 if kind.endswith('upper') else TOP):
        for w in open(f, encoding='latin-1'):
            w = w.strip().lower()
            if w and w.isascii() and all(c.isalpha() or c == "'" for c in w) and len(w) <= 30: words.add(w)
words = {w for w in words if not (w.endswith("'s") and w[:-2] in words)}
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'english.txt'), 'w').write('\n'.join(sorted(words)) + '\n')
print(len(words), 'words')
