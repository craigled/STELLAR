; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltpsync.asm - LTPSYNC.PRG: LTPLAN's projects and TODO's list kept in step (plan: PLANS/LTPLAN-planner.md, phase 3).
;   LTPLAN starts it (LTPLAN -s, Y on the overview, and on leaving LTPLAN after a change); CRON can too.
;
;   LTPSYNC [-q] [-o [words]]   -q: one line said; -o: then LTPLAN (the overview, or with these words) again
;
; A project's task in TODO is an ordinary line, its project's name and number in front: "[ ] 2026-12-20 ELF21/2:
; Fit the board". Each time:
;   1. a line ticked in TODO marks its task done in the project (with today as the day done); the line stays ticked;
;   2. every ready task - not done, in an active project, everything it comes after done - has its line, brought up
;      to date (text, date, !): the project is the master copy of all but "done";
;   3. a line not ticked whose task is not ready (or gone) is taken out;
;   4. TODO holds 50 tasks: the soonest due go in, and LTPSYNC says how many did not fit.
; Other lines of TODO are kept as they are. TODO.TXT is written only if it changed.
;
; Memory: the code and variables $3000-$47FF; TODO.TXT $4800-$57FF (read); the ready tasks $5800-$5FFF (32 x 64);
; a project $6000-$6BFF (read, changed and written; then the new TODO.TXT is made there); TODO's lines $7700-$7ABF
; (60 x 16); the projects' names $7AC0-$7BFF (40 x 8). verify_ltplan.py runs it on the simulated Elf2K.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

TBUF    EQU     4800H           ; TODO.TXT as read
TBTOP   EQU     5800H
CAND    EQU     5800H           ; the ready tasks: C_SZ bytes each -
C_SZ    EQU     64
C_DUE   EQU     0               ;  due YY MM DD
C_FL    EQU     3               ;  flags: F_DATE, F_URG; 80H: chosen
C_CODE  EQU     4               ;  the project's name (8, spaces after)
C_NUM   EQU     12              ;  the task's number
C_TXT   EQU     13              ;  its text (TMAX + 0)
CMAX    EQU     32              ; (at most 32 a sync)
PBUF    EQU     6000H           ; a project (read, changed, written); then the new TODO.TXT (NBUF: too big - not written)
PBTOP   EQU     6C00H           ; (page-aligned: PUTC checks the high byte)
PBMAX   EQU     PBTOP - PBUF - 64  ; a project read no bigger than this (TICKS checks the room for each "=date " and "[x] ")
NBUF    EQU     PBUF
TLIN    EQU     7700H           ; TODO's lines: L_SZ bytes each -
L_SZ    EQU     16
L_PTR   EQU     0               ;  where it starts in TBUF
L_KIND  EQU     2               ;  1: a project's task ("CODE/n:")
L_TICK  EQU     3               ;  1: ticked
L_CODE  EQU     4               ;  its project (8, spaces after)
L_NUM   EQU     12              ;  its task
LMAX    EQU     60
NAMES   EQU     7AC0H           ; the projects: 8 bytes each (spaces after)
NMAXP   EQU     40
TMAX    EQU     47              ; a task's text
TDMAX   EQU     59              ; a TODO line's text
F_DATE  EQU     1
F_URG   EQU     2
TK_SZ   EQU     16              ; a project's task (TASKS, in the variables):
K_NUM   EQU     0               ;  its number
K_ST    EQU     1               ;  status (3: done)
K_FL    EQU     2               ;  F_DATE F_URG; 4: it has a box; 8: in the project
K_DUE   EQU     3
K_DEP   EQU     6               ;  4
K_BOX   EQU     10              ;  where its box is (or would go)
K_TXT   EQU     12              ;  where its text starts
KMAX    EQU     48

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:0.1',0
START:  LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        LOAD    RD, VARS        ; the variables: 0
        LOAD    RC, VEND - VARS
ST0:    LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    ST0
        GHI     RC
        LBNZ    ST0
        LOAD    RD, K_STAT
        LDI     0
        STR     RD
        LOAD    RD, OMODE       ; messages to the screen
        LDI     3
        STR     RD
        LOAD    RD, SVRF
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R4              ; today, if there is a clock
        DW      RTCGET
        LBDF    ST3
        LOAD    RD, HAVET
        LDI     1
        STR     RD
        LOAD    RA, YY          ; TY TM TD = YY MON DAY
        LOAD    RD, TY
        LDN     RA
        STR     RD
        INC     RD
        DEC     RA
        LDN     RA
        STR     RD
        INC     RD
        DEC     RA
        LDN     RA
        STR     RD
ST3:    LOAD    RD, SVRF
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
AR1:    SEP     R4              ; -q -o
        DW      K_SKIPSP
        LDN     RF
        LBZ     AR9
        XRI     '-'
        LBNZ    USAGE
        INC     RF
        LDA     RF
        SEP     R4
        DW      UPC
        XRI     'Q'
        LBNZ    AR2
        LOAD    RD, QUIET
        LBR     AR3
AR2:    DEC     RF
        LDA     RF
        SEP     R4
        DW      UPC
        XRI     'O'
        LBNZ    USAGE
        LOAD    RD, SVRF        ; (what comes after it is for LTPLAN)
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RD, AGAIN
        LDI     1
        STR     RD
        LBR     AR9
AR3:    LDI     1
        STR     RD
        LDN     RF
        LBZ     AR1
        XRI     ' '
        LBNZ    USAGE
        LBR     AR1
; ---- 1. TODO.TXT read, its lines found (TLIN)
AR9:    SEP     R4              ; "Starting up..." (startup.inc): PIN rubs it out
        DW      STUP
        SEP     R4
        DW      READTODO
; ---- 2. the projects' names
        SEP     R4
        DW      PNAMES
; ---- 3. each project: ticks in, then its ready tasks out
        LOAD    RD, PI
        LDI     0
        STR     RD
PJ1:    LOAD    RD, NPRJ
        LDN     RD
        STR     R2
        LOAD    RD, PI
        LDN     RD
        SM
        LBDF    PJ9
        SEP     R4
        DW      DOPROJ
        LOAD    RD, PI
        LDN     RD
        ADI     1
        STR     RD
        LBR     PJ1
; ---- 4. the new TODO.TXT
PJ9:    SEP     R4
        DW      NEWTODO
; ---- 5. what was done
        SEP     R4
        DW      PIN
        DB      'Synced with TODO: ',0
        LOAD    RD, NTICK
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' done from TODO, ',0
        LOAD    RD, NOUT
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' ready in TODO',0
        LOAD    RD, NLEFT
        LDN     RD
        LBZ     DNE1
        SEP     R4
        DW      PIN
        DB      ' (',0
        LOAD    RD, NLEFT
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' more did not fit: TODO holds 50)',0
DNE1:    SEP     R4
        DW      PIN
        DB      '.',0DH,0AH,0
        LOAD    RD, AGAIN       ; -o: LTPLAN again
        LDN     RD
        LBZ     K_MAIN
        LOAD    RA, SLTPLAN
        LOAD    RD, 7000H       ; (LINE: the command line K_EXEC runs)
DNE2:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    DNE2
        DEC     RD              ; (the words after -o: in the same line, further on)
        LOAD    RC, SVRF
        LDA     RC
        PHI     RA
        LDN     RC
        PLO     RA
DNE3:   LDA     RA
        STR     RD
        INC     RD
        BNZ     DNE3
        LBR     K_EXEC
SLTPLAN: DB     'LTPLAN',0
        INCL    "startup.inc"

; ---- troubles
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        LBR     FAILST
USAGE:  SEP     R4
        DW      PIN
        DB      'Usage:  LTPSYNC [-q] [-o]   LTPLAN',39,'s projects and TODO in step',0DH,0AH,0
FAILST: LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     K_MAIN
TODOBIG: SEP    R4
        DW      PIN
        DB      '/TODO.TXT is too big to sync.',0DH,0AH,0
        LBR     FAILST
RDFAIL: SEP     R4
        DW      PIN
        DB      'A file could not be read.',0DH,0AH,0
        LBR     FAILST
WRFAIL: SEP     R4
        DW      PIN
        DB      'Not saved: the card or the folder may be full.',0DH,0AH,0
        LBR     FAILST

