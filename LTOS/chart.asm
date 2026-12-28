; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; chart.asm - CHART.PRG: CHART [-l] [-c n] [-n n] name - a picture of the numbers in a file: a bar for each line, or with
;   -l a line graph. A line is "name,number" as a CSV has it (commas, semicolons or tabs, "quotes"), or words with spaces
;   between them (what DU or UNIQ -c print).
;     -c n  the numbers are in column n    (else: the first column with a number, looked for from the 2nd one on)
;     -n n  the names are in column n      (else: the 1st, or the 2nd when the numbers are in the 1st)
;   Lines before the first number are the heading: the last one's words for that column are shown over the chart. A later
;   line with no number there is left out, and how many is said at the end.
;
;   Each line of the file is a row in ROWS: its number (8 bytes, m64.inc's), then its name (12, 0s after it). On the screen
;   bars are in reverse video; in a file (> NAME, | PRINT) they are #s. verify_chart.py checks it against Python's sums.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
BARW    EQU     50              ; the longest bar
NCOL    EQU     64              ; -l: the graph's columns (its rows: 16)
ROWN    EQU     20
NROW    EQU     450             ; the most lines
NFLD    EQU     24              ; the columns looked at in a line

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
        LOAD    RD, VARS        ; the variables 0
        LDI     VARSE - VARS
        PLO     RB
ST1:    LDI     0
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    ST1
        LOAD    RD, NEXTR
        LDI     HIGH(ROWS)
        STR     RD
        INC     RD
        LDI     LOW(ROWS)
        STR     RD
; ---- the options
OPT:    SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        XRI     '-'
        LBNZ    ONAME
        INC     RF
        LDA     RF
        ANI     0DFH
        XRI     'L'
        LBNZ    OP2
        LOAD    RD, LINEF
        LDI     1
        STR     RD
        LDN     RF
        LBZ     USE
        XRI     ' '
        LBNZ    USE
        LBR     OPT
OP2:    XRI     'L' XOR 'C'
        LBNZ    OP3
        LOAD    RA, COLN
        LBR     OP4
OP3:    XRI     'C' XOR 'N'
        LBNZ    USE
        LOAD    RA, COLT
OP4:    SEP     R4              ; a column: 1-24
        DW      NUMARG
        LBDF    USE
        GHI     RD
        LBNZ    USE
        GLO     RD
        LBZ     USE
        SMI     NFLD+1
        LBDF    USE
        GLO     RD
        STR     RA
        LBR     OPT
ONAME:  LOAD    RD, KS_PAT      ; the file
        SEP     R4
        DW      KS_PARSE
        LBDF    KS_PPERR
        LOAD    RD, KS_PAT
        SEP     R4
        DW      KS_FINDN
        LBDF    NOFILE
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    NOFILE
        SEP     R4
        DW      KS_FOPEN
; ---- each line: its columns, its number, its name
RL1:    SEP     R4
        DW      RDLINE
        LBDF    DRAW
        SEP     R4
        DW      SPLIT
        LOAD    RD, NF
        LDN     RD
        LBZ     RL1             ; an empty line
        LOAD    RD, COLN
        LDN     RD
        LBNZ    RL4             ; the column is known
        LDI     2               ; look for it: from the 2nd on, then the 1st
        PHI     R9
RL2:    GHI     R9
        SEP     R4
        DW      FIELD
        LBDF    RL3
        SEP     R4
        DW      ISNUM
        LBNF    RL2A
        GHI     R9
        ADI     1
        PHI     R9
        LBR     RL2
RL3:    LDI     1
        PHI     R9
        LDI     1
        SEP     R4
        DW      FIELD
        SEP     R4
        DW      ISNUM
        LBDF    HEADG
RL2A:   LOAD    RD, COLN
        GHI     R9
        STR     RD
        LBR     RL5
RL4:    SEP     R4              ; (D = the column)
        DW      FIELD
        LBDF    RL4A
        SEP     R4
        DW      ISNUM
        LBNF    RL5
RL4A:   LOAD    RD, NEXTR+1     ; no number there: a heading if it is before the first, else left out
        LDN     RD
        XRI     LOW(ROWS)
        LBNZ    RL4B
        DEC     RD
        LDN     RD
        XRI     HIGH(ROWS)
        LBZ     HEADG
RL4B:   LOAD    RD, NOUT
        SEP     R4
        DW      INC16
        LBR     RL1
RL5:    LOAD    RD, NEXTR       ; room for one more?
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        SMI     LOW(ROWSE)
        GHI     R9
        SMBI    HIGH(ROWSE)
        LBDF    TOOMANY
        LOAD    RF, MA          ; R9 -> the row: its number ...
        GHI     R9
        PHI     RD
        GLO     R9
        PLO     RD
        SEP     R4
        DW      MCPY
        GHI     RD
        PHI     R9
        GLO     RD
        PLO     R9
        LOAD    RD, COLT        ; ... and its name
        LDN     RD
        LBNZ    RL6
        LOAD    RD, COLN
        LDN     RD
        XRI     1
        LBZ     RL5A
        LDI     1
        LSKP
RL5A:   LDI     2
RL6:    SEP     R4
        DW      FIELD
        LBNF    RL7
        LOAD    RA, ZERO        ; none: blank
RL7:    LDI     12
        PLO     RB
RL8:    LDN     RA
        STR     R9
        INC     R9
        LBZ     RL9
        INC     RA
RL9:    DEC     RB
        GLO     RB
        LBNZ    RL8
        LOAD    RD, NEXTR
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        LOAD    RD, NPTS
        SEP     R4
        DW      INC16
        LBR     RL1
HEADG:  LOAD    RA, LINEB       ; the heading: kept, as SPLIT left it (the columns 0-ended)
        LOAD    RD, HEADB
        LDI     0
        PLO     RB
HG1:    LDA     RA
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    HG1
        LOAD    RA, FP          ; its columns: how far into the line each is
        LOAD    RD, HP
        LDI     NFLD
        PLO     RB
HG2:    INC     RA
        LDA     RA
        SMI     LOW(LINEB)
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    HG2
        LOAD    RD, NF
        LDN     RD
        PLO     RB
        LOAD    RD, HNF
        GLO     RB
        STR     RD
        LBR     RL1

; ---- all read: the biggest and the smallest
DRAW:   LOAD    RD, NPTS
        LDA     RD
        LBNZ    DR0
        LDN     RD
        LBZ     NONUM
DR0:    SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, HNF         ; the heading for that column
        LDN     RD
        STR     R2
        LOAD    RD, COLN
        LDN     RD
        SD                      ; HNF - COLN: there?
        LBNF    DR2
        LDN     RD
        SMI     1
        ADI     LOW(HP)
        PLO     RD
        LDI     HIGH(HP)
        ADCI    0
        PHI     RD
        LDN     RD
        ADI     LOW(HEADB)
        PLO     RA
        LDI     HIGH(HEADB)
        ADCI    0
        PHI     RA
        LDN     RA
        LBZ     DR2
        SEP     R4
        DW      PRSTR
        SEP     R4
        DW      NEWLN
DR2:    LOAD    RD, LINEF       ; the bars: 0 always among them. A graph: from its first number
        LDN     RD
        LBZ     DR3
        LOAD    RD, VMAX
        LOAD    RF, ROWS
        SEP     R4
        DW      MCPY
        LOAD    RD, VMIN
        LOAD    RF, ROWS
        SEP     R4
        DW      MCPY
DR3:    LOAD    R9, ROWS
DR4:    LOAD    RD, MA          ; more than VMAX?
        LOAD    RF, VMAX
        SEP     R4
        DW      LESS            ; [RF] - [R9] below 0
        LBNF    DR5
        LOAD    RD, VMAX
        LBR     DR6
DR5:    LOAD    RD, MA          ; less than VMIN?
        LOAD    RF, VMIN
        SEP     R4
        DW      LESS
        LBDF    DR7
        LOAD    RD, VMIN
DR6:    GHI     R9
        PHI     RF
        GLO     R9
        PLO     RF
        SEP     R4
        DW      MCPY
DR7:    SEP     R4
        DW      NEXT9
        LBNF    DR4
        LOAD    RD, SPAN        ; SPAN = VMAX - VMIN (all the same: 1)
        LOAD    RF, VMAX
        SEP     R4
        DW      MCPY
        LOAD    RD, SPAN
        LOAD    RF, VMIN
        SEP     R4
        DW      MSUB
        LOAD    RD, SPAN
        LDI     8
        PLO     RB
DR8:    LDA     RD
        LBNZ    DR9
        DEC     RB
        GLO     RB
        LBNZ    DR8
        DEC     RD
        LDI     1
        STR     RD
DR9:    LOAD    RD, LINEF
        LDN     RD
        LBNZ    GRAPH
; ---- the bars: where 0 is (ZP), then a line each
        LOAD    RD, MA
        LOAD    RF, VMIN
        SEP     R4
        DW      MCPY
        LDI     BARW
        SEP     R4
        DW      SCALE
        LOAD    RD, ZP
        GLO     RC
        STR     RD
        LOAD    R9, ROWS
BA1:    GLO     R9              ; its name, 12 wide
        ADI     8
        PLO     RA
        GHI     R9
        ADCI    0
        PHI     RA
        SEP     R4
        DW      NAME12
        LDI     0               ; (filled out to 13)
        SEP     R4
        DW      FILLN
        LOAD    RD, MA          ; its number, 11 wide
        GHI     R9
        PHI     RF
        GLO     R9
        PLO     RF
        SEP     R4
        DW      MCPY
        SEP     R4
        DW      PNUM11
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        LOAD    RD, MA          ; its bar's length -> RC.0: 0 only for 0
        GHI     R9
        PHI     RF
        GLO     R9
        PLO     RF
        SEP     R4
        DW      MCPY
        LDI     BARW
        SEP     R4
        DW      SCALE
        GLO     RC
        LBNZ    BA3
        GHI     R9
        PHI     RD
        GLO     R9
        PLO     RD
        LDI     8
        PLO     RB
BA2:    LDA     RD
        LBNZ    BA2A
        DEC     RB
        GLO     RB
        LBNZ    BA2
        LBR     BA3
BA2A:   LDI     1
        PLO     RC
BA3:    LOAD    RD, BLEN
        GLO     RC
        STR     RD
        LOAD    RD, ZP
        LDN     RD
        PLO     RA
        LDN     R9
        SHL
        LBNF    BA5
        GLO     RC              ; below 0: spaces, the bar, |
        STR     R2
        GLO     RA
        SM
        LBDF    BA4
        LDI     0
BA4:    SEP     R4
        DW      SPACES
        SEP     R4
        DW      BAR
        LDI     '|'
        SEP     R4
        DW      F_TYPE
        LBR     BA6
BA5:    GLO     RA
        SEP     R4
        DW      SPACES
        LDI     '|'
        SEP     R4
        DW      F_TYPE
        SEP     R4
        DW      BAR
BA6:    SEP     R4
        DW      NEWLN
        SEP     R4
        DW      NEXT9
        LBNF    BA1
FIN:    LOAD    RD, NOUT        ; the lines left out
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RD
        GHI     RC
        PHI     RD
        LBNZ    FI1
        GLO     RD
        LBZ     FI9
FI1:    SEP     R4
        DW      K_PIN
        DB      '(lines with no number there, left out: ',0
        SEP     R4
        DW      K_PDEC
        LDI     ')'
        SEP     R4
        DW      F_TYPE
        SEP     R4
        DW      NEWLN
FI9:    SEP     R5

; ---- -l: each number made 0-255 (in its row's first byte), then the 64 columns, then 16 rows of them from the top
GRAPH:  LOAD    R9, ROWS
GR1:    LOAD    RD, MA
        GHI     R9
        PHI     RF
        GLO     R9
        PLO     RF
        SEP     R4
        DW      MCPY
        LOAD    RD, MA
        LOAD    RF, VMIN
        SEP     R4
        DW      MSUB
        LDI     255
        SEP     R4
        DW      SCALE
        GLO     RC
        STR     R9
        SEP     R4
        DW      NEXT9
        LBNF    GR1
        LOAD    RD, COLS        ; the columns: nothing there (0; a point: 1 + its row, + 80H when it is one of the
        LDI     NCOL            ;  file's own, not one between two)
        PLO     RB
GR2:    LDI     0
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    GR2
        LOAD    RD, NPTS        ; more than there are columns?
        LDA     RD
        LBNZ    MANY
        LDN     RD
        SMI     NCOL+1
        LBDF    MANY
; ---- few: a step of 1-8 columns from each to the next
        LDN     RD
        SMI     1
        PHI     R7              ; R7.1 = the steps to go (the points less 1)
        LBZ     FW0
        STR     R2
        LDI     0               ; 63 / it
        PLO     R7
        LDI     NCOL-1
FW1:    SM
        LBNF    FW2
        INC     R7
        LBR     FW1
FW2:    GLO     R7
        SMI     8
        LBNF    FW3
FW0:    LDI     8
        PLO     R7
FW3:    LOAD    R9, ROWS
        LOAD    RA, COLS
FW4:    LDN     R9              ; the point
        SHR
        SHR
        SHR
        SHR
        ADI     81H
        STR     RA
        GHI     R7
        LBZ     PLOT
        SMI     1
        PHI     R7
        LDN     R9              ; to the next one: RC = this x 256, RD = (that - this) x 256 / the step
        PHI     RC
        LDI     0
        PLO     RC
        GLO     R9
        ADI     ROWN
        PLO     RF
        GHI     R9
        ADCI    0
        PHI     RF
        LDN     R9
        STR     R2
        LDN     RF
        SM
        PHI     R8              ; R8.1 = the difference, R8.0 = 1 if it is below 0
        LDI     0
        LSDF
        LDI     1
        PLO     R8
        GLO     R8
        LBZ     FW5
        GHI     R8
        SDI     0
        PHI     R8
FW5:    LDI     0               ; RD = R8.1 x 256 / R7.0: 16 shifts
        PLO     RD
        GHI     R8
        PHI     RD
        LDI     0
        PLO     RB
        LDI     16
        PHI     RB
FW6:    GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     RB
        SHLC
        PLO     RB
        GLO     R7
        STR     R2
        GLO     RB
        SM
        LBNF    FW7
        PLO     RB
        INC     RD
FW7:    GHI     RB
        SMI     1
        PHI     RB
        LBNZ    FW6
        GLO     R7              ; the columns between
        PLO     RB
FW8:    INC     RA
        DEC     RB
        GLO     RB
        LBZ     FW9
        GLO     R8
        LBNZ    FW8A
        GLO     RD
        STR     R2
        GLO     RC
        ADD
        PLO     RC
        GHI     RD
        STR     R2
        GHI     RC
        ADC
        PHI     RC
        LBR     FW8B
FW8A:   GLO     RD
        STR     R2
        GLO     RC
        SM
        PLO     RC
        GHI     RD
        STR     R2
        GHI     RC
        SMB
        PHI     RC
FW8B:   GHI     RC
        SHR
        SHR
        SHR
        SHR
        ADI     1
        STR     RA
        LBR     FW8
FW9:    GLO     R9
        ADI     ROWN
        PLO     R9
        GHI     R9
        ADCI    0
        PHI     R9
        LBR     FW4
; ---- many: column c has the average of points c x n / 64 up to the next column's first. R8 = the sum that says when to
;      go on (+ 64 a point; a column is full once it passes n), R9 the row
MANY:   LOAD    R9, ROWS
        LOAD    RA, COLS
        LOAD    R8, 0
        LDI     NCOL
        PHI     R7              ; R7.1 = the columns to go
MA1:    LDI     0               ; RC.1:RC.0:RD.1 = the sum, RD.0 = how many
        PHI     RC
        PLO     RC
        PLO     RD
MA2:    LDN     R9
        STR     R2
        GLO     RC
        ADD
        PLO     RC
        GHI     RC
        ADCI    0
        PHI     RC
        INC     RD
        GLO     R9
        ADI     ROWN
        PLO     R9
        GHI     R9
        ADCI    0
        PHI     R9
        GLO     R8
        ADI     NCOL
        PLO     R8
        GHI     R8
        ADCI    0
        PHI     R8
        LOAD    RF, NPTS+1      ; R8 >= n: this column is full
        LDN     RF
        STR     R2
        GLO     R8
        SM
        PLO     RB
        DEC     RF
        LDN     RF
        STR     R2
        GHI     R8
        SMB
        LBNF    MA2
        PHI     R8
        GLO     RB
        PLO     R8
        LDI     0               ; the sum / how many
        PLO     RB
MA3:    GLO     RD
        STR     R2
        GLO     RC
        SM
        PLO     RC
        GHI     RC
        SMBI    0
        PHI     RC
        LBNF    MA4
        INC     RB
        LBR     MA3
MA4:    GLO     RB
        SHR
        SHR
        SHR
        SHR
        ADI     81H
        STR     RA
        INC     RA
        GHI     R7
        SMI     1
        PHI     R7
        LBNZ    MA1
; ---- the 16 rows, R9.0 = 16 down to 1
PLOT:   LDI     16
        PLO     R9
PL1:    GLO     R9
        XRI     16
        LBNZ    PL2
        LOAD    RF, VMAX
        LBR     PL3
PL2:    XRI     16 XOR 1
        LBNZ    PL4
        LOAD    RF, VMIN
PL3:    LOAD    RD, MA
        SEP     R4
        DW      MCPY
        SEP     R4
        DW      PNUM11
        LBR     PL5
PL4:    LDI     11
        SEP     R4
        DW      SPACES
PL5:    SEP     R4
        DW      K_PIN
        DB      ' | ',0
        LOAD    RA, COLS        ; as far as its last point
        LDI     NCOL
        PHI     R9
        LDI     0
        PLO     R8              ; R8.0 = the spaces owed
PL6:    LDN     RA
        ANI     1FH
        STR     R2
        GLO     R9
        XOR
        LBNZ    PL8
        GLO     R8
        SEP     R4
        DW      SPACES
        LDI     0
        PLO     R8
        LDN     RA
        SHL
        LDI     '*'
        LSDF
        LDI     '.'
        SEP     R4
        DW      F_TYPE
        LBR     PL9
PL8:    INC     R8
PL9:    INC     RA
        GHI     R9
        SMI     1
        PHI     R9
        LBNZ    PL6
        SEP     R4
        DW      NEWLN
        DEC     R9
        GLO     R9
        LBNZ    PL1
        LDI     11
        SEP     R4
        DW      SPACES
        SEP     R4
        DW      K_PIN
        DB      ' +-',0
        LOAD    RA, COLS+NCOL-1 ; the last column used -> R9.0
        LDI     NCOL
        PLO     R9
PL10:   LDN     RA
        LBNZ    PL11
        DEC     RA
        DEC     R9
        LBR     PL10
PL11:   GLO     R9
        PHI     R9
PL12:   LDI     '-'
        SEP     R4
        DW      F_TYPE
        DEC     R9
        GLO     R9
        LBNZ    PL12
        SEP     R4
        DW      NEWLN
        LDI     14              ; the first name, and the last ending under the last column
        SEP     R4
        DW      SPACES
        LOAD    RA, ROWS+8
        SEP     R4
        DW      NAME12          ; R7.0 = its length
        LOAD    RD, NPTS
        LDA     RD
        LBNZ    PL13
        LDN     RD
        XRI     1
        LBZ     PL15
PL13:   LOAD    RD, NEXTR
        LDA     RD
        PHI     RA
        LDN     RD
        SMI     12
        PLO     RA
        GHI     RA
        SMBI    0
        PHI     RA
        LDI     0               ; its length -> R8.0
        PLO     R8
        GLO     RA
        PLO     RF
        GHI     RA
        PHI     RF
PL14:   LDA     RF
        LBZ     PL14A
        INC     R8
        GLO     R8
        XRI     12
        LBNZ    PL14
PL14A:  GLO     R8              ; spaces: the columns - both (one at least)
        STR     R2
        GHI     R9
        SM
        STR     R2
        GLO     R7
        SD
        LBNF    PL14B
        LBNZ    PL14C
PL14B:  LDI     1
PL14C:  SEP     R4
        DW      SPACES
        SEP     R4
        DW      NAME12
PL15:   SEP     R4
        DW      NEWLN
        LBR     FIN

; ---- small routines
; NEXT9: R9 to the next row: DF = 1 past the last
NEXT9:  GLO     R9
        ADI     ROWN
        PLO     R9
        GHI     R9
        ADCI    0
        PHI     R9
        LOAD    RD, NEXTR+1
        LDN     RD
        STR     R2
        GLO     R9
        SM
        DEC     RD
        LDN     RD
        STR     R2
        GHI     R9
        SMB
        SEP     R5
; LESS: the 8 bytes at RF less those at R9, below 0: DF = 1. RD -> 8 bytes to do it in
LESS:   GHI     RD
        STXD
        GLO     RD
        STXD
        SEP     R4
        DW      MCPY
        IRX
        LDXA
        PLO     RD
        LDX
        PHI     RD
        GHI     R9
        PHI     RF
        GLO     R9
        PLO     RF
        SEP     R4
        DW      MSUB
        INC     RD
        LDN     RD
        SHL
        SEP     R5
; SCALE: |MA| x D / SPAN, to the nearest -> RC.0
SCALE:  STXD
        LOAD    RD, MB
        SEP     R4
        DW      M0
        DEC     RD
        IRX
        LDX
        STR     RD
        LOAD    RD, MC
        LOAD    RF, SPAN
        SEP     R4
        DW      MCPY
        LOAD    RD, MRND
        LDI     1
        STR     RD
        LOAD    RD, MA
        SEP     R4
        DW      MABS
        SEP     R4
        DW      MULDIV
        LOAD    RD, MA+7
        LDN     RD
        PLO     RC
        SEP     R5
; NAME12: the name at RA (12 at most, or to its 0) out, R7.0 = its length.  FILLN: then spaces to 13
NAME12: LDI     0
        PLO     R7
NM1:    LDN     RA
        LBZ     NM9
        INC     RA
        SEP     R4
        DW      F_TYPE
        INC     R7
        GLO     R7
        XRI     12
        LBNZ    NM1
NM9:    SEP     R5
FILLN:  GLO     R7
        SDI     13
; SPACES: D of them (0: none). Uses RB.0
SPACES: PLO     RB
SP1:    GLO     RB
        LBZ     NM9
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        DEC     RB
        LBR     SP1
; PNUM11: MA as text, right in 11 places
PNUM11: SEP     R4
        DW      MTXT
        GLO     RF              ; its length: MBUF + 23 - RF
        SDI     LOW(MBUF+23)
        STR     R2
        LDI     11
        SM
        LBDF    PN1
        LDI     0
PN1:    SEP     R4
        DW      SPACES
        SEP     R4
        DW      F_MSG
        SEP     R5
; BAR: BLEN places in reverse video, or #s in a file
BAR:    LOAD    RD, BLEN
        LDN     RD
        LBZ     NM9
        PLO     RB
        LOAD    RD, K_RDIR
        LDN     RD
        LBNZ    BR3
        SEP     R4
        DW      K_PIN
        DB      1BH,'[7m',0
        GLO     RB
        SEP     R4
        DW      SPACES
        SEP     R4
        DW      K_PIN
        DB      1BH,'[0m',0
        SEP     R5
BR3:    LDI     '#'
        SEP     R4
        DW      F_TYPE
        DEC     RB
        GLO     RB
        LBNZ    BR3
        SEP     R5
INC16:  INC     RD              ; the 2 bytes at RD + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        SEP     R5

; RDLINE: the file's next line -> LINEB (255 at most, the rest left out), 0-ended, CR dropped. DF = 1: no more
RDLINE: LOAD    RD, LINEB
        LDI     0
        PHI     RB              ; RB.1 = its length, RB.0 = 1: something was read
        PLO     RB
RD1:    LOAD    RF, SLEFT       ; the bytes left in the sector
        LDA     RF
        PHI     RC
        LDN     RF
        PLO     RC
        LBNZ    RD3
        GHI     RC
        LBNZ    RD3
        GHI     RD              ; the next sector
        STXD
        GLO     RD
        STXD
        GHI     RB
        STXD
        GLO     RB
        STXD
        SEP     R4
        DW      KS_FREAD
        IRX
        LDXA
        PLO     RB
        LDXA
        PHI     RB
        LDXA
        PLO     RD
        LDX
        PHI     RD
        LBDF    RDEND
        LOAD    RF, SPTR
        LDI     HIGH(KS_DATBUF)
        STR     RF
        INC     RF
        LDI     LOW(KS_DATBUF)
        STR     RF
        LOAD    RF, SLEFT
        GHI     RC
        STR     RF
        INC     RF
        GLO     RC
        STR     RF
        LBR     RD1
RD3:    DEC     RC
        GLO     RC
        STR     RF
        DEC     RF
        GHI     RC
        STR     RF
        LOAD    RF, SPTR
        LDA     RF
        PHI     RC
        LDN     RF
        PLO     RC
        LDA     RC
        PLO     R8
        GLO     RC
        STR     RF
        DEC     RF
        GHI     RC
        STR     RF
        LDI     1
        PLO     RB
        GLO     R8
        LBZ     RD1             ; (a 0: dropped)
        XRI     0AH
        LBZ     RD9
        XRI     0AH XOR 0DH
        LBZ     RD1
        GHI     RB
        XRI     0FFH
        LBZ     RD1
        GHI     RB
        ADI     1
        PHI     RB
        GLO     R8
        STR     RD
        INC     RD
        LBR     RD1
RDEND:  GLO     RB
        LBZ     RDNO
RD9:    LDI     0
        STR     RD
        ADI     0
        SEP     R5
RDNO:   SMI     0
        SEP     R5

; SPLIT: LINEB cut into its columns, each 0-ended, FP -> where they start, NF how many. A , ; or tab in it (outside "s):
;        they part the columns, spaces round them go, "..." is one column and "" in it a ". Else spaces part them.
SPLIT:  LOAD    RD, NF
        LDI     0
        STR     RD
        LOAD    RA, LINEB
        LDI     0
        PLO     RC              ; RC.0 = the parting character (0: spaces); RC.1 = 1 inside "s
        PHI     RC
SL1:    LDA     RA
        LBZ     SL3
        PLO     R8
        XRI     '"'
        LBNZ    SL2
        GHI     RC
        XRI     1
        PHI     RC
        LBR     SL1
SL2:    GHI     RC
        LBNZ    SL1
        GLO     R8
        XRI     ','
        LBZ     SL2A
        XRI     ',' XOR ';'
        LBZ     SL2A
        XRI     ';' XOR 09H
        LBNZ    SL1
SL2A:   GLO     R8
        PLO     RC
SL3:    LOAD    RA, LINEB       ; RA reads, RD writes (never past RA)
        LOAD    RD, LINEB
SL4:    LDN     RA              ; spaces before it
        XRI     ' '
        LBNZ    SL5
        INC     RA
        LBR     SL4
SL5:    LDN     RA
        LBNZ    SL6
        GLO     RC              ; the end: after a comma there is one more, empty; after spaces not
        LBZ     SL99
        LOAD    RF, NF
        LDN     RF
        LBZ     SL99
SL6:    LOAD    RF, NF          ; FP's next = RD
        LDN     RF
        XRI     NFLD
        LBZ     SL99
        XRI     NFLD
        ADI     1
        STR     RF
        SMI     1
        SHL
        ADI     LOW(FP)
        PLO     RF
        LDI     HIGH(FP)
        ADCI    0
        PHI     RF
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        LDI     0
        PHI     RC
        PHI     R8              ; R8.1 = the spaces at its end
SL7:    LDN     RA
        LBZ     SL9
        INC     RA
        PLO     R8
        XRI     '"'
        LBNZ    SL7B
        GHI     RC
        LBZ     SL7A
        LDN     RA              ; "" inside: a "
        XRI     '"'
        LBNZ    SL7A
        INC     RA
        LBR     SL8
SL7A:   GHI     RC
        XRI     1
        PHI     RC
        LBR     SL7
SL7B:   GHI     RC
        LBNZ    SL8
        GLO     RC              ; the end of the column?
        LBNZ    SL7C
        LDI     ' '
SL7C:   STR     R2
        GLO     R8
        XOR
        LBZ     SL9
SL8:    GLO     R8
        STR     RD
        INC     RD
        XRI     ' '
        LBZ     SL8A
        LDI     0
        PHI     R8
        LBR     SL7
SL8A:   GHI     R8
        ADI     1
        PHI     R8
        LBR     SL7
SL9:    LDN     RA              ; (seen before RD's 0 can be put over it)
        PLO     RB
        DEC     RA
        LDA     RA              ; the character that ended it (the line's end: the one before that)
        PHI     RB
SL9A:   GHI     R8              ; the spaces at its end off
        LBZ     SL9B
        SMI     1
        PHI     R8
        DEC     RD
        LBR     SL9A
SL9B:   LDI     0
        STR     RD
        INC     RD
        GLO     RB
        LBNZ    SL4
        GLO     RC              ; nothing after it: a comma ended it - one more, empty
        LBZ     SL99
        STR     R2
        GHI     RB
        XOR
        LBNZ    SL99
        LDI     0               ; (once)
        PLO     RC
        LBR     SL6
SL99:   SEP     R5
; FIELD: column D (from 1) -> RA. DF = 1: there is none
FIELD:  PLO     RB
        LOAD    RF, NF
        LDN     RF
        STR     R2
        GLO     RB
        SD                      ; NF - D
        LBNF    FD9
        GLO     RB
        SMI     1
        SHL
        ADI     LOW(FP)
        PLO     RF
        LDI     HIGH(FP)
        ADCI    0
        PHI     RF
        LDA     RF
        PHI     RA
        LDN     RF
        PLO     RA
        ADI     0
        SEP     R5
FD9:    SMI     0
        SEP     R5
; ISNUM: the text at RA a number, all of it (a minus or plus before it, a % after it)? DF = 0: yes, -> MA
ISNUM:  LDN     RA
        XRI     '-'
        LBZ     IN1
        XRI     '-' XOR '+'
        LBNZ    IN2
IN1:    INC     RA
IN2:    PHI     R8              ; (R8.1 is MNUM's: the sign goes on the stack) 0 after a minus
        DEC     RA
        LDA     RA
        STXD
        SEP     R4
        DW      MNUM
        IRX
        LBDF    INNO
        LDN     RA
        XRI     '%'
        LBNZ    IN3
        INC     RA
IN3:    LDN     RA
        LBNZ    INNO
        LDX
        XRI     '-'
        LBNZ    IN4
        LOAD    RD, MA
        SEP     R4
        DW      MNEG
IN4:    LOAD    RD, MA          ; under a quarter of the most m64.inc holds, so that the sums here never pass it
        LDN     RD
        ADI     20H
        ANI     0C0H
        LBNZ    INNO
        ADI     0
        SEP     R5
INNO:   SMI     0
        SEP     R5

USE:    SEP     R4
        DW      K_PIN
        DB      'Usage: CHART [-l] [-c n] [-n n] name    -l a line graph',0DH,0AH
        DB      '       -c the column of the numbers, -n of the names',0DH,0AH,0
        LBR     FAIL
NOFILE: SEP     R4
        DW      K_PIN
        DB      'There is no file like that.',0DH,0AH,0
        LBR     FAIL
NONUM:  SEP     R4
        DW      K_PIN
        DB      'There are no numbers in it to draw.',0DH,0AH,0
        LBR     FAIL
TOOMANY: SEP    R4
        DW      K_PIN
        DB      'It has more than 450 lines: too many to draw.',0DH,0AH,0
        LBR     FAIL
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
        INCL    "tools.inc"
        INCL    "numarg.inc"
        INCL    "m64.inc"
        INCL    "hold.inc"
ZERO:   DB      0
PEND:
        INCL    "m64v.inc"
VARS:
LINES:  DS      1
LINEF:  DS      1
COLN:   DS      1
COLT:   DS      1
NOUT:   DS      2
NPTS:   DS      2
SLEFT:  DS      2
HNF:    DS      1
VMAX:   DS      8
VMIN:   DS      8
VARSE:
SPTR:   DS      2
SPAN:   DS      8
NEXTR:  DS      2
ZP:     DS      1
BLEN:   DS      1
NF:     DS      1
FP:     DS      NFLD*2
HP:     DS      NFLD
COLS:   DS      NCOL
LINEB:  DS      256
HEADB:  DS      256
ROWS:   DS      ROWN*NROW
ROWSE:
        END
