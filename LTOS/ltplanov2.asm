; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltplanov2.asm - LTPLAN2.OVL: a project's report, its archiving, and a new project made from it (plan:
;   PLANS/LTPLAN-planner.md, phase 5). Loaded by LTPLAN.PRG (OVLOAD 2) into the file's room (OVLA) once the project
;   is read (its tasks in RECS); it uses LTPLAN.PRG's names (out/ltplansyms.inc). MODE says which:
;
;   LTPLAN -r NAME              (5) the report, to the output: the project, how much is done, what is late (and by
;                               how many days), what is ready now, what waits on other tasks, what was done (with
;                               the day). R on the overview: on the screen, a screen at a time.
;   LTPLAN -a NAME              (6) archive: its status done, moved to /PLANS/DONE (its TODO lines go at the sync on
;                               the way out). A on the overview, after a Y.
;   LTPLAN -t OLD NEW [date]    (7) a new project NEW made from OLD (in /PLANS, or /PLANS/DONE): its tasks, all to do
;                               again, the same "comes after", every date moved so the earliest falls on the date
;                               given (today if none); OLD's title; active.
;   LTPLAN -m OLD NEW           (8) the project OLD gets the name NEW, then LTPSYNC and the overview. E on the overview
;                               runs it, after an LTPSYNC (LTPSYNC -o -m OLD NEW): a tick in TODO is brought in while
;                               its line still has the project's old name.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/ltplansyms.inc"

        ORG     OVLA
        DW      PEND            ; this LTPLAN's
        DB      2               ; part 2
        LBR     PGO             ; OVLA + 3: MODE says which

PGO:    LOAD    RD, MODE
        LDN     RD
        XRI     6
        LBZ     ARCH
        LDN     RD
        XRI     7
        LBZ     TMPL
        LDN     RD
        XRI     8
        LBZ     TMPL
; ==== the report (MODE 5)
REPORT: LOAD    RD, NLINE
        LDI     0
        STR     RD
        LOAD    RD, FROMOV      ; from the overview: the screen (a page at a time); else the output
        LDN     RD
        LBZ     RP0
        SEP     R4
        DW      PIN
        DB      1BH,'[?25h',1BH,'[2J',1BH,'[H',0
        LDI     1
        LSKP
RP0:    LDI     0
        PLO     R7
        LOAD    RD, OMODE
        GLO     R7
        STR     RD
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        SEP     R4
        DW      PHEAD
        SEP     R4
        DW      RLN
        LOAD    RD, NOTE
        LDN     RD
        LBZ     RP1
        LOAD    R8, NOTE
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      RLN
RP1:    LOAD    RD, HAVET
        LDN     RD
        LBZ     RP2
        SEP     R4
        DW      PIN
        DB      'Today ',0
        LOAD    R8, TY
        SEP     R4
        DW      PDATE3
        SEP     R4
        DW      RLN
        LOAD    R8, TY
        SEP     R4
        DW      DAYNUM
        LOAD    RA, TODN
        SEP     R4
        DW      PUTRD
RP2:    SEP     R4
        DW      RLN
        SEP     R4
        DW      PIN
        DB      'Tasks: ',0
        SEP     R4
        DW      PCOUNT
        SEP     R4
        DW      PIN
        DB      '.',0
        SEP     R4
        DW      RLN
        LDI     1               ; the parts: 1 late, 2 ready now, 3 waiting on others, 4 done
        PLO     R9
RP3:    LOAD    RD, PART
        GLO     R9
        STR     RD
        SEP     R4
        DW      RPART
        LOAD    RD, PART
        LDN     RD
        PLO     R9
        INC     R9
        GLO     R9
        XRI     5
        LBNZ    RP3
        LOAD    RD, FROMOV      ; from the overview: a key, then the overview again
        LDN     RD
        LBZ     K_MAIN
        SEP     R4
        DW      PIN
        DB      0DH,0AH,'A key: back to the projects.',0
        SEP     R4
        DW      RKEYV
        LBR     OVERVIEW