; ==== TODO.TXT
; READTODO: /TODO.TXT -> TBUF (a 0 after it; none: empty), and its lines into TLIN (blank ones left out)
READTODO: LOAD  RD, TBUF
        LDI     0
        STR     RD
        SEP     R4
        DW      TODONM
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBDF    RT5
        LOAD    RD, HADTODO
        LDI     1
        STR     RD
        LOAD    RD, KS_DSIZE    ; fits?
        LDA     RD
        LBNZ    TODOBIG
        LDA     RD
        LBNZ    TODOBIG
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GLO     RC
        SDI     LOW(TBTOP - TBUF - 1)
        GHI     RC
        SDBI    HIGH(TBTOP - TBUF - 1)
        LBNF    TODOBIG
        LOAD    RD, TBUF
        SEP     R4
        DW      LOADIT
RT5:    LOAD    RF, TBUF        ; the lines
RT6:    LDN     RF
        LBZ     RT9
        GHI     RF              ; R8 = its start
        PHI     R8
        GLO     RF
        PLO     R8
        SEP     R4              ; blank: left out
        DW      SKIPWS
        LDN     RF
        LBZ     RT9
        XRI     0DH
        LBZ     RT8
        LDN     RF
        XRI     0AH
        LBZ     RT8
        LOAD    RD, NTL         ; one more line (60 at most: more is too big)
        LDN     RD
        XRI     LMAX
        LBZ     TODOBIG
        LDN     RD
        ADI     1
        STR     RD
        SMI     1
        SEP     R4
        DW      LINADR
        GHI     R8
        STR     RA
        INC     RA
        GLO     R8
        STR     RA
        INC     RA
        LDI     0               ; not a project's, not ticked - yet
        STR     RA
        INC     RA
        STR     RA
        DEC     RA
        DEC     RA
        DEC     RA
        SEP     R4              ; a project's task?
        DW      PLANLN
RT8:    LDN     RF              ; to the next line
        LBZ     RT9
        LDA     RF
        XRI     0AH
        LBNZ    RT8
        LBR     RT6
RT9:    SEP     R5
TODONM: LOAD    RD, KS_WDIR     ; FN11 = TODO.TXT, WDIR = the root
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RA, STODO
        LOAD    RD, FN11
        LDI     11
        PLO     RC
TN1:    LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    TN1
        SEP     R5
STODO:  DB      'TODO    TXT'
; LINADR: D = a line's number -> RA = its entry in TLIN (RC used)
LINADR: PLO     RA
        LDI     0
        PHI     RA
        LDI     4
        SEP     R4
        DW      SHLRA
        GLO     RA
        ADI     LOW(TLIN)
        PLO     RA
        GHI     RA
        ADCI    HIGH(TLIN)
        PHI     RA
        SEP     R5
; PLANLN: the line at RF (past its spaces), entry at RA: "[x] 2026-12-20 ! CODE/n: ..." - a project's task?
;         L_KIND, L_TICK, L_CODE, L_NUM set. (RF moved; RA kept)
PLANLN: GHI     RA
        PHI     R9
        GLO     RA
        PLO     R9
        LDN     RF              ; [x]: ticked if not a space (as TODO reads it)
        XRI     '['
        LBNZ    PL2
        INC     RF
        LDA     RF
        PLO     RB
        LDN     RF
        XRI     ']'
        LBZ     PL1
        DEC     RF
        DEC     RF
        LBR     PL2
PL1:    INC     RF
        GLO     RB
        XRI     ' '
        LBZ     PL2
        GLO     R9
        ADI     L_TICK
        PLO     RD
        GHI     R9
        PHI     RD
        LDI     1
        STR     RD
PL2:    SEP     R4              ; a date, a !
        DW      SKIPWS
        SEP     R4
        DW      SDATE
        SEP     R4
        DW      SKIPWS
        LDN     RF
        XRI     '!'
        LBNZ    PL3
        INC     RF
        SEP     R4
        DW      WORDEND
        LBDF    PL25
        DEC     RF
        LBR     PL3
PL25:   SEP     R4
        DW      SKIPWS
PL3:    GLO     R9              ; CODE: 1-8 letters / digits, upper case
        ADI     L_CODE
        PLO     RD
        GHI     R9
        PHI     RD
        LDI     8
        PLO     RC
PL4:    LDN     RF
        XRI     '/'
        LBZ     PL5
        GLO     RC
        LBZ     PLNO
        LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        SMI     '0'
        LBNF    PLNO
        SMI     10
        LBNF    PL4
        SMI     'A' - '0' - 10
        LBNF    PLNO
        SMI     26
        LBDF    PLNO
        LBR     PL4
PL5:    GLO     RC
        XRI     8
        LBZ     PLNO
PL51:   GLO     RC              ; spaces after it
        LBZ     PL6
        LDI     ' '
        STR     RD
        INC     RD
        DEC     RC
        LBR     PL51
PL6:    INC     RF              ; /n:
        SEP     R4
        DW      DECNUM
        LBDF    PLNO
        GHI     RD
        LBNZ    PLNO
        GLO     RD
        LBZ     PLNO
        SMI     100
        LBDF    PLNO
        LDN     RF
        XRI     ':'
        LBNZ    PLNO
        GLO     R9
        ADI     L_NUM
        PLO     RA
        GHI     R9
        PHI     RA
        GLO     RD
        STR     RA
        GLO     R9
        ADI     L_KIND
        PLO     RA
        LDI     1
        STR     RA
PLNO:   GHI     R9
        PHI     RA
        GLO     R9
        PLO     RA
        SEP     R5
; SDATE: a date (YYYY-MM-DD) at RF passed over -> PY PM PD; DF = 1: none
SDATE:  LOAD    RD, STRICT
        LDI     1
        STR     RD
        SEP     R4
        DW      PARSEDT
        LOAD    RD, STRICT      ; (DF kept)
        LDI     0
        STR     RD
        SEP     R5
; LOADIT: the file just found (KS_FINDN) -> RD, a 0 after it; END = its end
LOADIT: LOAD    RA, KS_LDDST
        GHI     RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        LOAD    RD, KS_LDSKIP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_LOADF
        LBDF    RDFAIL
        LOAD    RD, KS_LDEND
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LDI     0
        STR     RA
        LOAD    RD, PEND2
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        SEP     R5

