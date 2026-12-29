; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; du.asm - DU.PRG: DU [folder] - how much each folder in this one (or the folder given) holds, everything below it counted
;   (hidden files too), the biggest first, in bytes; then the files right in this one, and all of it together.
;
;          5583194 bytes      5 files  BIBLE/
;           812345 bytes    190 files  BIN/
;            12345 bytes     12 files  (here)
;          6407884 bytes    207 files  /
;
;   The walk is walk.inc's (FIND, TREE). Each folder right in this one has a row in ROWS: its name (11), its bytes (4),
;   its files (2), 1 once it is shown. Row 0 is the files here. A folder comes just before all that is in it, so CUR
;   (its row) is right until the next one at the top. verify_du.py checks it against the Mac's sums.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
WMAX    EQU     16              ; folders inside folders
PMAXL   EQU     230
ROWN    EQU     18
NROW    EQU     601             ; (the root holds 512 entries)

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  SEP     R4              ; the output held back until there is some (hold.inc)
        DW      HOLDO
        LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, LINES       ; LINES, PGIVEN, DEEPF, ALL (4 + 2), and row 0: 0
        LDI     9 + ROWN
        PLO     RB
ST1:    LDI     0
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    ST1
        LOAD    RD, NEXTR       ; the next free row
        LDI     HIGH(ROWS+ROWN)
        STR     RD
        INC     RD
        LDI     LOW(ROWS+ROWN)
        STR     RD
OPT:    SEP     R4              ; the folder, if one is given
        DW      K_SKIPSP
        LDN     RF
        LBZ     OPT9
        XRI     '-'
        LBZ     USE
OPTP:   LOAD    RD, PGIVEN      ; a folder: one only
        LDN     RD
        LBNZ    USE
        LDI     1
        STR     RD
        LOAD    RD, PBUF        ; the word, upper case, to PBUF
        LDI     100
        PLO     RB
OPP1:   LDN     RF
        LBZ     OPP2
        XRI     ' '
        LBZ     OPP2
        LDA     RF              ; a-z made A-Z, the rest as it is
        PLO     R7
        SMI     'a'
        LBNF    OPP1B
        SMI     26
        LBDF    OPP1B
        GLO     R7
        SMI     20H
        PLO     R7
OPP1B:  GLO     R7
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBZ     USE
        LBR     OPP1
OPP2:   LDI     0
        STR     RD
        LBR     OPT
OPT9:   LOAD    RD, PGIVEN
        LDN     RD
        LBZ     NOPATH
; ---- a folder given: WDIR = it, PATH = its name and a /
        LOAD    RD, PBUF        ; "/" alone: the root
        LDA     RD
        XRI     '/'
        LBNZ    GP1
        LDN     RD
        LBNZ    GP1
        LOAD    RD, KS_WDIR
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LBR     GP3
GP1:    LOAD    RF, PBUF
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE         ; WDIR = the folder it is in
        LBDF    NOFOLD
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBDF    NOFOLD
        LOAD    RD, KS_DATTR    ; a folder?
        LDN     RD
        ANI     10H
        LBZ     NOFOLD
        LOAD    RD, KS_DCLUS    ; WDIR = it
        LOAD    RF, KS_WDIR
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
GP3:    LOAD    RA, PBUF        ; PATH = PBUF, and a / unless it ends with one
        LOAD    RD, PATH
        LDI     0
        PLO     RB
GP4:    LDA     RA
        LBZ     GP5
        STR     RD
        INC     RD
        INC     RB
        LBR     GP4
GP5:    DEC     RD
        LDA     RD
        XRI     '/'
        LBZ     GP6
        LDI     '/'
        STR     RD
        INC     RD
        INC     RB
GP6:    LDI     0
        STR     RD
        LOAD    RD, PLENG
        GLO     RB
        STR     RD
        LBR     GO
NOPATH: SEP     R4              ; from here: PATH = its path and a / (WHERE first: it moves WDIR) ...
        DW      KS_WHERE        ; RF -> "/GAMES" ("" for the root)
        LOAD    RD, PATH
        LDI     0
        PLO     RB
ST2:    LDA     RF
        LBZ     ST3
        STR     RD
        INC     RD
        INC     RB
        GLO     RB
        XRI     100
        LBNZ    ST2
