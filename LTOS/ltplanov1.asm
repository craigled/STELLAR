; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltplanov1.asm - LTPLAN1.OVL: a project's timeline (plan: PLANS/LTPLAN-planner.md, phase 4). Loaded by LTPLAN.PRG
;   (OVLOAD 1) into the file's room (OVLA) while a project is open - its tasks stay in RECS, untouched; the file's
;   room is only wanted again when the project is saved. It uses LTPLAN.PRG's names (out/ltplansyms.inc).
;
;   L on a project's screen    the timeline: a column a week (D: a column a day, W: weeks again), the tasks down the
;                              left. A task's bar runs from its start (its start date, else when the latest task it
;                              comes after is due, else today if it is still to come) to its due date. A milestone is
;                              *, a done task =, an overdue one !; today's column |, the project's end >. Arrows
;                              scroll: Left / Right in time, Up / Down the tasks. Esc: back to the project.
;   LTPLAN -c NAME             the timeline as text (weeks; # for a bar), to the output.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/ltplansyms.inc"

NCOL    EQU     56              ; the chart's columns
LCOL    EQU     24              ; ... after the tasks' names (columns 1-24)
TROWS   EQU     19              ; the tasks' rows on the screen (4-22)

        ORG     OVLA
        DW      PEND            ; this LTPLAN's
        DB      1               ; part 1
        LBR     TSCR            ; OVLA + 3: the screen
        LBR     TTEXT           ; OVLA + 6: -c
        LBR     USAGE3          ; OVLA + 9: LTPLAN's usage (here as there is room), then FAILST

USAGE3: SEP     R4
        DW      PIN
        DB      'Usage:  LTPLAN                    the projects (the overview)',0DH,0AH
        DB      '        LTPLAN NAME               the project on the screen',0DH,0AH
        DB      '        LTPLAN -n NAME [title]    a new project (/PLANS/NAME.PLN)',0DH,0AH
        DB      '        LTPLAN -l [NAME]          the projects, or its tasks',0DH,0AH
        DB      '        LTPLAN -d NAME n          task n done',0DH,0AH
        DB      '        LTPLAN -c NAME            its timeline',0DH,0AH
        DB      '        LTPLAN -r NAME            a report      -a NAME   archive it',0DH,0AH
        DB      '        LTPLAN -t OLD NEW [date]  a new project from OLD',0DH,0AH
        DB      '        LTPLAN -s                 TODO and the projects in step (LTPSYNC)',0DH,0AH,0
        LBR     FAILST

; ==== -c: as text
TTEXT:  SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, OMODE
        LDI     0
        STR     RD
        SEP     R4
        DW      TINIT
        SEP     R4
        DW      PHEAD
        SEP     R4
        DW      CRLF
        SEP     R4
        DW      TSCALE
        LDI     0
        PLO     R9
TT1:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBDF    TT9
        LOAD    RD, TROW
        GLO     R9
        STR     RD
        SEP     R4
        DW      TBAR
        SEP     R4
        DW      CRLF
        LOAD    RD, TROW
        LDN     RD
        PLO     R9
        INC     R9
        LBR     TT1
TT9:    LBR     K_MAIN

; ==== the screen
TSCR:   SEP     R4
        DW      TINIT
TS1:    SEP     R4              ; all of it drawn
        DW      PIN
        DB      1BH,'[0m',1BH,'[?25l',1BH,'[2J',0
        LOAD    RD, TLINE       ; the top line, as the project's: "- timeline" (SCRDRW puts TLINE back)
        LDI     1
        STR     RD
        SEP     R4
        DW      TOPLN
        LDI     2
        SEP     R4
        DW      GOTO
        SEP     R4
        DW      TSCALE
        LOAD    RD, TRI         ; the tasks' rows (TRI: the row; TROW: the place in the list, for TBAR)
        LDI     0
        STR     RD
TS2:    LOAD    RD, TRI
        LDN     RD
        ADI     4
        SEP     R4
        DW      GOTO
        LOAD    RD, TTOP
        LDN     RD
        STR     R2
        LOAD    RD, TRI
        LDN     RD
        ADD
        PLO     R9
        LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBDF    TS3
        LOAD    RD, TROW
        GLO     R9
        STR     RD
        SEP     R4
        DW      TBAR
TS3:    SEP     R4
        DW      EOL
        LOAD    RD, TRI
        LDN     RD
        ADI     1
        STR     RD
        XRI     TROWS
        LBNZ    TS2
        LDI     24
        SEP     R4
        DW      GOTO
        SEP     R4
        DW      PIN
        DB      'Arrows: Left / Right in time, Up / Down the tasks   D days  W weeks   Esc back',0
TK:     SEP     R4              ; a key
        DW      RKEYV
        LOAD    RD, KEY
        LDN     RD
        SEP     R4
        DW      UPC
        PLO     R7
        XRI     1BH
        LBZ     SCREEN          ; Esc: the project again
        GLO     R7
        XRI     11H             ; ^Q: saved, and out
        LBZ     KQUIT
        GLO     R7
        XRI     KUP
        LBZ     TUP
        GLO     R7
        XRI     KDOWN
        LBZ     TDN
        GLO     R7
        XRI     KLEFT
        LBZ     TLEFT
        GLO     R7
        XRI     KRIGHT
        LBZ     TRIGHT
        GLO     R7
        XRI     'D'
        LBZ     TDAYS
        GLO     R7
        XRI     'W'
        LBZ     TWEEKS
        LBR     TK
TUP:    LOAD    RD, TTOP
        LDN     RD
        LBZ     TK
        SMI     1
        STR     RD
        LBR     TS1
TDN:    LOAD    RD, TTOP        ; while there are more below
        LDN     RD
        ADI     TROWS
        STR     R2
        LOAD    RD, NREC
        LDN     RD
        SM
        LBNF    TK
        LBZ     TK
        LOAD    RD, TTOP
        LDN     RD
        ADI     1
        STR     RD
        LBR     TS1
TLEFT:  LDI     0FFH            ; 8 columns back or on
        LSKP
TRIGHT: LDI     1
        PLO     R7
        LOAD    RD, STEP        ; RC = 8 x the step
        LDN     RD
        SHL
        SHL
        SHL
        PLO     RC
        LDI     0
        PHI     RC
        LOAD    RD, ORIG
        GLO     R7
        XRI     1
        LBNZ    TLB1
        INC     RD              ; on: ORIG + RC
        LDN     RD
        STR     R2
        GLO     RC
        ADD
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LBR     TS1
TLB1:    INC     RD              ; back: ORIG - RC (not before 2000)
        LDN     RD
        STR     R2
        GLO     RC
        SD
        PLO     RC
        DEC     RD
        LDN     RD
        SMBI    0
        LBNF    TS1
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LBR     TS1
TDAYS:  LDI     1
        LSKP
TWEEKS: LDI     7
        PLO     R7
        LOAD    RD, STEP
        GLO     R7
        STR     RD
        SEP     R4
        DW      TORIG
        LBR     TS1

; ---- the chart's parts
; TINIT: TODN = today's day number (no clock: none), ENDN the project's end's, STEP = 7, ORIG (TORIG), TTOP = 0
TINIT:  LOAD    RD, HAVET
        LDN     RD
        LBZ     TI1
        LOAD    R8, TY
        SEP     R4
        DW      DAYNUM
        LOAD    RA, TODN
        SEP     R4
        DW      PUTRD
TI1:    LOAD    RD, HASEND
        LDN     RD
        LBZ     TI2
        LOAD    R8, ENDS
        SEP     R4
        DW      DAYNUM
        LOAD    RA, ENDN
        SEP     R4
        DW      PUTRD
TI2:    LOAD    RD, STEP
        LDI     7
        STR     RD
        SEP     R4
        DW      TORIG
        LOAD    RD, HIGN        ; all within 56 days (HIGN - ORIG < 56): a column a day
        SEP     R4
        DW      GETRD
        LOAD    RC, ORIG + 1
        GLO     RD
        SEX     RC
        SM
        PLO     RD
        DEC     RC
        GHI     RD
        SMB
        SEX     R2
        LBNF    TI9             ; (no dates: weeks)
        LBNZ    TI9
        GLO     RD
        SMI     NCOL
        LBDF    TI9
        LOAD    RD, STEP
        LDI     1
        STR     RD
TI9:    SEP     R5
; TORIG: ORIG = the first day shown: the Monday of the week of the earliest date (today's, the tasks')
TORIG:  LOAD    RD, LOWN        ; LOWN = 0FFFFH, then the least of today and the tasks' dates; HIGN the latest
        LDI     0FFH            ;  of the tasks'
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, HIGN
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, HAVET
        LDN     RD
        LBZ     TO1
        LOAD    RD, TODN
        SEP     R4
        DW      GETRD
        SEP     R4
        DW      LOWER
TO1:    LDI     0
        PLO     R9
TO2:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBDF    TO5
        GLO     R9
        SEP     R4
        DW      RECADR
        INC     RA
        INC     RA
        LDN     RA
        DEC     RA
        DEC     RA
        ANI     F_DATE
        LBZ     TO3
        GLO     RA
        ADI     T_DUE
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      DAYNUM
        SEP     R4
        DW      LOWER
        SEP     R4
        DW      HIGHER
TO3:    GLO     R9
        SEP     R4
        DW      RECADR
        INC     RA
        INC     RA
        LDN     RA
        DEC     RA
        DEC     RA
        ANI     F_BEG
        LBZ     TO4
        GLO     RA
        ADI     T_BEG
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      DAYNUM
        SEP     R4
        DW      LOWER
        SEP     R4
        DW      HIGHER
TO4:    INC     R9
        LBR     TO2
TO5:    LOAD    RD, LOWN        ; none at all: from 2026-01-05 (a Monday)
        LDA     RD
        XRI     0FFH
        LBNZ    TO6
        LOAD    RD, 9501        ; (2026-01-05)
        LBR     TO7
TO6:    LOAD    RD, LOWN
        SEP     R4
        DW      GETRD
TO7:    GLO     RD              ; back to its Monday: (n + 5) mod 7 days (2000-01-01 was a Saturday)
        ADI     5
        PLO     RC
        GHI     RD
        ADCI    0
        PHI     RC
TO8:    GLO     RC              ; RC mod 7
        SMI     7
        PLO     RB
        GHI     RC
        SMBI    0
        LBNF    TO9
        PHI     RC
        GLO     RB
        PLO     RC
        LBR     TO8
TO9:    GLO     RC
        STR     R2
        GLO     RD
        SM
        PLO     RD
        GHI     RD
        SMBI    0
        PHI     RD
        LOAD    RA, ORIG
        SEP     R4
        DW      PUTRD
        LOAD    RD, TTOP
        LDI     0
        STR     RD
        SEP     R5
; LOWER: LOWN = RD if RD is less (RC used)
LOWER:  LOAD    RC, LOWN + 1
        GLO     RD
        SEX     RC
        SM
        DEC     RC
        GHI     RD
        SMB
        SEX     R2
        LBDF    LW9
        GHI     RD
        STR     RC
        INC     RC
        GLO     RD
        STR     RC
LW9:    SEP     R5
HIGHER: LOAD    RC, HIGN + 1        ; HIGN = RD if RD is more (RC used)
        GLO     RD
        SEX     RC
        SM
        DEC     RC
        GHI     RD
        SMB
        SEX     R2
        LBNF    HI9
        GHI     RD
        STR     RC
        INC     RC
        GLO     RD
        STR     RC
HI9:    SEP     R5
PUTRD:  GHI     RD              ; the 2 bytes at RA = RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        SEP     R5
GETRD:  LDA     RD              ; RD = the 2 bytes at RD
        PHI     RC
        LDN     RD
        PLO     RD
        GHI     RC
        PHI     RD
        SEP     R5
; DAYNUM: the date at R8 (YY MM DD) -> RD = days since 2000-01-01 (R8 kept; RB RC used)
DAYNUM: LDN     R8              ; RD = YY x 365 + the leap days before it ((YY + 3) / 4)
        PLO     RC
        LDI     0
        PHI     RD
        PLO     RD
DY1:    GLO     RC
        LBZ     DY2
        GLO     RD
        ADI     LOW(365)
        PLO     RD
        GHI     RD
        ADCI    HIGH(365)
        PHI     RD
        DEC     RC
        LBR     DY1
DY2:    LDN     R8
        ADI     3
        SHR
        SHR
        SEP     R4
        DW      ADDRD
        INC     R8              ; + the days before its month (CUMD: big-endian words)
        LDN     R8
        SMI     1
        SHL
        ADI     LOW(CUMD)
        PLO     RB
        LDI     HIGH(CUMD)
        ADCI    0
        PHI     RB
        LDA     RB
        PHI     RC
        LDN     RB
        PLO     RC
        GLO     RC
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RC
        STR     R2
        GHI     RD
        ADC
        PHI     RD
        DEC     R8              ; a leap year, March on: + 1
        LDN     R8
        ANI     3
        LBNZ    DY3
        INC     R8
        LDN     R8
        DEC     R8
        SMI     3
        LBNF    DY3
        INC     RD
DY3:    INC     R8              ; + the day - 1
        INC     R8
        LDN     R8
        DEC     R8
        DEC     R8
        SMI     1
ADDRD:  STR     R2              ; RD + D
        GLO     RD
        ADD
        PLO     RD
        GHI     RD
        ADCI    0
        PHI     RD
        SEP     R5
CUMD:   DW      0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334
; COLOF: day number RD -> D = its column (0 - 55); 0FFH: before the first, 0FEH: past the last (RB RC used)
COLOF:  LOAD    RB, ORIG + 1    ; RC = RD - ORIG
        GLO     RD
        SEX     RB
        SM
        PLO     RC
        DEC     RB
        GHI     RD
        SMB
        PHI     RC
        SEX     R2
        LBNF    CF8
        LOAD    RB, STEP        ; RB.1 = the step, RB.0 = the column
        LDN     RB
        PHI     RB
        LDI     0
        PLO     RB
CF1:    GHI     RB              ; RC < the step: this column
        STR     R2
        GLO     RC
        SM
        PLO     R7
        GHI     RC
        SMBI    0
        LBNF    CF5
        PHI     RC
        GLO     R7
        PLO     RC
        INC     RB
        GLO     RB
        XRI     NCOL
        LBNZ    CF1
        LDI     0FEH
        SEP     R5
CF5:    GLO     RB
        SEP     R5
CF8:    LDI     0FFH
        SEP     R5
; TSCALE: two lines - the months (their first day's column), then the scale: . a column, | today, > the end
TSCALE: LOAD    RD, LBUF        ; LBUF = 56 spaces
        LDI     NCOL
        PLO     RC
SC1:    LDI     ' '
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    SC1
        LOAD    RD, SDY         ; SD = the year ORIG is in, January (the year: while its next 1 January is not past ORIG)
        LDI     0
        STR     RD
        INC     RD
        LDI     1
        STR     RD
        INC     RD
        STR     RD
SC2:    LOAD    RD, SDY
        LDN     RD
        ADI     1
        STR     RD
        LOAD    R8, SDY
        SEP     R4
        DW      DAYNUM
        LOAD    RC, ORIG + 1    ; past ORIG? then back one
        GLO     RD
        SEX     RC
        SM
        DEC     RC
        GHI     RD
        SMB
        SEX     R2
        LBNF    SC2
        LOAD    RD, SDY         ; (past it: the year before)
        LDN     RD
        SMI     1
        STR     RD
SC3:    LDI     26              ; then 26 months from January of it: each one's name at its column
        PLO     R9
SC4:    LOAD    R8, SDY
        SEP     R4
        DW      DAYNUM
        SEP     R4
        DW      COLOF
        PLO     R7
        XRI     0FEH
        LBZ     SC6
        GLO     R7
        XRI     0FFH
        LBZ     SC5
        GLO     R7              ; room for 3 letters?
        SMI     NCOL - 2
        LBDF    SC5
        GLO     R7
        ADI     LOW(LBUF)
        PLO     RD
        LDI     HIGH(LBUF)
        PHI     RD
        LOAD    RA, SDM         ; its name: MNAMES + 3 x (month - 1)
        LDN     RA
        SMI     1
        PLO     RC
        SHL
        STR     R2
        GLO     RC
        ADD
        ADI     LOW(MNAMES)
        PLO     RA
        LDI     HIGH(MNAMES)
        ADCI    0
        PHI     RA
        LDA     RA
        STR     RD
        INC     RD
        LDA     RA
        STR     RD
        INC     RD
        LDN     RA
        STR     RD
SC5:    LOAD    RD, SDM         ; the next month
        LDN     RD
        ADI     1
        STR     RD
        XRI     13
        LBNZ    SC55
        LDI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADI     1
        STR     RD
SC55:   DEC     R9
        GLO     R9
        LBNZ    SC4
SC6:    SEP     R4              ; the months' line
        DW      PIN
        DB      '                        ',0
        LOAD    R8, LBUF
        LDI     NCOL
        PLO     R9
SC7:    LDA     R8
        SEP     R4
        DW      PUTC
        DEC     R9
        GLO     R9
        LBNZ    SC7
        SEP     R4
        DW      CRLF
        LOAD    RD, TCOL        ; today's column, the end's
        LDI     0FDH
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, HAVET
        LDN     RD
        LBZ     SC8
        LOAD    RD, TODN
        SEP     R4
        DW      GETRD
        SEP     R4
        DW      COLOF
        PLO     R7
        LOAD    RD, TCOL
        GLO     R7
        STR     RD
SC8:    LOAD    RD, HASEND
        LDN     RD
        LBZ     SC9
        LOAD    RD, ENDN
        SEP     R4
        DW      GETRD
        SEP     R4
        DW      COLOF
        PLO     R7
        LOAD    RD, ECOL
        GLO     R7
        STR     RD
SC9:    SEP     R4              ; the scale's line
        DW      PIN
        DB      '   | today   > the end  ',0
        LDI     0
        PLO     R9
SC10:   LOAD    RD, TCOL
        LDN     RD
        STR     R2
        GLO     R9
        XOR
        LBNZ    SC11
        LDI     '|'
        LBR     SC13
SC11:   LOAD    RD, ECOL
        LDN     RD
        STR     R2
        GLO     R9
        XOR
        LBNZ    SC12
        LDI     '>'
        LBR     SC13
SC12:   LDI     '.'
SC13:   SEP     R4
        DW      PUTC
        INC     R9
        GLO     R9
        XRI     NCOL
        LBNZ    SC10
        LBR     CRLF
MNAMES: DB      'JanFebMarAprMayJunJulAugSepOctNovDec'
; TBAR: the task at place TROW in the list: "12 Fit the board        " then its bar, a column at a time
TBAR:   LOAD    RD, TROW
        LDN     RD
        SEP     R4
        DW      ORDP
        LDN     RD
        SEP     R4
        DW      RECADR
        LOAD    RD, TREC
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LDN     RA              ; its number, in two columns
        SMI     10
        LBDF    TB1
        LDI     ' '
        SEP     R4
        DW      PUTC
TB1:    LDN     RA
        SEP     R4
        DW      PN
        LDI     ' '
        SEP     R4
        DW      PUTC
        GLO     RA              ; its text: 20 columns
        ADI     T_TXT
        PLO     R8
        GHI     RA
        PHI     R8
        LDI     21
        PLO     R9
TB2:    DEC     R9
        GLO     R9
        LBZ     TB4
        LDA     R8
        LBZ     TB3
        SEP     R4
        DW      PUTC
        LBR     TB2
TB3:    DEC     R8              ; (then spaces)
        LDI     ' '
        SEP     R4
        DW      PUTC
        LBR     TB2
TB4:    LDI     ' '
        SEP     R4
        DW      PUTC
        SEP     R4
        DW      TREC2RA
        INC     RA
        INC     RA
        LDN     RA
        ANI     F_DATE
        LBNZ    TB5
        SEP     R4
        DW      PIN
        DB      '(no date)',0
        SEP     R5
TB5:    DEC     RA              ; DUEN = its due; BEGN = its start (TBEGIN)
        DEC     RA
        GLO     RA
        ADI     T_DUE
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      DAYNUM
        LOAD    RA, DUEN
        SEP     R4
        DW      PUTRD
        SEP     R4
        DW      TBEGIN
        LOAD    RD, BEGN        ; columns: CS (0FFH before: 0), CE (0FEH past: the last)
        SEP     R4
        DW      GETRD
        SEP     R4
        DW      COLOF
        PLO     R7
        XRI     0FEH
        LBZ     TB10            ; starts past the end: nothing
        GLO     R7
        XRI     0FFH
        LBNZ    TB6
        PLO     R7
TB6:    LOAD    RD, CS
        GLO     R7
        STR     RD
        LOAD    RD, DUEN
        SEP     R4
        DW      GETRD
        SEP     R4
        DW      COLOF
        PLO     R7
        XRI     0FFH
        LBZ     TB10            ; due before the first: nothing
        GLO     R7
        PLO     RC              ; (RC.0: 0FEH = past - a milestone not shown)
        XRI     0FEH
        LBNZ    TB7
        LDI     NCOL - 1
        PLO     R7
TB7:    LOAD    RD, CE
        GLO     R7
        STR     RD
        SEP     R4              ; its kind: KIND = the character ('*' '=' '!' or 0: a bar)
        DW      TREC2RA
        INC     RA
        INC     RA
        LDN     RA
        ANI     F_MILE
        LBZ     TB71
        GLO     RC              ; a milestone past the end: none
        XRI     0FEH
        LBZ     TB10
        LDI     '*'
        LBR     TB8
TB71:   DEC     RA
        LDN     RA
        XRI     S_DONE
        LBNZ    TB72
        LDI     '='
        LBR     TB8
TB72:   SEP     R4              ; overdue?
        DW      TREC2RA
        SEP     R4
        DW      DSTATE
        XRI     2
        LBNZ    TB73
        LDI     '!'
        LBR     TB8
TB73:   LOAD    RD, OMODE       ; a bar: to the output #, on the screen reverse spaces (0)
        LDN     RD
        LBZ     TB74
        LDI     0
        LBR     TB8
TB74:   LDI     '#'
TB8:    PLO     R7
        LOAD    RD, KIND
        GLO     R7
        STR     RD
        LBR     TB11
TB10:   LOAD    RD, CS          ; no bar: CS past CE
        LDI     1
        STR     RD
        INC     RD
        LDI     0
        STR     RD
TB11:   LDI     0               ; the columns
        PLO     R9
TB12:   LOAD    RD, CS          ; in the bar?
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBNF    TB15
        LOAD    RD, CE
        LDN     RD
        STR     R2
        GLO     R9
        SD
        LBNF    TB15
        LOAD    RD, KIND
        LDN     RD
        LBZ     TB13
        XRI     '*'             ; a milestone: only at CE
        LBNZ    TB125
        LOAD    RD, CE
        LDN     RD
        STR     R2
        GLO     R9
        XOR
        LBNZ    TB15
TB125:  LOAD    RD, KIND
        LDN     RD
        LBR     TB17
TB13:   SEP     R4              ; reverse video, a space
        DW      PIN
        DB      1BH,'[7m ',1BH,'[0m',0
        LBR     TB18
TB15:   LOAD    RD, TCOL        ; not in it: today's column |, else a space
        LDN     RD
        STR     R2
        GLO     R9
        XOR
        LBNZ    TB16
        LDI     '|'
        LBR     TB17
TB16:   LDI     ' '
TB17:   SEP     R4
        DW      PUTC
TB18:   INC     R9
        GLO     R9
        XRI     NCOL
        LBNZ    TB12
        SEP     R5
TREC2RA: LOAD   RD, TREC        ; RA = the task
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        SEP     R5
; TBEGIN: BEGN = the task's start: its start date; else the latest due of those it comes after; else, still to come
;         (not done, a clock, due after today), today; else its due. Never after its due.
TBEGIN: SEP     R4
        DW      TREC2RA
        INC     RA
        INC     RA
        LDN     RA
        DEC     RA
        DEC     RA
        ANI     F_BEG
        LBZ     TG1
        GLO     RA
        ADI     T_BEG
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      DAYNUM
        LBR     TG8
TG1:    LOAD    RD, BEGN        ; BEGN = 0 (none yet), then the latest of theirs
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LDI     0
        PLO     R9
TG2:    SEP     R4              ; the R9.0-th it comes after
        DW      TREC2RA
        GLO     RA
        ADI     T_DEP
        STR     R2
        GLO     R9
        ADD
        PLO     RA
        LDN     RA
        LBZ     TG5
        SEP     R4
        DW      FINDNUM
        LBDF    TG4
        INC     RA
        INC     RA
        LDN     RA
        DEC     RA
        DEC     RA
        ANI     F_DATE
        LBZ     TG4
        GLO     RA
        ADI     T_DUE
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      DAYNUM
        LOAD    RC, BEGN + 1    ; later than BEGN?
        GLO     RD
        SEX     RC
        SM
        DEC     RC
        GHI     RD
        SMB
        SEX     R2
        LBNF    TG4
        LOAD    RA, BEGN
        SEP     R4
        DW      PUTRD
TG4:    INC     R9
        GLO     R9
        XRI     4
        LBNZ    TG2
TG5:    LOAD    RD, BEGN        ; one found?
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBZ     TG6
        LOAD    RD, BEGN
        SEP     R4
        DW      GETRD
        LBR     TG8
TG6:    LOAD    RD, DUEN        ; none: today if it is still to come, else its due
        SEP     R4
        DW      GETRD
        LOAD    RC, HAVET
        LDN     RC
        LBZ     TG8
        SEP     R4
        DW      TREC2RA
        INC     RA
        LDN     RA
        XRI     S_DONE
        LBZ     TG8
        LOAD    RC, TODN + 1    ; today before the due?
        GLO     RD
        SEX     RC
        SM
        DEC     RC
        GHI     RD
        SMB
        SEX     R2
        LBNF    TG8
        LOAD    RD, TODN
        SEP     R4
        DW      GETRD
TG8:    LOAD    RC, DUEN + 1    ; never after its due
        GLO     RD
        SEX     RC
        SD
        DEC     RC
        GHI     RD
        SDB
        SEX     R2
        LBDF    TG9
        LOAD    RD, DUEN
        SEP     R4
        DW      GETRD
TG9:    LOAD    RA, BEGN
        LBR     PUTRD

; ---- the timeline's variables (0 in the file, so 0 each time it is loaded)
ORIG:   DB      0, 0            ; the first column's day (big-endian, as all of these)
TODN:   DB      0, 0
ENDN:   DB      0, 0
LOWN:   DB      0, 0
HIGN:   DB      0, 0
DUEN:   DB      0, 0
BEGN:   DB      0, 0
STEP:   DB      0               ; 7: weeks, 1: days
TTOP:   DB      0               ; the first task shown
TROW:   DB      0
TRI:    DB      0
TCOL:   DB      0               ; TCOL ECOL: today's column, the end's (0FDH: none), in this order
ECOL:   DB      0
CS:     DB      0               ; CS CE: the bar's first and last columns, in this order
CE:     DB      0
KIND:   DB      0
SDY:    DB      0               ; SDY SDM SDD: a date (YY MM DD), in this order
SDM:    DB      0
SDD:    DB      0
TREC:   DB      0, 0
OVEND:
        END