; ==== the projects
; PNAMES: /PLANS/*.PLN -> NAMES (40 at most), PLDIR = /PLANS
PNAMES: LOAD    RF, SPLX
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        LBDF    NM9
        LOAD    RD, KS_WDIR
        LOAD    RA, PLDIR
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
        LOAD    RA, PATPLN
        LOAD    RD, KS_PAT
        LDI     11
        PLO     RC
NM1:    LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    NM1
        SEP     R4
        DW      KS_DOPEN
NM2:    SEP     R4
        DW      KS_DNEXT
        LBDF    NM9
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    NM2
        LOAD    RD, NPRJ
        LDN     RD
        XRI     NMAXP
        LBZ     NM9
        LDN     RD
        ADI     1
        STR     RD
        SMI     1
        SEP     R4
        DW      NAMADR
        LDI     8
        PLO     RC
NM3:    LDA     RF
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        LBNZ    NM3
        LBR     NM2
NM9:    SEP     R5
SPLX:   DB      '/PLANS/X',0
PATPLN: DB      '????????PLN'
; NAMADR: D = a project's number -> RA = its name (NAMES + 8 x it; RC used)
NAMADR: PLO     RA
        LDI     0
        PHI     RA
        LDI     3
        SEP     R4
        DW      SHLRA
        GLO     RA
        ADI     LOW(NAMES)
        PLO     RA
        GHI     RA
        ADCI    HIGH(NAMES)
        PHI     RA
        SEP     R5
; DOPROJ: project PI - read; TODO's ticks for it brought in (saved if any); its ready tasks into CAND
DOPROJ: LOAD    RD, PI          ; FN11 = its name + PLN, WDIR = /PLANS
        LDN     RD
        SEP     R4
        DW      NAMADR
        LOAD    RD, FN11
        LDI     8
        PLO     RC
DJ1:    LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    DJ1
        LDI     'P'
        STR     RD
        INC     RD
        LDI     'L'
        STR     RD
        INC     RD
        LDI     'N'
        STR     RD
        LOAD    RD, PLDIR
        LOAD    RA, KS_WDIR
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBDF    DJ9
        LOAD    RD, KS_DSIZE    ; too big to change safely: said, left alone
        LDA     RD
        LBNZ    DJBIG
        LDA     RD
        LBNZ    DJBIG
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GLO     RC
        SDI     LOW(PBMAX)
        GHI     RC
        SDBI    HIGH(PBMAX)
        LBNF    DJBIG
        LOAD    RD, PBUF
        SEP     R4
        DW      LOADIT
        SEP     R4
        DW      PPARSE
        SEP     R4              ; TODO's ticks
        DW      TICKS
        LOAD    RD, PCHG
        LDN     RD
        LBZ     DJ5
        GLO     RD              ; saved (RC = its bytes, WDIR = /PLANS)
        LOAD    RD, PEND2
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GLO     RC
        SMI     LOW(PBUF)
        PLO     RC
        GHI     RC
        SMBI    HIGH(PBUF)
        PHI     RC
        LOAD    RD, PLDIR
        LOAD    RA, KS_WDIR
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
        LOAD    RD, FN11
        LOAD    RA, PBUF
        SEP     R4
        DW      K_SAVER
        LBDF    WRFAIL
DJ5:    LOAD    RD, PSTAT       ; active: its ready tasks
        LDN     RD
        XRI     1
        LBNZ    DJ9
        LBR     READY
DJ9:    SEP     R5
DJBIG:  SEP     R4
        DW      PIN
        DB      'Left alone (too big to sync): /PLANS/',0
        LOAD    RD, PI
        LDN     RD
        SEP     R4
        DW      NAMADR
        LDI     8
        PLO     RC
DJB1:   LDA     RA
        XRI     ' '
        LBZ     DJB2
        XRI     ' '
        SEP     R4
        DW      PUTC
        DEC     RC
        GLO     RC
        LBNZ    DJB1
DJB2:   SEP     R4
        DW      PIN
        DB      '.PLN',0DH,0AH,0
        SEP     R5
; PPARSE: the project in PBUF -> PSTAT (active unless STATUS says), TASKS (NT), their places in PBUF
PPARSE: LOAD    RD, PSTAT
        LDI     1
        STR     RD
        LOAD    RD, NT
        LDI     0
        STR     RD
        LOAD    RD, PCHG
        LDI     0
        STR     RD
        LOAD    RD, MARK        ; no numbers seen
        LDI     100
        PLO     RC
PP0:    LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    PP0
        LOAD    RF, PBUF
PP1:    LDN     RF
        LBZ     PP9
        SEP     R4
        DW      SKIPWS
        LDN     RF
        SMI     '0'
        LBNF    PP2
        SMI     10
        LBNF    PPT
PP2:    LOAD    R8, HDRKW       ; STATUS: only
        SEP     R4
        DW      KWHDR
        XRI     2
        LBNZ    PPN
        SEP     R4
        DW      SKIPWS
        LOAD    R8, STKW
        SEP     R4
        DW      KWHDR
        LBZ     PPN
        ADI     LOW(STMAP - 1)
        PLO     RD
        LDI     HIGH(STMAP - 1)
        ADCI    0
        PHI     RD
        LDN     RD
        PLO     RC
        LOAD    RD, PSTAT
        GLO     RC
        STR     RD
PPN:    LDN     RF              ; the next line
        LBZ     PP9
        LDA     RF
        XRI     0AH
        LBNZ    PPN
        LBR     PP1
PP9:    SEP     R5
PPT:    SEP     R4              ; a task: 1-99, not seen before
        DW      DECNUM
        GHI     RD
        LBNZ    PPN
        GLO     RD
        LBZ     PPN
        SMI     100
        LBDF    PPN
        GLO     RD
        ADI     LOW(MARK)
        PLO     RA
        LDI     HIGH(MARK)
        PHI     RA
        LDN     RA
        LBNZ    PPN
        LDI     1
        STR     RA
        LOAD    RA, NT
        LDN     RA
        XRI     KMAX
        LBZ     PPN
        LDN     RA
        ADI     1
        STR     RA
        SMI     1
        SEP     R4
        DW      TKADR
        SEP     R4              ; (TCUR = it)
        DW      SETCUR
        GLO     RA              ; cleared
        PLO     R8
        GHI     RA
        PHI     R8
        LDI     TK_SZ
        PLO     RC
PT0:    LDI     0
        STR     R8
        INC     R8
        DEC     RC
        GLO     RC
        LBNZ    PT0
        GLO     RD
        STR     RA
        SEP     R4
        DW      SKIPWS
        LDI     K_BOX           ; where its box is (or would go)
        SEP     R4
        DW      PUTRF
        LDN     RF              ; [ ] [~] [?] [x]
        XRI     '['
        LBNZ    PT3
        INC     RF
        LDA     RF
        PLO     RB
        LDN     RF
        XRI     ']'
        LBZ     PT1
        DEC     RF
        DEC     RF
        LBR     PT3
PT1:    INC     RF
        SEP     R4
        DW      GETCUR
        INC     RA
        INC     RA
        LDN     RA
        ORI     4               ; it has a box
        STR     RA
        DEC     RA
        LDI     3               ; done unless ' ' ~ ?
        PLO     RC
        GLO     RB
        XRI     ' '
        LBZ     PT11
        GLO     RB
        XRI     '~'
        LBZ     PT11
        GLO     RB
        XRI     '?'
        LBNZ    PT12
PT11:   LDI     0
        PLO     RC
PT12:   GLO     RC
        STR     RA
PT3:    SEP     R4              ; the due date
        DW      SKIPWS
        SEP     R4
        DW      SDATE
        LBDF    PT4
        SEP     R4
        DW      GETCUR
        INC     RA
        INC     RA
        LDN     RA
        ORI     F_DATE
        STR     RA
        INC     RA
        LOAD    RD, PY
        LDA     RD
        STR     RA
        INC     RA
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
PT4:    SEP     R4              ; < > = ! * in any order, then the text
        DW      SKIPWS
        LDN     RF
        XRI     '<'
        LBZ     PTDEP
        LDN     RF
        XRI     '>'
        LBZ     PT45
        LDN     RF
        XRI     '='
        LBNZ    PT5
PT45:   INC     RF
        SEP     R4
        DW      SDATE
        LBNF    PT4
        DEC     RF
        LBR     PT9
PT5:    LDN     RF
        XRI     '!'
        LBZ     PT55
        LDN     RF
        XRI     '*'
        LBNZ    PT9
PT55:   LDA     RF
        PLO     R7
        SEP     R4
        DW      WORDEND
        LBDF    PT56
        DEC     RF
        LBR     PT9
PT56:   GLO     R7
        XRI     '!'
        LBNZ    PT4
        SEP     R4
        DW      GETCUR
        INC     RA
        INC     RA
        LDN     RA
        ORI     F_URG
        STR     RA
        LBR     PT4
PTDEP:  INC     RF              ; <1,2 (4 at most)
        SEP     R4
        DW      GETCUR
        GLO     RA
        ADI     K_DEP
        PLO     R9
        GHI     RA
        ADCI    0
        PHI     R9
        LDI     4
        PLO     R7
PD1:    SEP     R4
        DW      DECNUM
        LBDF    PT4
        GLO     R7
        LBZ     PD2
        GLO     RD
        STR     R9
        INC     R9
        DEC     R7
PD2:    LDN     RF
        XRI     ','
        LBNZ    PT4
        INC     RF
        LBR     PD1
PT9:    LDI     K_TXT           ; the text starts here
        SEP     R4
        DW      PUTRF
        LBR     PPN
; TKADR: D = a task's place -> RA = its entry in TASKS (RC used). SETCUR / GETCUR: TCUR = RA / RA = TCUR
TKADR:  PLO     RA
        LDI     0
        PHI     RA
        LDI     4
        SEP     R4
        DW      SHLRA
        GLO     RA
        ADI     LOW(TASKS)
        PLO     RA
        GHI     RA
        ADCI    HIGH(TASKS)
        PHI     RA
        SEP     R5
SETCUR: LOAD    RC, TCUR
        GHI     RA
        STR     RC
        INC     RC
        GLO     RA
        STR     RC
        SEP     R5
GETCUR: LOAD    RC, TCUR
        LDA     RC
        PHI     RA
        LDN     RC
        PLO     RA
        SEP     R5
; PUTRF: TCUR's 2 bytes at offset D = RF (RA RC used)
PUTRF:  PLO     RB
        SEP     R4
        DW      GETCUR
        GLO     RA
        STR     R2
        GLO     RB
        ADD
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        GHI     RF
        STR     RA
        INC     RA
        GLO     RF
        STR     RA
        SEP     R5
; FINDT: task number D -> RA its entry (DF = 0); DF = 1: none (RC used)
FINDT:  PLO     RC
        LOAD    RA, TASKS
        LOAD    RD, NT
        LDN     RD
        PHI     RC
FT1:    GHI     RC
        LBZ     FT8
        LDN     RA
        STR     R2
        GLO     RC
        XOR
        LBZ     FT9
        GLO     RA
        ADI     TK_SZ
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        GHI     RC
        SMI     1
        PHI     RC
        LBR     FT1
FT8:    SMI     0               ; (D = 0)
        SEP     R5
FT9:    ADI     0               ; (D = 0: DF = 0)
        SEP     R5
; TICKS: TODO's ticked lines of this project -> its tasks done ("[x]", "=today " before the text), PCHG = 1
TICKS:  LOAD    RD, LI
        LDI     0
        STR     RD
TI1:    LOAD    RD, NTL
        LDN     RD
        STR     R2
        LOAD    RD, LI
        LDN     RD
        SM
        LBDF    TI9
        LDN     RD
        SEP     R4
        DW      LINADR
        INC     RA              ; a project's task, ticked, of this project?
        INC     RA
        LDA     RA
        LBZ     TI8
        LDA     RA
        LBZ     TI8
        SEP     R4
        DW      SAMECODE
        LBNF    TI8
        LDN     RA              ; (RA at L_NUM) its task, not done yet?
        SEP     R4
        DW      FINDT
        LBDF    TI8
        SEP     R4
        DW      SETCUR
        INC     RA
        LDN     RA
        XRI     3
        LBZ     TI8
        LOAD    RD, PEND2       ; room for 16 more bytes? (none: left for a later sync)
        LDA     RD
        PHI     RC
        LDN     RD
        ADI     16
        GHI     RC
        ADCI    0
        XRI     HIGH(PBTOP)
        LBZ     TI8
        LDI     3
        STR     RA
        LOAD    RD, PCHG
        LDI     1
        STR     RD
        LOAD    RD, NTICK
        LDN     RD
        ADI     1
        STR     RD
        INC     RA              ; a box? its mark 'x'; none: "[x] " put in
        LDN     RA
        ANI     4
        LBZ     TI3
        SEP     R4
        DW      GETCUR
        GLO     RA
        ADI     K_BOX
        PLO     RA
        LDA     RA
        PHI     RD
        LDN     RA
        PLO     RD
        INC     RD
        LDI     'x'
        STR     RD
        LBR     TI4
TI3:    LDI     K_BOX
        SEP     R4
        DW      GETPTR
        LOAD    R8, SBOXX
        LDI     4
        SEP     R4
        DW      INSERT
TI4:    LOAD    RD, HAVET       ; the day done: "=2026-12-02 " before its text
        LDN     RD
        LBZ     TI8
        LOAD    R9, DBUF2
        LOAD    RD, OMODE
        LDN     RD
        PLO     R7
        LDI     2
        STR     RD
        LDI     '='
        SEP     R4
        DW      PUTC
        LOAD    R8, TY
        SEP     R4
        DW      PDATE3
        LDI     ' '
        SEP     R4
        DW      PUTC
        LOAD    RD, OMODE
        GLO     R7
        STR     RD
        LDI     K_TXT
        SEP     R4
        DW      GETPTR
        LOAD    R8, DBUF2
        LDI     12
        SEP     R4
        DW      INSERT
TI8:    LOAD    RD, LI
        LDN     RD
        ADI     1
        STR     RD
        LBR     TI1
TI9:    SEP     R5
SBOXX:  DB      '[x] '
; SAMECODE: the 8 bytes at RA = project PI's name? DF = 1 if so; RA past them either way
SAMECODE: GHI   RA
        PHI     R8
        GLO     RA
        PLO     R8
        LOAD    RD, PI
        LDN     RD
        SEP     R4
        DW      NAMADR          ; (RA: its name)
        LDI     8
        PLO     RC
        LDI     1
        PHI     RC
SA1:    LDA     RA
        STR     R2
        LDA     R8
        XOR
        LBZ     SA2
        LDI     0
        PHI     RC
SA2:    DEC     RC
        GLO     RC
        LBNZ    SA1
        GHI     R8
        PHI     RA
        GLO     R8
        PLO     RA
        GHI     RC
        SHR
        SEP     R5
; GETPTR: RD = TCUR's 2 bytes at offset D
GETPTR: PLO     RB
        SEP     R4
        DW      GETCUR
        GLO     RA
        STR     R2
        GLO     RB
        ADD
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        LDA     RA
        PHI     RD
        LDN     RA
        PLO     RD
        SEP     R5
; INSERT: D bytes from R8 put in at RD in PBUF (the rest moved up, PEND2 too); every task's places past RD moved
;         on as well (RA RB RC R9 used)
INSERT: PLO     RB              ; RB.0 = how many
        LOAD    RA, IPOS        ; (kept for ADJP)
        GHI     RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        INC     RA
        GLO     RB
        STR     RA
        LOAD    RA, PEND2       ; R9 = the end (its 0), RC = the bytes from RD to it, with the 0
        LDA     RA
        PHI     R9
        LDN     RA
        PLO     R9
        GLO     RD
        STR     R2
        GLO     R9
        SM
        PLO     RC
        GHI     RD
        STR     R2
        GHI     R9
        SMB
        PHI     RC
        INC     RC
        GLO     RB              ; RA = the new end
        STR     R2
        GLO     R9
        ADD
        PLO     RA
        GHI     R9
        ADCI    0
        PHI     RA
        GHI     RA              ; PEND2 = it
        STR     R2
        GLO     RA
        PLO     R7
        LOAD    R9, PEND2
        LDN     R2
        STR     R9
        INC     R9
        GLO     R7
        STR     R9
        GHI     RA              ; (RA, R9 = the ends, back to front)
        PHI     R9
        GLO     RA
        PLO     R9
        GLO     RB
        STR     R2
        GLO     R9
        SM
        PLO     R9
        GHI     R9
        SMBI    0
        PHI     R9
IN1:    LDN     R9              ; moved up, from the end
        STR     RA
        DEC     R9
        DEC     RA
        DEC     RC
        GLO     RC
        LBNZ    IN1
        GHI     RC
        LBNZ    IN1
IN2:    GLO     RB              ; the new bytes
        LBZ     ADJP
        LDA     R8
        STR     RD
        INC     RD
        DEC     RB
        LBR     IN2
; ADJP: every task's places (box, text) past IPOS moved on ICNT
ADJP:   LOAD    RA, TASKS
        LOAD    RD, NT
        LDN     RD
        PLO     R7
AJ1:    GLO     R7
        LBZ     AJ9
        GLO     RA
        ADI     K_BOX
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
        SEP     R4
        DW      AJONE
        SEP     R4
        DW      AJONE           ; (K_TXT follows K_BOX)
        GLO     RA
        ADI     TK_SZ
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        DEC     R7
        LBR     AJ1
AJ9:    SEP     R5
AJONE:  LOAD    RD, IPOS        ; the place at R8 (big-endian): past IPOS? + ICNT. R8 moved past it
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        INC     RD
        LDN     RD
        PLO     RB              ; RB.0 = ICNT
        LDA     R8
        PHI     RD
        LDN     R8
        PLO     RD              ; RD = the place
        GLO     RC              ; IPOS - place: no borrow = not past
        STR     R2
        GLO     RD
        SD
        GHI     RD
        STR     R2
        GHI     RC
        SDB
        LBDF    AO9
        GLO     RB
        STR     R2
        GLO     RD
        ADD
        STR     R8
        DEC     R8
        GHI     RD
        ADCI    0
        STR     R8
        INC     R8
AO9:    INC     R8
        SEP     R5
; READY: this project's ready tasks (not done; every one it comes after done) -> CAND
READY:  LOAD    RD, TI
        LDI     0
        STR     RD
RY1:    LOAD    RD, NT
        LDN     RD
        STR     R2
        LOAD    RD, TI
        LDN     RD
        SM
        LBDF    RY9
        LDN     RD
        SEP     R4
        DW      TKADR
        SEP     R4
        DW      SETCUR
        INC     RA
        LDN     RA
        XRI     3
        LBZ     RY8
        SEP     R4              ; each it comes after: done (or not there)
        DW      GETCUR
        GLO     RA
        ADI     K_DEP
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
        LDI     4
        PLO     R7
RY2:    LDA     R8
        LBZ     RY3
        SEP     R4
        DW      FINDT
        LBDF    RY25
        INC     RA
        LDN     RA
        XRI     3
        LBNZ    RY8
RY25:   DEC     R7
        GLO     R7
        LBNZ    RY2
RY3:    SEP     R4
        DW      ADDCAND
RY8:    LOAD    RD, TI
        LDN     RD
        ADI     1
        STR     RD
        LBR     RY1
RY9:    SEP     R5
; ADDCAND: task TCUR of project PI -> CAND (full: in place of the latest due, if this one is sooner)
ADDCAND: LOAD   RD, NCAND
        LDN     RD
        XRI     CMAX
        LBZ     AC5
        LDN     RD
        ADI     1
        STR     RD
        SMI     1
        SEP     R4
        DW      CADR
        LBR     AC7
AC5:    LOAD    RD, NLEFT       ; full: one left out either way
        LDN     RD
        ADI     1
        STR     RD
        SEP     R4              ; the latest due (R9) - later than this one?
        DW      LATEST
        GHI     R9
        PHI     RA
        GLO     R9
        PLO     RA
        SEP     R4
        DW      GETCUR          ; (RA: TCUR now; R9 kept)
        GLO     RA
        ADI     K_FL
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
        SEP     R4
        DW      KEYCMP          ; this one (R8: flags, due) against R9's: DF = 1 if it is not sooner
        LBDF    AC9
        GHI     R9
        PHI     RA
        GLO     R9
        PLO     RA
AC7:    SEP     R4              ; RA = the room: filled from TCUR
        DW      FILLC
AC9:    SEP     R5
; SHLRA: RA shifted left D times (RC used)
SHLRA:  PLO     RC
SH1:    GLO     RC
        LBZ     SH9
        GLO     RA
        SHL
        PLO     RA
        GHI     RA
        SHLC
        PHI     RA
        DEC     RC
        LBR     SH1
SH9:    SEP     R5
; CADR: D = a ready task's place -> RA (CAND + 64 x it)
CADR:   PLO     RA
        LDI     0
        PHI     RA
        LDI     6
        PLO     RC
CA1:    GLO     RA
        SHL
        PLO     RA
        GHI     RA
        SHLC
        PHI     RA
        DEC     RC
        GLO     RC
        LBNZ    CA1
        GHI     RA
        ADI     HIGH(CAND)
        PHI     RA
        SEP     R5
; LATEST: R9 = the ready task due latest (no date: latest of all)
LATEST: LOAD    R9, CAND
        LOAD    RA, CAND
        LDI     CMAX
        PLO     R7
LT1:    GLO     R7
        LBZ     LT9
        GHI     RA              ; R8 = RA's flags (C_FL then back to its due)
        PHI     R8
        GLO     RA
        ADI     C_FL
        PLO     R8
        SEP     R4
        DW      KEYCMPC         ; RA's against R9's: DF = 1 if RA's is not sooner -> it is the latest so far
        LBNF    LT2
        GHI     RA
        PHI     R9
        GLO     RA
        PLO     R9
LT2:    GLO     RA
        ADI     C_SZ
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        DEC     R7
        LBR     LT1
LT9:    SEP     R5
; KEYCMP: R8 -> a task's flags then due (TASKS' order: K_FL, K_DUE) against the ready task at R9: DF = 1 if R8's is
;         not sooner. KEYCMPC: R8 -> a ready task's flags (C_FL, its due 3 before it). Sooner: a date before none,
;         then the earlier. (RB RC used)
KEYCMP: LDN     R8              ; RB.1 = its flags, RC = its due
        PHI     RB
        GLO     R8
        ADI     1
        PLO     RC
        GHI     R8
        ADCI    0
        PHI     RC
        LBR     KC1
KEYCMPC: LDN    R8
        PHI     RB
        GLO     R8
        SMI     3
        PLO     RC
        GHI     R8
        SMBI    0
        PHI     RC
KC1:    GLO     R9              ; R9's flags
        ADI     C_FL
        PLO     RD
        GHI     R9
        ADCI    0
        PHI     RD
        LDN     RD
        ANI     F_DATE
        PLO     RB              ; RB.0 = R9's dated
        GHI     RB
        ANI     F_DATE
        LBNZ    KC2
        SMI     0               ; this one has none: not sooner
        SEP     R5
KC2:    GLO     RB              ; this one dated, R9's not: sooner
        LBNZ    KC3
        ADI     0
        SEP     R5
KC3:    GHI     R9              ; both: the dates
        PHI     RD
        GLO     R9
        PLO     RD
        LDI     3
        PLO     RB
KC4:    LDA     RD
        STR     R2
        LDA     RC
        SM
        LBNZ    KC9
        DEC     RB
        GLO     RB
        LBNZ    KC4
        SMI     0               ; the same: not sooner
KC9:    SEP     R5
; FILLC: the ready task at RA = TCUR of project PI: due, flags, the project's name, the number, the text
FILLC:  GHI     RA
        PHI     R9
        GLO     RA
        PLO     R9
        SEP     R4
        DW      GETCUR          ; RA = TCUR
        GLO     RA              ; due, flags
        ADI     K_DUE
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
        LDA     R8
        STR     R9
        INC     R9
        LDA     R8
        STR     R9
        INC     R9
        LDA     R8
        STR     R9
        INC     R9
        INC     RA
        INC     RA
        LDN     RA
        DEC     RA
        DEC     RA
        ANI     F_DATE + F_URG
        STR     R9
        INC     R9
        GHI     RA              ; (RD: TCUR for later)
        PHI     RD
        GLO     RA
        PLO     RD
        LOAD    RA, PI          ; the name
        LDN     RA
        SEP     R4
        DW      NAMADR
        LDI     8
        PLO     RC
FC1:    LDA     RA
        STR     R9
        INC     R9
        DEC     RC
        GLO     RC
        LBNZ    FC1
        LDN     RD              ; the number
        STR     R9
        INC     R9
        LDI     K_TXT           ; the text, to its line's end (TMAX at most)
        SEP     R4
        DW      GETPTR
        LDI     TMAX
        PLO     RC
FC2:    GLO     RC
        LBZ     FC3
        LDA     RD
        PLO     RB
        LBZ     FC3
        XRI     0DH
        LBZ     FC3
        GLO     RB
        XRI     0AH
        LBZ     FC3
        GLO     RB
        STR     R9
        INC     R9
        DEC     RC
        LBR     FC2
FC3:    GLO     RC              ; (spaces at the end left out: RC.0 = TMAX - its length)
        XRI     TMAX
        LBZ     FC4
        DEC     R9
        LDN     R9
        INC     R9
        XRI     ' '
        LBNZ    FC4
        DEC     R9
        INC     RC
        LBR     FC3
FC4:    LDI     0
        STR     R9
        SEP     R5

; ==== the new TODO.TXT (in PBUF's room: NBUF)
NEWTODO: LOAD   RD, OMODE       ; written into NBUF (R9)
        LDI     2
        STR     RD
        LOAD    R9, NBUF
        LOAD    RD, LI          ; TODO's lines: kept, but a project's not ticked (made again below if ready)
        LDI     0
        STR     RD
NT1:    LOAD    RD, NTL
        LDN     RD
        STR     R2
        LOAD    RD, LI
        LDN     RD
        SM
        LBDF    NT5
        LDN     RD
        SEP     R4
        DW      LINADR
        INC     RA
        INC     RA
        LDA     RA              ; a project's, not ticked: left out
        LBZ     NT2
        LDN     RA
        LBZ     NT4
NT2:    DEC     RA              ; RA back to L_PTR
        DEC     RA
        DEC     RA
        LDA     RA
        PHI     R8
        LDN     RA
        PLO     R8
NT3:    LDA     R8              ; the line, CR LF after it
        LBZ     NT35
        PLO     RB
        XRI     0DH
        LBZ     NT3
        GLO     RB
        XRI     0AH
        LBZ     NT35
        GLO     RB
        SEP     R4
        DW      PUTC
        LBR     NT3
NT35:   SEP     R4
        DW      CRLF
        LOAD    RD, NKEPT
        LDN     RD
        ADI     1
        STR     RD
NT4:    LOAD    RD, LI
        LDN     RD
        ADI     1
        STR     RD
        LBR     NT1
NT5:    LOAD    RD, NKEPT       ; room for this many ready ones: 50 - kept
        LDN     RD
        SDI     50
        LBDF    NT6
        LDI     0
NT6:    PLO     R7
        LOAD    RD, ROOM
        GLO     R7
        STR     RD
NT7:    LOAD    RD, ROOM        ; the soonest not yet chosen, while there is room
        LDN     RD
        LBZ     NT9
        SEP     R4
        DW      SOONEST
        LBDF    NT9
        SEP     R4
        DW      WCAND
        LOAD    RD, NOUT
        LDN     RD
        ADI     1
        STR     RD
        LOAD    RD, ROOM
        LDN     RD
        SMI     1
        STR     RD
        LBR     NT7
NT9:    LOAD    RD, NCAND       ; not chosen: left out
        LDN     RD
        STR     R2
        LOAD    RD, NOUT
        LDN     RD
        SD
        STR     R2
        LOAD    RD, NLEFT
        LDN     RD
        ADD
        STR     RD
        LOAD    RD, OMODE
        LDI     3
        STR     RD
        GLO     R9              ; RC = its bytes
        SMI     LOW(NBUF)
        PLO     RC
        GHI     R9
        SMBI    HIGH(NBUF)
        PHI     RC
        LOAD    RD, HADTODO     ; no TODO.TXT and nothing for it: none made
        LDN     RD
        LBNZ    NT91
        GLO     RC
        LBNZ    NT91
        GHI     RC
        LBZ     NT99
NT91:   LOAD    RD, OVF         ; too big for NBUF: TODO.TXT left as it was
        LDN     RD
        LBNZ    NTBIG
        SEP     R4              ; the same as it was: not written
        DW      SAMEOLD
        LBDF    NT99
        SEP     R4
        DW      TODONM          ; (it uses RC: the bytes worked out again after it)
        GLO     R9
        SMI     LOW(NBUF)
        PLO     RC
        GHI     R9
        SMBI    HIGH(NBUF)
        PHI     RC
        LOAD    RD, FN11
        LOAD    RA, NBUF
        SEP     R4
        DW      K_SAVER
        LBDF    WRFAIL
NT99:   SEP     R5
NTBIG:  SEP     R4
        DW      PIN
        DB      'TODO.TXT would be too long: left as it was.',0DH,0AH,0
        LBR     FAILST
; SOONEST: RA = the ready task not chosen that is due soonest (then chosen: C_FL + 80H); DF = 1: none left
SOONEST: LOAD   RD, SNBUF       ; NBUF's place (R9) kept; R9: the soonest so far (0: none yet)
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        LOAD    R9, 0
        LOAD    RA, CAND
        LOAD    RD, NCAND
        LDN     RD
        PLO     R7
SO1:    GLO     R7
        LBZ     SO8
        GLO     RA              ; chosen already?
        ADI     C_FL
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
        LDN     R8
        ANI     80H
        LBNZ    SO5
        GHI     R9              ; the first: it
        LBZ     SO4
        SEP     R4              ; sooner than R9's?
        DW      KEYCMPC
        LBDF    SO5
SO4:    GHI     RA
        PHI     R9
        GLO     RA
        PLO     R9
SO5:    GLO     RA
        ADI     C_SZ
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        DEC     R7
        LBR     SO1
SO8:    GHI     R9              ; RA = it, chosen
        PHI     RA
        GLO     R9
        PLO     RA
        LOAD    RD, SNBUF       ; R9 back
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        GHI     RA
        LBZ     SO9
        GLO     RA
        ADI     C_FL
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
        LDN     R8
        ORI     80H
        STR     R8
        ADI     0
        SEP     R5
SO9:    SMI     0               ; (D = 0: DF = 1)
        SEP     R5
; WCAND: the ready task at RA as a TODO line: "[ ] 2026-12-20 ! ELF21/2: Fit the board"
WCAND:  SEP     R4
        DW      PIN
        DB      '[ ] ',0
        GLO     RA
        ADI     C_FL
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
        LDN     R8
        ANI     F_DATE
        LBZ     WC1
        GHI     RA
        PHI     R8
        GLO     RA
        PLO     R8
        SEP     R4
        DW      PDATE3
        LDI     ' '
        SEP     R4
        DW      PUTC
WC1:    GLO     RA
        ADI     C_FL
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
        LDN     R8
        ANI     F_URG
        LBZ     WC2
        SEP     R4
        DW      PIN
        DB      '! ',0
WC2:    GLO     RA              ; CODE/n: (RC.0 counts what is left of TODO's 59)
        ADI     C_CODE
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
        LDI     TDMAX
        PLO     RC
        LDI     8
        PHI     RC
WC3:    LDA     R8
        XRI     ' '
        LBZ     WC4
        XRI     ' '
        SEP     R4
        DW      PUTC
        DEC     RC
        GHI     RC
        SMI     1
        PHI     RC
        LBNZ    WC3
WC4:    LDI     '/'
        SEP     R4
        DW      PUTC
        DEC     RC
        GLO     RA
        ADI     C_NUM
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
        LDN     R8
        SMI     10
        LBNF    WC5
        DEC     RC
WC5:    DEC     RC
        LDN     R8
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ': ',0
        DEC     RC
        DEC     RC
        GLO     RA              ; the text, what fits
        ADI     C_TXT
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
WC6:    GLO     RC
        LBZ     WC7
        LDA     R8
        LBZ     WC7
        SEP     R4
        DW      PUTC
        DEC     RC
        LBR     WC6
WC7:    LBR     CRLF
; SAMEOLD: DF = 1 if NBUF (to R9) is TODO.TXT as it was (TBUF, to its 0)
SAMEOLD: LOAD   RA, TBUF
        LOAD    RD, NBUF
SM1:    GHI     RD              ; NBUF's end: the same if TBUF's ends there too
        STR     R2
        GHI     R9
        XOR
        LBNZ    SM2
        GLO     RD
        STR     R2
        GLO     R9
        XOR
        LBNZ    SM2
        LDN     RA
        LBNZ    SM8
        SMI     0
        SEP     R5
SM2:    LDA     RA
        STR     R2
        LDA     RD
        XOR
        LBZ     SM1
SM8:    ADI     0               ; (D != 0 ... DF = 0)
        LDI     0
        SHR
        SEP     R5

; ==== shared with TODO (todo.asm) and LTPLAN (ltplan.asm): words and dates, printing, the clock, KWHDR
; SKIPWS: RF past spaces and Tabs
SKIPWS: LDN     RF
        XRI     ' '
        LBZ     SW1
        LDN     RF
        XRI     09H
        LBNZ    SW9
SW1:    INC     RF
        LBR     SKIPWS
SW9:    SEP     R5
; WORDEND: DF = 1 if RF is at a word's end (a 0, space, Tab, CR or LF)
WORDEND: LDN    RF
        LBZ     WE1
        XRI     ' '
        LBZ     WE1
        LDN     RF
        XRI     09H
        LBZ     WE1
        LDN     RF
        XRI     0DH
        LBZ     WE1
        LDN     RF
        XRI     0AH
        LBZ     WE1
        ADI     0
        LBNF    WE9             ; (DF = 0 for sure: D was not 0FFH + 1)
WE1:    SMI     0
WE9:    SEP     R5
; UPC: D in upper case
UPC:    STR     R2
        SMI     'a'
        LBNF    UPC9
        SMI     26
        LBDF    UPC9
        LDN     R2
        SMI     20H
        SEP     R5
UPC9:   LDN     R2
        SEP     R5
; DECNUM: RF -> digits -> RD (DF = 1: none). RA RC used.
DECNUM: LDI     0
        PHI     RD
        PLO     RD
        PLO     RC
DN1:    LDN     RF
        SMI     '0'
        LBNF    DN9
        SMI     10
        LBDF    DN9
        GLO     RD              ; RD * 10: RA = 2 RD, RD = 8 RD, + RA
        SHL
        PLO     RA
        GHI     RD
        SHLC
        PHI     RA
        GLO     RA
        SHL
        PLO     RD
        GHI     RA
        SHLC
        PHI     RD
        GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     RA
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RA
        STR     R2
        GHI     RD
        ADC
        PHI     RD
        LDA     RF              ; + the digit
        SMI     '0'
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RD
        ADCI    0
        PHI     RD
        INC     RC
        LBR     DN1
DN9:    GLO     RC
        LBNZ    DN8
        SMI     0               ; (D = 0: DF = 1)
        SEP     R5
DN8:    ADI     0               ; (D < 255: DF = 0)
        SEP     R5
; PARSEDT: a date at RF -> PY PM PD; RF past it. DF = 1: not a date (RF as it was). STRICT: YYYY-MM-DD only.
;   YYYY-MM-DD (YY-MM-DD; - / or . between), MM-DD (the next to come: this year, or next if it has gone),
;   T or TODAY, +n (n days after today). It must end a word.
PARSEDT: LOAD   RD, PSAV
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LDN     RF
        SEP     R4
        DW      UPC
        XRI     'T'
        LBZ     PDT
        LDN     RF
        XRI     '+'
        LBZ     PDPLUS
        SEP     R4              ; n1
        DW      DECNUM
        LBDF    PDBAD
        LOAD    RA, PN1
        GHI     RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        SEP     R4
        DW      ISSEP
        LBNF    PDBAD
        SEP     R4              ; n2
        DW      DECNUM
        LBDF    PDBAD
        GHI     RD
        LBNZ    PDBAD
        LOAD    RA, PN2
        GLO     RD
        STR     RA
        SEP     R4
        DW      ISSEP
        LBNF    PX2             ; MM-DD
        SEP     R4              ; n3: YYYY-MM-DD
        DW      DECNUM
        LBDF    PDBAD
        GHI     RD
        LBNZ    PDBAD
        LOAD    RA, PD
        GLO     RD
        STR     RA
        DEC     RA
        LOAD    RD, PN2
        LDN     RD
        STR     RA              ; PM
        LOAD    RD, PN1         ; the year: 0-99, or 2000-2099
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        GHI     RA
        LBNZ    PX1
        GLO     RA
        SMI     100
        LBNF    PX1A
PX1:    GLO     RA
        SMI     LOW(2000)
        PLO     RA
        GHI     RA
        SMBI    HIGH(2000)
        LBNZ    PDBAD
        GLO     RA
        SMI     100
        LBDF    PDBAD
PX1A:   LOAD    RD, PY
        GLO     RA
        STR     RD
        LBR     PDCHK
PX2:    SEP     R4              ; MM-DD
        DW      NOTSTR
        LBDF    PDBAD
        LOAD    RD, PN1
        LOAD    RA, PM
        LDA     RD
        LBNZ    PDBAD
        LDN     RD
        STR     RA
        LOAD    RD, PN2
        LDN     RD
        INC     RA
        STR     RA
        LOAD    RD, TY
        LDN     RD
        DEC     RA
        DEC     RA
        STR     RA              ; PY = this year
        SEP     R4
        DW      VALID
        LBDF    PDBAD
        LOAD    RD, TY          ; gone already: next year
        LOAD    RA, PY
        LDA     RA
        STR     R2
        LDA     RD
        SD
        LBNZ    PX3
        LDA     RA
        STR     R2
        LDA     RD
        SD
        LBNZ    PX3
        LDA     RA
        STR     R2
        LDA     RD
        SD
        LBZ     PDOK
PX3:    LBDF    PDOK            ; (PY.. - today, DF = 1: not before)
        LOAD    RA, PY
        LDN     RA
        ADI     1
        STR     RA
        LBR     PDCHK
PDT:    SEP     R4              ; T or TODAY
        DW      NOTSTR
        LBDF    PDBAD
        INC     RF
        SEP     R4
        DW      WORDEND
        LBDF    PDT2
        LOAD    RA, SODAY
PDT1:   LDN     RA
        LBZ     PDT2
        LDA     RF
        SEP     R4
        DW      UPC
        STR     R2
        LDA     RA
        XOR
        LBNZ    PDBAD
        LBR     PDT1
PDT2:   SEP     R4
        DW      TODAY
        LBR     PDCHK
PDPLUS: SEP     R4              ; +n
        DW      NOTSTR
        LBDF    PDBAD
        INC     RF
        SEP     R4
        DW      DECNUM
        LBDF    PDBAD
        SEP     R4
        DW      TODAY
        SEP     R4
        DW      ADDDAYS
        LBDF    PDBAD
        LBR     PDCHK
; ADDDAYS: PY PM PD moved on RD days (RA used); DF = 1: past 2099
ADDDAYS:
PDP1:   GLO     RD              ; a day on, n times
        LBNZ    PDP2
        GHI     RD
        LBNZ    PDP2
        ADI     0               ; (D = 0: DF = 0)
        SEP     R5
PDP2:   DEC     RD
        LOAD    RA, PD
        LDN     RA
        ADI     1
        STR     RA
        SEP     R4
        DW      MLEN
        STR     R2
        LOAD    RA, PD
        LDN     RA
        SD                      ; the month's days - PD
        LBDF    PDP1
        LDI     1
        STR     RA
        DEC     RA
        LDN     RA
        ADI     1
        STR     RA
        XRI     13
        LBNZ    PDP1
        LDI     1
        STR     RA
        DEC     RA
        LDN     RA
        ADI     1
        STR     RA
        XRI     100
        LBNZ    PDP1
        LDI     1               ; past 2099
        SHR
        SEP     R5
PDCHK:  SEP     R4              ; a real day, and the word ends
        DW      VALID
        LBDF    PDBAD
PDOK:   SEP     R4
        DW      WORDEND
        LBNF    PDBAD
        ADI     0
        SEP     R5
PDBAD:  LOAD    RD, PSAV
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LDI     1
        SHR
        SEP     R5
SODAY:  DB      'ODAY',0
; NOTSTR: DF = 1 if STRICT, or there is no clock (only YYYY-MM-DD then)
NOTSTR: LOAD    RD, STRICT
        LDN     RD
        LBNZ    NS1
        LOAD    RD, HAVET
        LDN     RD
        LBZ     NS1
        ADI     0               ; (D = 1: DF = 0)
        SEP     R5
NS1:    LDI     1
        SHR
        SEP     R5
; ISSEP: RF at - / or . : DF = 1, RF past it
ISSEP:  LDN     RF
        XRI     '-'
        LBZ     IS1
        LDN     RF
        XRI     '/'
        LBZ     IS1
        LDN     RF
        XRI     '.'
        LBZ     IS1
        ADI     0
        LBNF    IS9
IS1:    INC     RF
        SMI     0
IS9:    SEP     R5
; TODAY: PY PM PD = today
TODAY:  LOAD    RA, TY
        LOAD    RC, PY
        LDA     RA
        STR     RC
        INC     RC
        LDA     RA
        STR     RC
        INC     RC
        LDN     RA
        STR     RC
        SEP     R5
; VALID: PM 1-12, PD 1 to the month's days; DF = 1: not
VALID:  LOAD    RA, PM
        LDN     RA
        LBZ     VA8
        SMI     13
        LBDF    VA8
        LOAD    RA, PD
        LDN     RA
        LBZ     VA8
        SEP     R4
        DW      MLEN
        STR     R2
        LOAD    RA, PD
        LDN     RA
        SD                      ; days - PD: DF = 0 if PD is past them
        LBNF    VA8
        ADI     0
        SEP     R5
VA8:    LDI     1
        SHR
        SEP     R5
; MLEN: D = the days in month PM of year PY (RA used)
MLEN:   LOAD    RA, PM
        LDN     RA
        XRI     2
        LBNZ    ML1
        LOAD    RA, PY
        LDN     RA
        ANI     3
        LBNZ    ML1
        LDI     29
        SEP     R5
ML1:    LOAD    RA, PM
        LDN     RA
        ADI     LOW(DIM - 1)
        PLO     RA
        LDI     HIGH(DIM - 1)
        ADCI    0
        PHI     RA
        LDN     RA
        SEP     R5


; ==== printing: to the output (OMODE 0), the screen (1, 3), a buffer at R9 (2)
PUTC:   PLO     RF
        LOAD    RD, OMODE
        LDN     RD
        LBZ     PC0
        SMI     1
        LBZ     PC1
        SMI     1
        LBZ     PC2
        GLO     RF
        LBR     K_TTY
PC0:    GLO     RF
        LBR     K_OUT
PC1:    GLO     RF
        LBR     K_TTY
PC2:    GHI     R9              ; (NBUF full: not put, OVF = 1)
        XRI     HIGH(PBTOP)
        LBZ     PC3
        GLO     RF
        STR     R9
        INC     R9
        SEP     R5
PC3:    LOAD    RD, OVF
        LDI     1
        STR     RD
        SEP     R5
; PIN: the text after the call. TSTR: the text at R8. CRLF. EOL: to the line's end. (PUTC: RD RF used)
PIN:    SEP     R4
        DW      STUPE
PIN1:   LDA     R6
        LBZ     PI9
        SEP     R4
        DW      PUTC
        LBR     PIN1
PI9:    SEP     R5
TSTR:   LDA     R8
        LBZ     PI9
        SEP     R4
        DW      PUTC
        LBR     TSTR
CRLF:   SEP     R4
        DW      PIN
        DB      0DH,0AH,0
        SEP     R5
EOL:    SEP     R4
        DW      PIN
        DB      1BH,'[K',0
        SEP     R5
; GOTO: the cursor to row D, column 1
GOTO:   STXD
        SEP     R4
        DW      PIN
        DB      1BH,'[',0
        IRX
        LDX
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ';1H',0
        SEP     R5
; PN: D (0-99) in decimal. PN3: in three columns. Q2D: two digits. (RB used)
PN3:    STXD
        SEP     R4
        DW      PIN
        DB      ' ',0
        IRX
        LDX
        STXD
        SMI     10
        LBDF    PN31
        SEP     R4
        DW      PIN
        DB      ' ',0
PN31:   IRX
        LDX
PN:     PLO     RB
        SMI     10
        LBDF    PN1A
        GLO     RB
        ADI     '0'
        LBR     PUTC
PN1A:   GLO     RB
Q2D:    PLO     RB
        LDI     '0'
        PHI     RB
Q2A:    GLO     RB
        SMI     10
        LBNF    Q2B
        PLO     RB
        GHI     RB
        ADI     1
        PHI     RB
        LBR     Q2A
Q2B:    GHI     RB
        SEP     R4
        DW      PUTC
        GLO     RB
        ADI     '0'
        LBR     PUTC
; PDATE3: the date at R8 (YY MM DD) as 20YY-MM-DD
PDATE3: SEP     R4
        DW      PIN
        DB      '20',0
        LDA     R8
        SEP     R4
        DW      Q2D
        SEP     R4
        DW      PIN
        DB      '-',0
        LDA     R8
        SEP     R4
        DW      Q2D
        SEP     R4
        DW      PIN
        DB      '-',0
        LDN     R8
        LBR     Q2D
; ---- the clock
RTCGET: LDI     8BH             ; register B: $FF = no clock
        SEP     R4
        DW      KS_RTCRD
        PLO     RB              ; RB.0 = B (KS_RTCBIN reads it there)
        XRI     0FFH
        LBNZ    RG1
        LDI     1
        SHR
        SEP     R5
RG1:    LDI     4               ; up to 4 tries: a reading the seconds did not change under
        PLO     R9
RG2:    LDI     0               ; wait while it updates (register A's bit 7)
        PLO     RA
RG3:    LDI     8AH
        SEP     R4
        DW      KS_RTCRD
        ANI     80H
        LBZ     RG4
        DEC     RA
        GLO     RA
        LBNZ    RG3
RG4:    LOAD    RF, RTCTAB      ; the registers, in SEC MIN HOUR DAY MON YY's order
        LOAD    RD, SEC
        LDI     6
        PLO     RC
RG5:    LDA     RF
        SEP     R4
        DW      KS_RTCRD
        PLO     RE
        GLO     RC              ; (the hour: 12-hour's PM bit kept apart)
        XRI     4
        LBNZ    RG6
        GLO     RE
        ANI     80H
        PHI     R9              ; R9.1 = PM
        GLO     RE
        ANI     7FH
        PLO     RE
RG6:    GLO     RE
        SEP     R4
        DW      KS_RTCBIN
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    RG5
        LDI     80H             ; the seconds again: the same?
        SEP     R4
        DW      KS_RTCRD
        SEP     R4
        DW      KS_RTCBIN
        STR     R2
        LOAD    RD, SEC
        LDN     RD
        XOR
        LBZ     RG7
        DEC     R9
        GLO     R9
        LBNZ    RG2
RG7:    GLO     RB              ; 12-hour: 12 -> 0, then PM + 12
        ANI     02H
        LBNZ    RG8
        LOAD    RD, HOUR
        LDN     RD
        XRI     12
        LBNZ    RG7A
        STR     RD
RG7A:   GHI     R9
        LBZ     RG8
        LDN     RD
        ADI     12
        STR     RD
RG8:    GLO     RB              ; the year: binary - 28 (from 1972 to from 2000)
        ANI     04H
        LBZ     RG9
        LOAD    RD, YY
        LDN     RD
        SMI     28
        STR     RD
RG9:    LDI     0
        SHR
        SEP     R5
RTCTAB: DB      80H, 82H, 84H, 87H, 88H, 89H

WDNAME: DB      'Sunday',0,'Monday',0,'Tuesday',0,'Wednesday',0,'Thursday',0,'Friday',0,'Saturday',0

; WDAY: (6 + Y + (Y + 3) / 4 + CUM7[month] + day - 1 + (a leap year, after February)) mod 7; Y = years
;       since 2000 (every 4th from 2000 a leap year, to 2099). 365 = 1 mod 7, so each year moves it on 1.
WDAY:   LOAD    RD, YY
        LDN     RD
        PLO     RC              ; RC.0 = Y
        ADI     3
        SHR
        SHR
        STR     R2
        GLO     RC
        ADD
        ADI     6 - 1
        PLO     RA              ; RA.0 = 6 + Y + (Y + 3) / 4 - 1
        LOAD    RD, MON
        LDN     RD
        PLO     RB              ; RB.0 = the month
        ADI     LOW(CUM7 - 1)
        PLO     RF
        LDI     HIGH(CUM7 - 1)
        ADCI    0
        PHI     RF
        LDN     RF
        STR     R2
        GLO     RA
        ADD
        PLO     RA
        LOAD    RD, DAY
        LDN     RD
        STR     R2
        GLO     RA
        ADD
        PLO     RA
        GLO     RC              ; a leap year (Y mod 4 = 0), March on: + 1
        ANI     03H
        LBNZ    WD1
        GLO     RB
        SMI     3
        LBNF    WD1
        INC     RA
WD1:    GLO     RA              ; mod 7
WD2:    SMI     7
        LBDF    WD2
        ADI     7
        SEP     R5
CUM7:   DB      0, 3, 3, 6, 1, 4, 6, 2, 5, 0, 3, 5      ; the days before each month, mod 7
DIM:    DB      31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31

; KWHDR: a word from the table at R8 (any case; a whole word, or one ending in ':') at RF -> D = its number,
;        RF past it; D = 0: none
KWHDR:  LDI     1
        PLO     R7
KH1:    LDN     R8
        LBZ     KH9
        GHI     RF
        PHI     R9
        GLO     RF
        PLO     R9
KH2:    LDN     R8
        LBZ     KH5
        LDA     R9
        SEP     R4
        DW      UPC
        STR     R2
        LDA     R8
        XOR
        LBZ     KH2
KH3:    LDA     R8
        LBNZ    KH3
        INC     R7
        LBR     KH1
KH5:    INC     R8              ; all of it: ends with ':', or the word ends there?
        DEC     R9
        LDA     R9
        XRI     ':'
        LBZ     KH6
        LDN     R9
        LBZ     KH6
        XRI     ' '
        LBZ     KH6
        LDN     R9
        XRI     0DH
        LBZ     KH6
        LDN     R9
        XRI     0AH
        LBZ     KH6
        INC     R7
        LBR     KH1
KH6:    GHI     R9
        PHI     RF
        GLO     R9
        PLO     RF
        GLO     R7
        SEP     R5
KH9:    LDI     0
        SEP     R5
HDRKW:  DB      'PROJECT:',0,'STATUS:',0,'ENDS:',0,'NOTE:',0,0
STKW:   DB      'PLANNED',0,'ACTIVE',0,'ON HOLD',0,'HOLD',0,'DONE',0,0
STMAP:  DB      0, 1, 2, 2, 3
PEND:
; ---- the variables (0 at the start; not in the file)
VARS:
SEC:    DS      1               ; RTCGET's: SEC MIN HOUR DAY MON YY, in this order
MIN:    DS      1
HOUR:   DS      1
DAY:    DS      1
MON:    DS      1
YY:     DS      1
TY:     DS      1               ; today: TY TM TD, in this order
TM:     DS      1
TD:     DS      1
HAVET:  DS      1
PY:     DS      1               ; PARSEDT's: PY PM PD, in this order
PM:     DS      1
PD:     DS      1
PN1:    DS      2
PN2:    DS      1
PSAV:   DS      2
STRICT: DS      1
OMODE:  DS      1
OVF:    DS      1
SVRF:   DS      2
QUIET:  DS      1               ; -q
AGAIN:  DS      1               ; -o
HADTODO: DS     1               ; 1: there was a TODO.TXT
NTL:    DS      1               ; TODO's lines
NPRJ:   DS      1               ; projects
PI:     DS      1               ; the project being done
LI:     DS      1               ; a TODO line
TI:     DS      1               ; a task
NT:     DS      1               ; the project's tasks
NCAND:  DS      1               ; the ready tasks
NKEPT:  DS      1               ; TODO's lines kept
NOUT:   DS      1               ; ready tasks written
NLEFT:  DS      1               ; ready tasks that did not fit
NTICK:  DS      1               ; tasks done from TODO
ROOM:   DS      1
PCHG:   DS      1               ; 1: the project changed
PSTAT:  DS      1               ; its status
PLDIR:  DS      2
FN11:   DS      11
PEND2:  DS      2               ; the end (its 0) of what LOADIT read, or of PBUF after INSERT
TCUR:   DS      2
SNBUF:  DS      2
IPOS:   DS      2               ; INSERT's place, then how many (in this order)
ICNT:   DS      1
DBUF2:  DS      12
MARK:   DS      100
        ORG     4500H           ; (a page of its own: 16 bytes a task, none across a page; it ends at TBUF)
TASKS:  DS      KMAX * TK_SZ
VEND:
        END