ST3:    LDI     '/'
        STR     RD
        INC     RD
        LDI     0
        STR     RD
        INC     RB
        LOAD    RD, PLENG
        GLO     RB
        STR     RD
        LOAD    RD, KS_CWD      ; ... and WDIR = CWD
        LOAD    RF, KS_WDIR
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
GO:     LOAD    RD, CUR
        LDI     HIGH(ROWS)
        STR     RD
        INC     RD
        LDI     LOW(ROWS)
        STR     RD
        SEP     R4              ; "Starting up..." (startup.inc)
        DW      STUP
        SEP     R4
        DW      WALK
        SEP     R4              ; ... and rubbed out
        DW      STUPE
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
; ---- the rows, the biggest first: each time a look through them all
SHOW:   LOAD    RA, 0           ; RA = the biggest so far not shown (0: none)
        LOAD    R9, ROWS
SW1:    LOAD    RD, NEXTR       ; the end?
        LDA     RD
        STR     R2
        GHI     R9
        XOR
        LBNZ    SW2
        LDN     RD
        STR     R2
        GLO     R9
        XOR
        LBZ     SW5
SW2:    GLO     R9              ; shown already?
        ADI     17
        PLO     RD
        GHI     R9
        ADCI    0
        PHI     RD
        LDN     RD
        LBNZ    SW4
        GHI     RA
        LBZ     SW3
        GLO     R9              ; its bytes against RA's: from the top
        ADI     11
        PLO     RD
        GHI     R9
        ADCI    0
        PHI     RD
        GLO     RA
        ADI     11
        PLO     RF
        GHI     RA
        ADCI    0
        PHI     RF
        LDI     4
        PLO     RB
SW2A:   LDA     RF
        STR     R2
        LDA     RD
        SM
        LBNZ    SW2B
        DEC     RB
        GLO     RB
        LBNZ    SW2A
        LBR     SW4             ; the same: the first one stays first
SW2B:   LBNF    SW4
SW3:    GHI     R9
        PHI     RA
        GLO     R9
        PLO     RA
SW4:    GLO     R9
        ADI     ROWN
        PLO     R9
        GHI     R9
        ADCI    0
        PHI     R9
        LBR     SW1
SW5:    GHI     RA
        LBZ     TOTAL
        GLO     RA              ; shown now
        ADI     17
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LDI     1
        STR     RD
        LOAD    RD, ROWP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LDN     RA              ; row 0 (no name): the files here, if there are any
        LBNZ    SW6
        GLO     RA
        ADI     15
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LDA     RD
        LBNZ    SW6
        LDN     RD
        LBZ     SHOW
SW6:    GLO     RA
        ADI     11
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        SEP     R4
        DW      SIZES
        LOAD    RD, ROWP
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LDN     RC
        LBZ     SW7
        LOAD    RF, NBUF
        SEP     R4
        DW      NM2TX
        LDI     '/'
        STR     RF
        INC     RF
        LDI     0
        STR     RF
        LOAD    RA, NBUF
        LBR     SW8
SW7:    LOAD    RA, HERES
SW8:    SEP     R4
        DW      PRSTR
        SEP     R4
        DW      NEWLN
        LBR     SHOW
TOTAL:  LOAD    RD, ALL
        SEP     R4
        DW      SIZES
        LOAD    RA, PATH
        SEP     R4
        DW      PRSTR
        SEP     R4
        DW      NEWLN
        LOAD    RD, DEEPF
        LDN     RD
        LBZ     TOT9
        SEP     R4
        DW      K_PIN
        DB      'Some folders are more than 16 deep, or too many to list: what they hold is not counted.',0
        SEP     R4
        DW      NEWLN
TOT9:   SEP     R5
; SIZES: RD -> bytes (4), files (2):  "    812345 bytes    190 files  "
SIZES:  LOAD    RF, SZP
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        SEP     R4
        DW      KS_LD32
        LDI     11
        SEP     R4
        DW      KS_PDEC32
        SEP     R4
        DW      K_PIN
        DB      ' bytes',0
        LOAD    RD, SZP
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        INC     RF
        INC     RF
        INC     RF
        INC     RF
        LDI     0
        PHI     R8
        PLO     R8
        LDA     RF
        PHI     R7
        LDN     RF
        PLO     R7
        LDI     7
        SEP     R4
        DW      KS_PDEC32
        GHI     R8              ; (PDEC32 keeps R7: 1 file, 2 files)
        LBNZ    SZ2
        GHI     R7
        LBNZ    SZ2
        GLO     R7
        XRI     1
        LBNZ    SZ2
        SEP     R4
        DW      K_PIN
        DB      ' file   ',0
        SEP     R5
