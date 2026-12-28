# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""SH: $? after NAME=$(command) is the command's, as in sh (until 2026-12-28 it was always 0): for the next command, && || !
if while until case and set -e; and FETCH's Ctrl-C in a script.       python3 LTOS/verify_shstat.py
"""
import re, sys
import webcard as W

STAT = b'''K=$(CAT NONE.TXT)
echo 1 st $? [$K]
K=$(CAT NONE.TXT) || echo 2 failed
K=$(CAT NONE.TXT) && echo 3 WRONG
K=$(ECHO hi) && echo 4 ok $K
K=$(ECHO hi) || echo 5 WRONG
false || K=$(ECHO six); echo $K
true && K=$(CAT NONE.TXT); echo 7 st $?
false && K=$(ECHO eight); echo 8 st $? [$K]
if K=$(CAT NONE.TXT); then echo 9 WRONG; else echo 9 no; fi
if K=$(ECHO yes); then echo 10 $K; else echo 10 WRONG; fi
if ! K=$(CAT NONE.TXT); then echo 11 not; fi
! K=$(ECHO hi); echo 12 st $?
echo 13 $(CAT NONE.TXT) && echo 13 echo worked
A=5; echo 14 st $?
K=$(CAT NONE.TXT) B=6; echo 15 st $? $B
while K=$(CAT NONE.TXT); do echo 16 WRONG; break; done
until K=$(ECHO x); do echo 17 WRONG; done
case b in a) echo WRONG;; b) K=$(CAT NONE.TXT) || echo 18 failed;; *) echo WRONG;; esac
set -e
K=$(CAT NONE.TXT) || echo 19 failed
echo 20 $(CAT NONE.TXT) goes on
K=$(CAT NONE.TXT)
echo 21 WRONG
'''
STATW = ['1 st 1 []', '2 failed', '4 ok hi', 'six', '7 st 1', '8 st 1 []', '9 no', '10 yes', '11 not', '12 st 1', '13', '13 echo worked',
         '14 st 0', '15 st 1 6', '18 failed', '19 failed', '20 goes on']

ASK = b'K=$(FETCH -p "Key? ") || exit 3\necho got $K\n'
ASKE = b'set -e\nK=$(FETCH -p "Key? ")\necho got $K\n'
OUTER = b'ASK || exit\necho outer went on\n'


def main():
    rep = W.Report('SHSTAT')
    got, card = W.run({'/ST.SH': STAT}, ['ST'])
    g = [l for l in got['ST'] if re.match(r'\d+( |$)|six$', l)]
    rep('NAME=$(command): $? && || ! if while until case set -e', [l.rstrip() for l in g] == STATW, got['ST'])
    rep('nothing left behind', card.read('/_SHOUT.TMP') is None)
    st = [('LTOS> ', '')]
    for c, k in (('ASK', '\x03'), ('ECHO $?', ''), ('ASK', 'x'), ('ASKE', '\x03'), ('OUTER', '\x03'), ('OUTER', 'y'), ('VER', '')):
        st += [('@0.3', c + '\r')] + ([('Key? ', ''), ('@0.3', k)] if k else []) + [('LTOS> ', '')]
    t, _ = W.steps({'/ASK.SH': ASK, '/ASKE.SH': ASKE, '/OUTER.SH': OUTER}, st)
    p = [x.strip().split('\n') for x in t.replace('\r', '').split('LTOS> ')[1:]]
    said = {i: x for i, x in enumerate(p)}
    rep('FETCH, Ctrl-C: || exit stops the script; a key goes on', 'got' not in ''.join(said[0]) and said[2][-1] == 'got x', p)
    rep('... set -e too; and a script that ran it', 'got' not in ''.join(said[3]) and 'went on' not in ''.join(said[4]) and said[5][-2:] == ['got y', 'outer went on'], p)
    return rep.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
