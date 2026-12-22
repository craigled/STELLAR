; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; cclib.inc - CC's copying of CC.LIB and the extern file: INCL'd twice, in CC.PRG's start-up part (the HEAD) and
;   in CC1.OVL (the rest, at the end).
; ==== CC.LIB: COPYLIB - its parts in WANT (bit n: the n-th part) copied out; the HEAD pass ends at the part
;      after HEAD. The kernel's names (KSOUT) come after FILE. A CR is left out.
COPYLIB: SEP    R4
        DW      OPENLIB
        LOAD    RD, CPY
        LDI     0
        STR     RD
        INC     RD              ; (SECI: none yet)
        LDI     0FFH
        STR     RD
CL1:    LOAD    RA, LBUF        ; a line
CL2:    SEP     R4
        DW      GETB
        LBDF    CLEOF
        PLO     RE
        XRI     0DH
        LBZ      CL2
        GLO     RE
        XRI     0AH
        BZ      CL3
        GLO     RE
        STR     RA
        GLO     RA
        XRI     LOW(LBUF + 126)
        LBZ      CL2
        INC     RA
        LBR      CL2
CL3:    LDI     0
        STR     RA
        LOAD    RA, LBUF
        LDA     RA
        XRI     ';'
        LBNZ    CL5
        LDA     RA
        XRI     '@'
        LBNZ    CL5
        SEP     R4              ; a part starts: the one before ends
        DW      CLEND
        LDN     RA              ; ";@+NAME": the file goes on in NAME (an extern file too big for one)
        XRI     '+'
        BNZ     CL3B
        INC     RA
        LOAD    RD, EXTN
CL3C:   LDA     RA
        STR     RD
        INC     RD
        BNZ     CL3C
        LBR     XC1
CL3B:   LOAD    RD, SECI        ; the HEAD pass: done
        LDN     RD
        BNZ     CL3A
        LOAD    RD, CPY
        LDN     RD
        BZ      CL3A
        SEP     R5
CL3A:   LOAD    RB, SECT        ; which part? RB -> the names, R9.0 its number
        LDI     0
        PLO     R9
CL4:    LDN     RB
        LBZ      CL4X            ; (not one: 0FFH)
        LOAD    RA, LBUF + 2
CL4A:   LDN     RB
        STR     R2
        LDA     RA
        XOR
        BNZ     CL4B
        LDA     RB
        BNZ     CL4A
        LBR      CL4C            ; the same (to the 0)
CL4B:   LDA     RB              ; past this name
        BNZ     CL4B
        INC     R9
        LBR      CL4
CL4X:   LDI     0FFH
        PLO     R9
CL4C:   LOAD    RD, SECI
        GLO     R9
        STR     RD
        LOAD    RD, WANT        ; CPY = WANT's bit R9.0
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GLO     R9
        XRI     0FFH
        LBZ      CL4E
CL4D:   GLO     R9
        LBZ      CL4F
        GHI     RC
        SHR
        PHI     RC
        GLO     RC
        SHRC
        PLO     RC
        DEC     R9
        LBR      CL4D
CL4E:   LDI     0
        PLO     RC
CL4F:   GLO     RC
        ANI     1
        PLO     RE
        LOAD    RD, CPY
        GLO     RE
        STR     RD
        LBR     CL1
CL5:    LOAD    RD, CPY         ; a line of a part: out if it is wanted
        LDN     RD
        LBZ     CL1
        LOAD    RB, LBUF
        SEP     R4
        DW      PTSOUT
        LDI     0AH
        SEP     R4
        DW      OUTC
        LBR     CL1
; PTSOUT: RB -> text, out, a Tab as spaces to the next 8th column (CC.LIB is kept short with them)
PTSOUT: LDA     RB
        LBZ     PSO9
        XRI     09H
        LBZ      PT1
        DEC     RB
        LDA     RB
        SEP     R4
        DW      OUTC
        LBR      PTSOUT
PT1:    LDI     ' '
        SEP     R4
        DW      OUTC
        LOAD    RD, COL
        LDN     RD
        ANI     7
        LBNZ     PT1
        LBR      PTSOUT
CLEOF:  LBR      CLEND
; COPYX: the extern file (EXTN), if there is one: /LIB/name, else the name as given - copied whole, up to a line
;        starting ";@" (as a part of CC.LIB is)
COPYX:  LOAD    RD, EXTN
        LDN     RD
        BNZ     XC1
        SEP     R5
XC1:    LOAD    RD, SBUF        ; "/LIB/" + the name
        LOAD    RA, LLIB
        LDI     5
        PLO     RC
XC2:    LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     XC2
        LOAD    RA, EXTN
XC3:    LDA     RA
        STR     RD
        INC     RD
        BNZ     XC3
        LOAD    RF, SBUF
        SEP     R4
        DW      OPENL
        LBNF     XC5
        LOAD    RF, EXTN
        SEP     R4
        DW      OPENL
        BNF     XC5
        SEP     R4
        DW      ERRM
        DB      52
XC5:    SEP     R4
        DW      OPEN2
        LOAD    RD, CPY         ; every line (SECI 1: not the HEAD pass, not FILE)
        LDI     1
        STR     RD
        INC     RD
        STR     RD
        LBR     CL1
; CLEND: a part ends: after FILE (copied), the kernel's names
CLEND:  LOAD    RD, SECI
        LDN     RD
        XRI     S_FILE
        LBNZ     CE9
        LOAD    RD, CPY
        LDN     RD
        LBZ      CE9
        LOAD    RA, KSTAB       ; "KS_FINDN  EQU     01D85H"
CE1:    LDN     RA
        LBZ      CE9
        GHI     RA
        PHI     RB
        GLO     RA
        PLO     RB
        SEP     R4
        DW      PSOUT
        GHI     RB
        PHI     RA
        GLO     RB
        PLO     RA
        LDI     9
        SEP     R4
        DW      PADTO
        SEP     R4
        DW      POUTI
        DB      ' EQU     0',0
        LDA     RA
        PHI     RC
        LDA     RA
        PLO     RC
        SEP     R4
        DW      PHEX4
        SEP     R4
        DW      POUTI
        DB      'H',0AH,0
        LBR      CE1
CE9:    SEP     R5
SECT:   DB      'HEAD',0,'PUTS',0,'PUTC',0,'GETC',0,'PRINTU',0,'MUL',0,'DIV',0,'MOD',0,'DM',0,'BLINK',0,'RTC',0
        DB      'FILE',0,'FGETS',0,'EF',0,'INT',0,'ARGS',0,0
KSTAB:  DB      'KS_MNTCHK',0
        DW      KS_MNTCHK
        DB      'KS_FINDN',0
        DW      KS_FINDN
        DB      'KS_DATTR',0
        DW      KS_DATTR
        DB      'KS_FOPEN',0
        DW      KS_FOPEN
        DB      'KS_FREAD',0
        DW      KS_FREAD
        DB      'KS_DATBUF',0
        DW      KS_DATBUF
        DB      'KS_STAMPV',0
        DW      KS_STAMPV
        DB      'KS_ARGP',0
        DW      KS_ARGP
        DB      'KS_RCLOSE',0
        DW      KS_RCLOSE
        DB      'KS_LINE',0
        DW      KS_LINE
        DB      0