SZ2:    SEP     R4
        DW      K_PIN
        DB      ' files  ',0
        SEP     R5

; ---- walk.inc's hooks
W_OPEN: SEP     R4              ; (hidden files are counted too)
        DW      KS_DOPEN
        LOAD    RD, KS_DNALL
        LDI     1
        STR     RD
W_INTO: SEP     R5
W_OUT:  LOAD    RD, WDEPTH      ; back at the top: the files here
        LDN     RD
        XRI     1
        LBNZ    WN9
        LOAD    RD, CUR
        LDI     HIGH(ROWS)
        STR     RD
        INC     RD
        LDI     LOW(ROWS)
        STR     RD
WN9:    SEP     R5
W_ENTRY: LOAD   RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBZ     WN5
        LOAD    RD, WDEPTH      ; a folder: too deep to go into?
        LDN     RD
        XRI     WMAX
        LBZ     WND
        LDN     RD
        LBNZ    WN9
        LOAD    RD, NEXTR       ; one right here: its row
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SMI     LOW(ROWSE)
        GHI     RF
        SMBI    HIGH(ROWSE)
        LBDF    WNF
        LOAD    RD, CUR
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RD, WENT
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LDI     11
        PLO     RB
WN2:    LDA     RC
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    WN2A
        LDI     7
        PLO     RB
WN3:    LDI     0
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    WN3
        LOAD    RD, NEXTR
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R5
WN2A:   LBR     WN2
WNF:    LOAD    RD, CUR         ; no room for it: its bytes in a row that is not shown
        LDI     HIGH(ROWSE)
        STR     RD
        INC     RD
        LDI     LOW(ROWSE)
        STR     RD
WND:    LOAD    RD, DEEPF
        LDI     1
        STR     RD
        SEP     R5
WN5:    LOAD    RD, CUR         ; a file: its bytes and 1 onto the row's and the whole's
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        ADI     11
        PLO     RD
        GHI     RF
        ADCI    0
        PHI     RD
        SEP     R4
        DW      ADDF
        LOAD    RD, ALL
ADDF:   GHI     RD              ; RD -> bytes (4), files (2)
        PHI     RF
        GLO     RD
        PLO     RF
        LOAD    RD, KS_DSIZE
        SEP     R4
        DW      KS_LD32
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        SEP     R4
        DW      KS_ADDM32
        SEP     R4
        DW      KS_ST32
        GLO     RD
        ADI     5
        PLO     RD
        GHI     RD
        ADCI    0
        PHI     RD
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        SEP     R5

USE:    SEP     R4
        DW      K_PIN
        DB      'Usage: DU [folder]   (how much each folder holds, the biggest first)',0DH,0AH,0
        LBR     FAIL
NOFOLD: SEP     R4
        DW      K_PIN
        DB      'There is no folder ',0
        LOAD    RA, PBUF
        SEP     R4
        DW      PRSTR
        SEP     R4
        DW      K_PIN
        DB      0DH,0AH,0
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
        INCL    "tools.inc"
        INCL    "walk.inc"
        INCL    "hold.inc"
        INCL    "startup.inc"
HERES:  DB      '(here)',0
PEND:
LINES:  DS      1
PGIVEN: DS      1
DEEPF:  DS      1
ALL:    DS      6
ROWS:   DS      ROWN*NROW
ROWSE:  DS      ROWN
NEXTR:  DS      2
CUR:    DS      2
ROWP:   DS      2
SZP:    DS      2
FN11:   DS      11
PBUF:   DS      102
NBUF:   DS      16
WDEPTH: DS      1
WIDX:   DS      2
WCL:    DS      2
WENT:   DS      2
PLENG:  DS      1
PATH:   DS      PMAXL+13
WSTK:   DS      5*WMAX
DUEND:
        END
