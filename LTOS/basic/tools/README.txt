How the games in LTOS/basic were made (2026-11-30), on the simulated Elf2K (the LTOS test harness):
  original/   the 7 RC BASIC L2 listings as downloaded from the Retro Elf Software Library
              (www.astrorat.com/cosmacelf/1802programs.html)
  fix.py      the fixes -> work/fixed/   (TRAP: divide by 0, line 530 twice; BLACKJACK: Fl for F1; SLOTS: line 80
              twice; WEREWOLVES1: 2090 for 2490, INT(); both Werewolves: line 4130 twice, REMs nothing jumps to dropped)
  conv.py 12 WOLF1 WOLF2   printed text -> work/conv/NAME.BTX parts, read by RCBASIC's TYPE (the programs fit then)
  bas_make.py FILE...      each listing typed into RCBASIC, SAVEd: work/out/NAME.BAS
  play.py NAME...          each game LOADed and played to its end by a little player: work/play/NAME.txt