; RPART: the tasks of part PART (in the list's order), its heading first - if there are any
RPART:  LOAD    RD, PHEAD2      ; none yet
        LDI     0
        STR     RD
        LDI     0
        PLO     R9
RA1:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBDF    RA9
        LOAD    RD, RI
        GLO     R9
        STR     RD
        SEP     R4
        DW      ORDP
        LDN     RD
        SEP     R4
        DW      RECADR
        SEP     R4
        DW      SETTGT
        SEP     R4              ; which part is it in?
        DW      WHICH
        STR     R2
        LOAD    RD, PART
        LDN     RD
        XOR
        LBNZ    RA8
        LOAD    RD, PHEAD2      ; the heading, the first time
        LDN     RD
        LBNZ    RA2
        LDI     1
        STR     RD
        SEP     R4
        DW      RLN
        LOAD    RD, PART
        LDN     RD
        SMI     1
        PLO     RC
        LOAD    R8, HEADS
RA11:   GLO     RC
        LBZ     RA12
RA13:   LDA     R8
        LBNZ    RA13
        DEC     RC
        LBR     RA11
RA12:   SEP     R4
        DW      TSTR
        SEP     R4
        DW      RLN
RA2:    SEP     R4              ; "  3 Write the BIOS" then what is said of it
        DW      TGTRA
        LDN     RA
        SMI     10
        LBDF    RA3
        LDI     ' '
        SEP     R4
        DW      PUTC
RA3:    SEP     R4
        DW      PIN
        DB      '  ',0
        SEP     R4
        DW      TGTRA
        LDN     RA
        SEP     R4
        DW      PN
        LDI     ' '
        SEP     R4
        DW      PUTC
        GLO     RA
        ADI     T_TXT
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      SAYS
        SEP     R4
        DW      RLN
        SEP     R4              ; its note
        DW      TGTRA
        LDN     RA
        SEP     R4
        DW      FINDNT
        LBDF    RA8
        SEP     R4
        DW      PIN
        DB      '       Note: ',0
        SEP     R4
        DW      PNT
        SEP     R4
        DW      RLN
RA8:    LOAD    RD, RI
        LDN     RD
        PLO     R9
        INC     R9
        LBR     RA1
RA9:    SEP     R5
HEADS:  DB      'Late:',0,'Ready now:',0,'Waiting on other tasks:',0,'Done:',0
; WHICH: the task at TGT -> D: 4 done, 1 late (not done, due before today), 3 waiting (one it comes after not done),
;        else 2 ready
WHICH:  SEP     R4
        DW      TGTRA
        INC     RA
        LDN     RA
        DEC     RA
        XRI     S_DONE
        LBNZ    WH1
        LDI     4
        SEP     R5
WH1:    SEP     R4
        DW      DSTATE
        XRI     2
        LBNZ    WH2
        LDI     1
        SEP     R5
WH2:    LOAD    RD, WI          ; each it comes after (WI: FINDNUM uses R7): done, or not there?
        LDI     0
        STR     RD
WH3:    SEP     R4
        DW      TGTRA
        LOAD    RD, WI
        LDN     RD
        STR     R2
        GLO     RA
        ADI     T_DEP
        ADD
        PLO     RA
        LDN     RA
        LBZ     WH5
        SEP     R4
        DW      FINDNUM
        LBDF    WH4
        INC     RA
        LDN     RA
        XRI     S_DONE
        LBZ     WH4
        LDI     3
        SEP     R5
WH4:    LOAD    RD, WI
        LDN     RD
        ADI     1
        STR     RD
        XRI     4
        LBNZ    WH3
WH5:    LDI     2
        SEP     R5
; SAYS: what is said of the task at TGT in part PART: late "  (due 2026-11-28, 4 days late)", ready / waiting
;       "  (due ...)" and waiting " after 2,3", done "  (done 2026-12-03)"
SAYS:   LOAD    RD, PART
        LDN     RD
        XRI     4
        LBNZ    SY2
        SEP     R4              ; done: its day, if it has one
        DW      TGTRA
        INC     RA
        INC     RA
        LDN     RA
        ANI     F_DON
        LBZ     SY9
        SEP     R4
        DW      PIN
        DB      '  (done ',0
        SEP     R4
        DW      TGTRA
        GLO     RA
        ADI     T_DON
        LBR     SY5
SY2:    SEP     R4              ; the due date, if any
        DW      TGTRA
        INC     RA
        INC     RA
        LDN     RA
        ANI     F_DATE
        LBZ     SY6
        SEP     R4
        DW      PIN
        DB      '  (due ',0
        SEP     R4
        DW      TGTRA
        GLO     RA
        ADI     T_DUE
SY5:    PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      PDATE3
        LOAD    RD, PART        ; late: by how many days
        LDN     RD
        XRI     1
        LBNZ    SY55
        SEP     R4
        DW      PIN
        DB      ', ',0
        SEP     R4
        DW      TGTRA
        GLO     RA
        ADI     T_DUE
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      DAYNUM
        LOAD    RC, TODN + 1    ; RD = today - its due
        GLO     RD
        SEX     RC
        SD
        PLO     RD
        DEC     RC
        GHI     RD
        SDB
        PHI     RD
        SEX     R2
        SEP     R4
        DW      K_PDEC          ; (K_PDEC: to the output, as PUTC's OMODE 0 - the screen too)
        SEP     R4
        DW      PIN
        DB      ' days late',0
SY55:   SEP     R4
        DW      PIN
        DB      ')',0
SY6:    LOAD    RD, PART        ; waiting: after which
        LDN     RD
        XRI     3
        LBNZ    SY9
        SEP     R4
        DW      TGTRA
        SEP     R4
        DW      DEPSTR
        SEP     R4
        DW      PIN
        DB      ' after ',0
        LOAD    R8, DBUF + 1
        LBR     TSTR
SY9:    SEP     R5
; RLN: a new line; on the screen, after 21 a pause: a key goes on, Esc stops (back to the projects)
RLN:    SEP     R4
        DW      CRLF
        LOAD    RD, OMODE
        LDN     RD
        XRI     1
        LBNZ    RL9
        LOAD    RD, NLINE
        LDN     RD
        ADI     1
        STR     RD
        XRI     21
        LBNZ    RL9
        LDI     0
        STR     RD
        SEP     R4
        DW      PIN
        DB      '-- a key: more, Esc: stop --',0
        SEP     R4
        DW      RKEYV
        SEP     R4
        DW      PIN
        DB      0DH,1BH,'[K',0
        LOAD    RD, KEY
        LDN     RD
        XRI     1BH
        LBZ     OVERVIEW
RL9:    SEP     R5

; ==== archive (MODE 6): status done, saved in /PLANS/DONE, the old one removed (ARCDONE in LTPLAN.PRG)
ARCH:   LOAD    RD, MYDIR       ; OLDDIR = /PLANS (to remove it from, once saved)
        LOAD    RA, OLDDIR
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
        LOAD    RF, SPDONE      ; /PLANS/DONE: there, or made
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        LBDF    ARBAD
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBNF    AH2
        LOAD    RA, FN11        ; (mkfold.inc's MK1, in LTPLAN.PRG: KS_FNAME in WDIR)
        LOAD    RD, KS_FNAME
        LDI     11
        PLO     RC
AH1:    LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    AH1
        SEP     R4
        DW      MK1
AH2:    LOAD    RA, SPDONE      ; LNAME = /PLANS/DONE/NAME.PLN: not there already
        LOAD    RD, LNAME
AH3:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    AH3
        DEC     RD
        LDI     '/'
        STR     RD
        INC     RD
        LOAD    RA, PNAME
AH4:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    AH4
        DEC     RD
        LOAD    RA, SPLN
AH5:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    AH5
        LOAD    RF, LNAME
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        LBDF    ARBAD
        SEP     R4
        DW      KEEPDIR         ; MYDIR = /PLANS/DONE
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBDF    AH6
        SEP     R4
        DW      PIN
        DB      'There is one of that name in /PLANS/DONE already: rename one first.',0DH,0AH,0
        LBR     FAILST
AH6:    LOAD    RD, PST         ; done
        LDI     3
        STR     RD
        LBR     ARCDONE
ARBAD:  LBR     BADNM
SPDONE: DB      '/PLANS/DONE',0

; ==== a new name (MODE 8): the project FN11 in MYDIR -> PNAME (as REN.PRG does it)
RENM:   LOAD    RA, PNAME       ; KS_NNAME = the name, spaces to 8, PLN
        LOAD    RD, KS_NNAME
        LDI     8
        PLO     RC
RM1:    LDN     RA
        LBZ     RM2
        INC     RA
        LBR     RM3
RM2:    LDI     ' '
RM3:    STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    RM1
        LDI     'P'
        STR     RD
        INC     RD
        LDI     'L'
        STR     RD
        INC     RD
        LDI     'N'
        STR     RD
        SEP     R4
        DW      RMDIR
        LOAD    RD, KS_NNAME    ; free?
        SEP     R4
        DW      KS_FINDN
        LBNF    SAMEPJ
        SEP     R4
        DW      RMDIR
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBDF    NOPROJ
        SEP     R4              ; read-only (PROTECT): said, nothing done
        DW      PROTQ
        LBDF    FAILST
        LOAD    RD, KS_ENTP     ; a long name goes; the new name in the old one's place
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R4
        DW      KS_KILLLFN
        LBDF    KS_CARDF
        LOAD    RD, KS_ENTP
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, KS_NNAME
        LDI     11
        PLO     RB
RM4:    LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    RM4
        LOAD    RD, KS_DSEC
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_DIRWR
        LBDF    KS_CARDF
        LBR     SYNCGO
RMDIR:  LOAD    RD, MYDIR
        LOAD    RA, KS_WDIR
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
        SEP     R5
        INCL    "protq.inc"

; ==== a new project from this one (MODE 7): LTPLAN -t OLD NEW [date]
TMPL:   LOAD    RD, SVRF        ; the line again: past -t and OLD, then NEW and the date
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LDI     2
        PLO     R9
TM1:    SEP     R4              ; two words passed over
        DW      K_SKIPSP
TM2:    LDN     RF
        LBZ     TMBAD
        XRI     ' '
        LBZ     TM3
        INC     RF
        LBR     TM2
TM3:    DEC     R9
        GLO     R9
        LBNZ    TM1
        SEP     R4              ; NEW: letters and digits, upper case, 8 at most -> PNAME (OLD's name no longer needed)
        DW      K_SKIPSP
        LOAD    RD, PNAME
        LDI     8
        PLO     RC
TM4:    LDN     RF
        LBZ     TM5
        XRI     ' '
        LBZ     TM5
        GLO     RC
        LBZ     TMNAME
        LDA     RF
        SEP     R4
        DW      UPC
        STR     RD
        INC     RD
        DEC     RC
        SMI     '0'
        LBNF    TMNAME
        SMI     10
        LBNF    TM4
        SMI     'A' - '0' - 10
        LBNF    TMNAME
        SMI     26
        LBDF    TMNAME
        LBR     TM4
TM5:    LDI     0
        STR     RD
        GLO     RC
        XRI     8
        LBZ     TMBAD
        LOAD    RD, MODE
        LDN     RD
        XRI     8
        LBZ     RENM
        SEP     R4              ; the date: given, or today (no clock: the dates stay as they are)
        DW      K_SKIPSP
        LDN     RF
        LBZ     TM6
        SEP     R4
        DW      PARSEDT
        LBDF    TMDATE
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBNZ    TMBAD
        LBR     TM7
TM6:    LOAD    RD, HAVET
        LDN     RD
        LBZ     TM9
        SEP     R4
        DW      TODAY
TM7:    LOAD    R8, PY          ; SHIFT = the date's day number - the earliest's (none: 0)
        SEP     R4
        DW      DAYNUM
        LOAD    RA, SHIFT
        SEP     R4
        DW      PUTRD
        SEP     R4
        DW      EARLIEST
        LBDF    TM8
        LOAD    RC, SHIFT + 1
        GLO     RD
        SEX     RC
        SD
        STR     RC
        DEC     RC
        GHI     RD
        SDB
        STR     RC
        SEX     R2
        LBR     TM9
TM8:    LOAD    RD, SHIFT
        LDI     0
        STR     RD
        INC     RD
        STR     RD
TM9:    LDI     0               ; each task: to do, no day done, its dates moved
        PLO     R9
TN1:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBDF    TN9
        GLO     R9
        SEP     R4
        DW      RECADR
        INC     RA
        LDI     0
        STR     RA
        INC     RA
        LDN     RA
        ANI     0FFH - F_DON
        STR     RA
        DEC     RA
        DEC     RA
        SEP     R4
        DW      SETTGT
        LDI     T_DUE
        PLO     R7
        LDI     F_DATE
        SEP     R4
        DW      MOVEDT
        LDI     T_BEG
        PLO     R7
        LDI     F_BEG
        SEP     R4
        DW      MOVEDT
        INC     R9
        LBR     TN1
TN9:    LOAD    RD, HASEND      ; its end too
        LDN     RD
        LBZ     TN10
        LOAD    R8, ENDS
        SEP     R4
        DW      MOVE3
TN10:   LOAD    RD, PST         ; active
        LDI     1
        STR     RD
        SEP     R4
        DW      MKLNAME
        LBR     NEWP            ; (LTPLAN.PRG: made, saved, said)
TMBAD:  LBR     USAGE
TMNAME: LBR     BADNM
TMDATE: SEP     R4
        DW      PIN
        DB      'Not a date: YYYY-MM-DD, MM-DD, T or +n.',0DH,0AH,0
        LBR     FAILST
; MOVEDT: the task at TGT's date at offset R7.0 moved by SHIFT, if its flag (D) is set
MOVEDT: PHI     RB              ; (not on the stack: TGTRA's call writes there)
        SEP     R4
        DW      TGTRA
        GHI     RB
        STR     R2
        INC     RA
        INC     RA
        LDN     RA
        AND
        LBZ     MV9
        DEC     RA
        DEC     RA
        GLO     RA
        STR     R2
        GLO     R7
        ADD
        PLO     R8
        GHI     RA
        PHI     R8
; MOVE3: the date at R8 (YY MM DD) moved by SHIFT days
MOVE3:  SEP     R4
        DW      DAYNUM
        LOAD    RC, SHIFT + 1   ; + SHIFT
        GLO     RD
        SEX     RC
        ADD
        PLO     RD
        DEC     RC
        GHI     RD
        ADC
        PHI     RD
        SEX     R2
        SEP     R4              ; -> PY PM PD
        DW      DATEOF
        LOAD    RD, PY          ; back at R8
        LDA     RD
        STR     R8
        INC     R8
        LDA     RD
        STR     R8
        INC     R8
        LDN     RD
        STR     R8
MV9:    SEP     R5
; EARLIEST: RD = the earliest of the tasks' dates (due, start); DF = 1: none
EARLIEST: LOAD  RD, LOWN
        LDI     0FFH
        STR     RD
        INC     RD
        STR     RD
        LDI     0
        PLO     R9
EA1:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBDF    EA5
        GLO     R9
        SEP     R4
        DW      RECADR
        LDI     T_DUE
        PLO     R7
        LDI     F_DATE
        SEP     R4
        DW      LOWDT
        GLO     R9
        SEP     R4
        DW      RECADR
        LDI     T_BEG
        PLO     R7
        LDI     F_BEG
        SEP     R4
        DW      LOWDT
        INC     R9
        LBR     EA1
EA5:    LOAD    RD, LOWN
        LDA     RD
        XRI     0FFH
        LBZ     EA8
        LOAD    RD, LOWN
        SEP     R4
        DW      GETRD
        ADI     0
        SEP     R5
EA8:    SMI     0               ; (D = 0: DF = 1)
        SEP     R5
; LOWDT: the date at RA + R7.0, if flag D is set: LOWN = it if it is earlier
LOWDT:  STR     R2
        INC     RA
        INC     RA
        LDN     RA
        DEC     RA
        DEC     RA
        AND
        LBZ     LD9
        GLO     RA
        STR     R2
        GLO     R7
        ADD
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      DAYNUM
        LOAD    RC, LOWN + 1
        GLO     RD
        SEX     RC
        SM
        DEC     RC
        GHI     RD
        SMB
        SEX     R2
        LBDF    LD9
        GHI     RD
        STR     RC
        INC     RC
        GLO     RD
        STR     RC
LD9:    SEP     R5

; ---- dates as day numbers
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
; DAYNUM: the date at R8 (YY MM DD) -> RD = days since 2000-01-01 (R8 kept; RB RC used) - as LTPLAN1.OVL's
DAYNUM: LDN     R8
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
        INC     R8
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
        DEC     R8
        LDN     R8
        ANI     3
        LBNZ    DY3
        INC     R8
        LDN     R8
        DEC     R8
        SMI     3
        LBNF    DY3
        INC     RD
DY3:    INC     R8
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
; DATEOF: day number RD -> PY PM PD (the year: 365 or 366 days off at a time; then the months, MLEN) (RA RC used)
DATEOF: LOAD    RA, PY
        LDI     0
        STR     RA
        INC     RA
        LDI     1
        STR     RA
DQ1:    LOAD    RA, PY          ; RC = this year's days
        LDN     RA
        ANI     3
        LBNZ    DQ2
        LOAD    RC, 366
        LBR     DQ3
DQ2:    LOAD    RC, 365
DQ3:    GLO     RC              ; RD < it: this year
        STR     R2
        GLO     RD
        SM
        PLO     RA
        GHI     RC
        STR     R2
        GHI     RD
        SMB
        LBNF    DQ4
        PHI     RD
        GLO     RA
        PLO     RD
        LOAD    RA, PY
        LDN     RA
        ADI     1
        STR     RA
        LBR     DQ1
DQ4:    SEP     R4              ; the months: RD < this month's days (RD.1 is 0 by now)
        DW      MLEN
        STR     R2
        GHI     RD
        LBNZ    DQ5
        GLO     RD
        SM
        LBNF    DQ6
DQ5:    GLO     RD
        SM
        PLO     RD
        GHI     RD
        SMBI    0
        PHI     RD
        LOAD    RA, PM
        LDN     RA
        ADI     1
        STR     RA
        LBR     DQ4
DQ6:    LOAD    RA, PD          ; the day
        GLO     RD
        ADI     1
        STR     RA
        SEP     R5

; ---- this part's variables (0 in the file, so 0 each time it is loaded)
TODN:   DB      0, 0
SHIFT:  DB      0, 0
LOWN:   DB      0, 0
NLINE:  DB      0
PART:   DB      0
PHEAD2: DB      0
RI:     DB      0
WI:     DB      0
OVEND:
        END
