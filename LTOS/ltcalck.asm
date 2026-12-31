; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltcalck.asm - the third part of /LIB/LTCALC.OVL: LTCALC's ^K, all its keys on one screen (Craig, 2026-12-30). Read into
;   the kernel's two file buffers each time, as ^D's part is (ltcalcb.asm). A key LTCALC gains goes here too.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ltcksyms.inc"

        ORG     KS_DATBUF
        DW      POOL            ; (LTCALC checks it)
        SEP     R4
        DW      CLS
        LOAD    R8, KEYS
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      RKEYV
        SEP     R4
        DW      REDRAW
        LBR     MAINL
KEYS:   DB      'LTCALC: ALL THE KEYS (^K)     ^S is Ctrl and S',0DH,0AH,0DH,0AH
        DB      'Arrows Tab Enter  move, and finish what you typed',0DH,0AH
        DB      'PgUp PgDn Home    20 rows up or down; cell A1',0DH,0AH
        DB      '^G  go to a cell, such as AB120',0DH,0AH,0DH,0AH
        DB      '^E  edit the cell',0DH,0AH
        DB      'Backspace  empty the cell',0DH,0AH
        DB      '^C  copy: then C the cell, R its row, L its column',0DH,0AH
        DB      '^V  paste at the cursor; formulas follow',0DH,0AH
        DB      '^R  then I insert a row above, D delete this row',0DH,0AH
        DB      '^L  then I insert a column left, D delete this column',0DH,0AH
        DB      '^D  the column drawn as bars',0DH,0AH,0DH,0AH
        DB      '^S  save',0DH,0AH
        DB      '^A  save as (NAME.CSV: the values as CSV)',0DH,0AH
        DB      '^O  open a sheet or a .CSV file',0DH,0AH
        DB      '^Q  leave LTCALC',0DH,0AH,0DH,0AH
        DB      'Esc  drop what you typed',0DH,0AH
        DB      '=   starts a formula: =A1+B2*3  =SUM(A1:A9)',0DH,0AH
        DB      '    SUM AVG MIN MAX COUNT',0DH,0AH,0DH,0AH
        DB      'Any key: the sheet',0
KEND:
        END
