; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltplan.asm - LTPLAN.PRG: a project planner (plan: PLANS/LTPLAN-planner.md). Phase 1: one project.
;
;   LTPLAN NAME            the project on the screen: arrows move, Space moves a task on (to do, doing, done),
;                          W waiting, A add, E edit, N note, T due date, S start date, U urgent, M milestone, P the tasks
;                          it comes after, D / Del remove, H the project's title, status, end and note, Esc saves
;   LTPLAN -n NAME [title] a new project, /PLANS/NAME.PLN (/PLANS made the first time)
;   LTPLAN -l NAME         its tasks, to the output (LTPLAN -l ELF21 > E.TXT works)
;   LTPLAN -d NAME n       task n done
;
; A project is a plain text file, /PLANS/NAME.PLN (NAME: up to 8 letters or digits):
;
;   PROJECT: Elf21 board
;   STATUS: active
;   ENDS: 2027-03-01
;   NOTE: the one-board 5 MHz 1802
;   1 [x] 2026-12-05 =2026-12-03 ! Order the RA8875
;   2 [~] 2026-12-20 <1 Fit the board
;   3 [ ] 2027-01-10 <2 >2026-12-21 Write the BIOS
;   5 [ ] 2027-01-15 <2,3 * Design review
;
; A task: its number (1-99, never changed: "<2,3" - it comes after tasks 2 and 3 - keeps meaning the same), its
; status ([ ] to do, [~] doing, [?] waiting, [x] done), the due date, then <the tasks it comes after, >its start
; date, =the day it was done, ! urgent, * a milestone, in any order, then the text (47 characters at most).
; A task's note: a line "@2 its text" (N: 60 characters at most) - one of the lines kept (older LTPLANs keep it too).
; STATUS: planned, active, on hold or done. Other lines are kept as they are (512 bytes of them), after NOTE.
; The screen shows the tasks in TODO's order: not done before done, urgent first, then by due date.
;
; At most 40 tasks. Memory: the code and variables from $3000; the file read or written FBUF-$61FF; the tasks
; $6200-$6BFF (40 x 64 bytes); the key ring $7700, a line typed $7780, more variables $7800-$7BFF (free to
; programs). The terminal, dates and the line editor are TODO's (todo.asm). verify_ltplan.py runs it on the
; simulated Elf2K.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

RECSZ   EQU     64              ; a task:
T_NUM   EQU     0               ;  its number
T_ST    EQU     1               ;  its status: 0 to do, 1 doing, 2 waiting, 3 done
T_FL    EQU     2               ;  flags (below)
T_DUE   EQU     3               ;  due YY MM DD
T_BEG   EQU     6               ;  start YY MM DD
T_DON   EQU     9               ;  done YY MM DD
T_DEP   EQU     12              ;  the tasks it comes after: 4 numbers (0: none)
T_TXT   EQU     16              ;  the text, TMAX characters and a 0
F_DATE  EQU     1               ; the flags
F_URG   EQU     2
F_MILE  EQU     4
F_BEG   EQU     8
F_DON   EQU     10H
S_DONE  EQU     3
NMAX    EQU     40              ; tasks at most
TMAX    EQU     47              ; a task's text
TITMAX  EQU     30              ; the project's title
NOTMAX  EQU     60              ; its note
EXMAX   EQU     512             ; the lines kept as they are
NROWS   EQU     19              ; the tasks' rows on the screen
LROW    EQU     3               ; ... the first
MROW    EQU     22              ; the row for messages and questions on a project's screen (MSGROW: 23 on the overview,
                                ;  whose 20 projects reach row 22), above the keys' two rows
KUP     EQU     80H             ; RKEY's codes for the arrows
KDOWN   EQU     81H
KRIGHT  EQU     82H
KLEFT   EQU     83H
FBTOP   EQU     6200H           ; the file's room ends here (page-aligned: PUTC checks the high byte)
RECS    EQU     6200H           ; the tasks (task n at RECS + n * 64; 40: to $6BFF)
OVTOP   EQU     6600H           ; with no project open: LTPLAN0.OVL from OVLA up to here, its table from here
RING    EQU     7700H           ; the key ring (128 bytes, page-aligned)
LBUF    EQU     7780H           ; a line typed (up to NOTMAX + 1)
HIGHV   EQU     7800H           ; (free to programs) more variables, 0 at the start:
ORD     EQU     7800H           ;  the tasks in the screen's order: their places in RECS (NMAX)
LNAME   EQU     7880H           ;  the project's file: /PLANS/NAME.PLN
TITLE   EQU     78A0H           ;  its title (TITMAX + 1)
NOTE    EQU     78C0H           ;  its note (NOTMAX + 1)
MARK    EQU     7900H           ;  a byte for each task number (0-99): the loop check
DBUF    EQU     7970H           ;  "<1,2,3,4"
PNAME   EQU     7980H           ;  NAME (8 + 1)
EXTRA   EQU     7A00H           ;  the lines kept as they are (EXMAX)
HIGHE   EQU     7C00H

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:0.1',0
START:  SEP     R4              ; the output held back until there is some (hold.inc)
        DW      HOLDO
        LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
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
        BNZ     ST0
        GHI     RC
        BNZ     ST0
        LOAD    RD, HIGHV       ; and those at $7800
ST01:   LDI     0
        STR     RD
        INC     RD
        GHI     RD
        XRI     HIGH(HIGHE)
        BNZ     ST01
        LOAD    RD, K_STAT
        LDI     0
        STR     RD
        LOAD    RD, OMODE       ; messages to the screen
        LDI     3
        STR     RD
        LOAD    RD, PST         ; a new project is active
        LDI     1
        STR     RD
        LOAD    RD, SVRF        ; RF (the arguments) kept over RTCGET
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R4              ; today, if there is a clock
        DW      RTCGET
        BDF     ST3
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
; ---- the words typed
AR1:    SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     AR9
        XRI     '-'
        BNZ     AWORD
        INC     RF
        LDA     RF
        SEP     R4
        DW      UPC
        PLO     RB
        LDN     RF              ; one letter, then a space or the end
        BZ      AR2
        XRI     ' '
        LBNZ    USAGE
AR2:    LOAD    RD, MODE        ; one of -l -d -n
        LDN     RD
        LBNZ    USAGE
        GLO     RB
        XRI     'L'
        BNZ     AR3
        LDI     1
        BR      AR5
AR3:    GLO     RB
        XRI     'D'
        BNZ     AR4
        LDI     2
        BR      AR5
AR4:    LOAD    RA, P2OPTS      ; -r -a -t: MODE 5 6 7 (LTPLAN2.OVL)
        LDI     5
        PLO     RC
AR41:   LDA     RA
        BZ      AR42
        STR     R2
        GLO     RB
        XOR
        BZ      AR43
        INC     RC
        BR      AR41
AR43:   GLO     RC
        BR      AR5
AR42:   GLO     RB
        XRI     'C'
        BNZ     AR45
        LDI     4
        BR      AR5
AR45:   GLO     RB
        XRI     'S'
        LBZ     SYNCNOW
        GLO     RB
        XRI     'N'
        LBNZ    USAGE
        LDI     3
AR5:    STR     RD
        BR      AR1
AWORD:  LOAD    RD, PNAME       ; a word: the name first
        LDN     RD
        LBNZ    AW5
        LDI     8
        PLO     RC
AW1:    LDN     RF              ; letters and digits, upper case, 8 at most
        BZ      AW3
        XRI     ' '
        BZ      AW3
        GLO     RC
        LBZ     BADNM
        LDA     RF
        SEP     R4
        DW      UPC
        STR     RD
        INC     RD
        DEC     RC
        SMI     '0'
        LBNF    BADNM
        SMI     10
        BNF     AW1
        SMI     'A' - '0' - 10
        LBNF    BADNM
        SMI     26
        LBDF    BADNM
        BR      AW1
AW3:    LDI     0
        STR     RD
        LBR     AR1
AW5:    LOAD    RD, MODE        ; then: -d's number, or -n's title (the rest of the line); -t: LTPLAN2.OVL reads it
        LDN     RD
        SMI     7               ; (and 8, -m: a project's new name, for E on the overview)
        BDF     AR9
        LDN     RD
        XRI     2
        BNZ     AW7
        LOAD    RD, HAVEN
        LDN     RD
        LBNZ    USAGE
        LDI     1
        STR     RD
        SEP     R4
        DW      DECNUM
        LBDF    USAGE
        LOAD    RA, ARGN
        GHI     RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        SEP     R4
        DW      WORDEND
        LBNF    USAGE
        LBR     AR1
AW7:    LDN     RD
        XRI     3
        LBNZ    USAGE
        LOAD    R8, TITLE
        LDI     TITMAX
        PLO     R7
        SEP     R4
        DW      COPYS
; ---- what to do
AR9:    LOAD    RD, PNAME       ; no name: the overview (LTPLAN alone, or -l: LTPLAN0.OVL)
        LDN     RD
        BNZ     AR90
        LOAD    RD, MODE
        LDN     RD
        SMI     2
        LBDF    USAGE
        SEP     R4              ; "Starting up..." (startup.inc)
        DW      STUP
        LBR     OVERVIEW
AR90:   LOAD    RD, MODE
        LDN     RD
        XRI     2
        BNZ     AR91
        LOAD    RD, HAVEN
        LDN     RD
        LBZ     USAGE
AR91:   SEP     R4
        DW      MKLNAME
        LOAD    RD, MODE        ; -t: OLD not in /PLANS - in /PLANS/DONE?
        LDN     RD
        XRI     7
        BNZ     AR915
        LOAD    RF, LNAME
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        BDF     AR912
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        BNF     AR915
AR912:  LOAD    RA, SPLDONE
        LOAD    RD, LNAME
AR913:  LDA     RA
        STR     RD
        INC     RD
        BNZ     AR913
        DEC     RD
        SEP     R4
        DW      MKLN2
AR915:  LOAD    RD, MODE
        LDN     RD
        XRI     3
        LBZ     NEWP
        SEP     R4
        DW      OPENP
        LOAD    RD, MODE
        LDN     RD
        LBZ     SCREEN
        XRI     1
        LBZ     LISTP
        LDN     RD
        XRI     2
        LBZ     DONEP
        LDN     RD
        XRI     4
        LBNZ    P2RUN
        LDI     1               ; -c: the timeline as text (LTPLAN1.OVL)
        SEP     R4
        DW      OVLOAD
        LBR     OVLA + 6
P2RUN:  LDI     2               ; -r -a -t: LTPLAN2.OVL
        SEP     R4
        DW      OVLOAD
        LBR     OVLA + 3
P2OPTS: DB      'RATM',0
; MKLNAME: LNAME = /PLANS/NAME.PLN (NAME: PNAME)
MKLNAME: LOAD   RA, SPLANS
        LOAD    RD, LNAME
AR92:   LDA     RA
        STR     RD
        INC     RD
        BNZ     AR92
        DEC     RD
MKLN2:  LOAD    RA, PNAME       ; (MKLN2: NAME.PLN after what RD ends)
AR93:   LDA     RA
        STR     RD
        INC     RD
        BNZ     AR93
        DEC     RD
        LOAD    RA, SPLN
AR94:   LDA     RA
        STR     RD
        INC     RD
        BNZ     AR94
        SEP     R5
; ==== the overview's ways in and out (LTPLAN0.OVL loaded into FBUF's room; it jumps to these with PNAME set)
; SYNCNOW: LTPLAN -s - LTPSYNC. SYNCGO: Y on the overview - LTPSYNC, then the overview again. LEAVE: out of LTPLAN -
;   through LTPSYNC (quietly) if a project was saved (SYNCME)
SYNCNOW: LOAD   RA, SSYNC
        BR      XCMD
SYNCGO: LOAD    RA, SSYNCO
        BR      XCMD
LEAVE:  LOAD    RD, SYNCME
        LDN     RD
        LBZ     K_MAIN
        LOAD    RA, SSYNCQ
XCMD:   LOAD    RD, 7000H       ; (LINE: the command line K_EXEC runs)
XC1:    LDA     RA
        STR     RD
        INC     RD
        BNZ     XC1
        LBR     K_EXEC
SSYNC:  DB      'LTPSYNC',0
SSYNCO: DB      'LTPSYNC -o',0
SSYNCQ: DB      'LTPSYNC -q',0
; OVERVIEW: LTPLAN0.OVL loaded and started (MODE 0: the screen, 1: -l)
OVERVIEW: LDI   0
        SEP     R4
        DW      OVLOAD
        LOAD    RD, MODE        ; (-l: MODE 1; R / A on the overview leave 5 / 6)
        LDN     RD
        XRI     1
        LBZ     OVLA + 6
        LBR     OVLA + 3
; OPENGO: the project PNAME on the screen; Esc goes back to the overview
OPENGO: SEP     R4
        DW      MKLNAME
        SEP     R4
        DW      OPENP
        LOAD    RD, FROMOV
        LDI     1
        STR     RD
        LBR     SCREEN
; NEWGO: a new project PNAME (TITLE set), then on the screen
NEWGO:  SEP     R4
        DW      PRESET
        SEP     R4
        DW      MKLNAME
        LOAD    RD, FROMOV
        LDI     1
        STR     RD
        LBR     NEWP
; STATGO: the project PNAME's status = NEWST and its title = LBUF (empty: as it was), saved; then the command line in
;         MARK (empty: the overview again)
STATGO: SEP     R4
        DW      MKLNAME
        SEP     R4
        DW      OPENP
        LOAD    RD, NEWST
        LDN     RD
        PLO     RC
        LOAD    RD, PST
        GLO     RC
        STR     RD
        LOAD    RF, LBUF
        LDN     RF
        LBZ     SG1
        LOAD    R8, TITLE
        LDI     TITMAX
        PLO     R7
        SEP     R4
        DW      COPYS
SG1:    SEP     R4
        DW      SAVEOK
        LOAD    RA, MARK
        LDN     RA
        LBNZ    XCMD
        LBR     OVERVIEW
; P2GO: R / A on the overview - MODE D (5 report, 6 archive) for the project PNAME, then the overview again
P2GO:   PLO     R7
        LOAD    RD, MODE
        GLO     R7
        STR     RD
        LOAD    RD, FROMOV
        LDI     1
        STR     RD
        SEP     R4
        DW      MKLNAME
        SEP     R4
        DW      OPENP
        LBR     P2RUN
; ARCDONE: LTPLAN2.OVL's archive, finished: saved in /PLANS/DONE (MYDIR), then the old one (OLDDIR) removed
ARCDONE: SEP    R4
        DW      SAVEOK
        LOAD    RD, OLDDIR      ; WDIR = /PLANS, PAT = its name: found, its entry removed
        LOAD    RA, KS_WDIR
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
        LOAD    RA, FN11
        LOAD    RD, KS_PAT
        LDI     11
        PLO     RC
AD1:    LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     AD1
        SEP     R4
        DW      KS_DOPEN
        SEP     R4
        DW      KS_DNEXT
        BDF     AD2
        SEP     R4
        DW      KS_DELENT
        LBDF    KS_CARDF
AD2:    LOAD    RD, FROMOV
        LDN     RD
        LBNZ    OVERVIEW
        SEP     R4
        DW      PIN
        DB      'Archived: ',0
        LOAD    R8, LNAME
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      CRLF
        LBR     LEAVE
; OVLOAD: LTPLAN<D>.OVL (in /BIN or its folders, else the root) -> OVLA, checked: this LTPLAN's (PEND), part D.
;         Where each part is (its cluster and size) is kept once found: found again in a moment, not looked for.
OVLOAD: PLO     R7              ; (LOAD would lose D)
        LOAD    RD, OVPART
        GLO     R7
        STR     RD
        ADI     '0'
        PLO     R7
        LOAD    RD, OVFN + 6
        GLO     R7
        STR     RD
        SEP     R4              ; RA = its place's 6 bytes (OVDC + 6 x part), and found before?
        DW      OVPLACE
        LDN     RA
        BZ      OV0
        LOAD    RD, KS_DCLUS    ; (KS_DCLUS, then KS_DSIZE)
        INC     RA
        LDI     6
        PLO     RC
OVC1:   LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     OVC1
        BR      OV1
OV0:    LOAD    RD, OVFN        ; /LIB, else /BIN and its folders
        SEP     R4
        DW      LIBFN
        BNF     OV05
        LOAD    RD, KS_WDIR     ; the root
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, OVFN
        SEP     R4
        DW      KS_FINDN
        LBDF    OVBAD
OV05:   SEP     R4              ; kept
        DW      OVPLACE
        LDI     1
        STR     RA
        INC     RA
        LOAD    RD, KS_DCLUS
        LDI     6
        PLO     RC
OVC2:   LDA     RD
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     OVC2
OV1:    SEP     R4
        DW      KS_FOPEN
        LOAD    RD, OVPTR
        LDI     HIGH(OVLA)
        STR     RD
        INC     RD
        LDI     LOW(OVLA)
        STR     RD
OV2:    SEP     R4
        DW      KS_FREAD
        LBDF    OV5
        LOAD    RD, OVPTR
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        LOAD    RF, KS_DATBUF
OV3:    GLO     RC
        LBNZ    OV4
        GHI     RC
        LBZ     OV35
OV4:    GHI     R8              ; (never past OVTOP)
        XRI     HIGH(OVTOP)
        LBZ     OVBAD
        LDA     RF
        STR     R8
        INC     R8
        DEC     RC
        LBR     OV3
OV35:   LOAD    RD, OVPTR
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        LBR     OV2
OV5:    LOAD    RD, OVLA        ; this LTPLAN's part 0?
        LDA     RD
        XRI     HIGH(PEND)
        LBNZ    OVBAD
        LDA     RD
        XRI     LOW(PEND)
        BNZ     OVBAD
        LDN     RD
        STR     R2
        LOAD    RD, OVPART
        LDN     RD
        XOR
        BNZ     OVBAD
        SEP     R5
OVPLACE: LOAD   RD, OVPART      ; RA = OVDC + 7 x part (a byte: found, then 6)
        LDN     RD
        PLO     RC
        SHL
        SHL
        SHL
        STR     R2
        GLO     RC
        SD
        ADI     LOW(OVDC)
        PLO     RA
        LDI     HIGH(OVDC)
        ADCI    0
        PHI     RA
        SEP     R5
OVBAD:  SEP     R4
        DW      PIN
        DB      1BH,'[?25h','LTPLAN',39,'s parts (LTPLAN0-3.OVL) are missing, or not this LTPLAN',39,'s.',0DH,0AH,0
        LBR     FAILST
OVFN:   DB      'LTPLAN0 OVL'
; PRESET: a project's state set back (before another is read or made): no tasks, no end, no note, active
PRESET: LOAD    RD, PSTART
        LDI     PSEND - PSTART
        PLO     RC
PR0:    LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     PR0
        LOAD    RD, PST
        LDI     1
        STR     RD
        LOAD    RD, NOTE
        LDI     0
        STR     RD
        SEP     R5
        INCL    "binfn.inc"
        INCL    "libfn.inc"
; ==== -d NAME n (MODE 2)
DONEP:  LOAD    RD, ARGN
        LDA     RD
        LBNZ    NOTASK
        LDN     RD
        SEP     R4
        DW      FINDNUM
        LBDF    NOTASK
        SEP     R4
        DW      SETTGT
        LDN     RA              ; (T_NUM: RA + 1 is the status)
        INC     RA
        LDN     RA
        DEC     RA
        XRI     S_DONE
        BNZ     DP1
        SEP     R4
        DW      PIN
        DB      'Done already: ',0
        BR      DP2
DP1:    LDI     S_DONE
        SEP     R4
        DW      SETST
        SEP     R4
        DW      SAVEOK
        SEP     R4
        DW      PIN
        DB      'Done: ',0
DP2:    SEP     R4
        DW      TGTRA
        GLO     RA
        ADI     T_TXT
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      CRLF
        LBR     LEAVE
; ==== -n NAME [title] (MODE 3)
NEWP:   LOAD    RF, SPLDIR      ; /PLANS: there, or made
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        LBDF    BADNM
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        BNF     NP2
        LOAD    RA, FN11        ; not there: made (mkfold.inc's MK1, as MKDIR)
        LOAD    RD, KS_FNAME
        LDI     11
        PLO     RC
NP1:    LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     NP1
        SEP     R4
        DW      MK1
        BR      NP3
NP2:    LOAD    RD, KS_DATTR    ; there: a folder?
        LDN     RD
        ANI     10H
        LBZ     BADNM
NP3:    LOAD    RF, LNAME       ; the project: not there yet
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        LBDF    BADNM
        SEP     R4
        DW      KEEPDIR
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBDF    NP4
        LBR     SAMEPJ
NP4:    LOAD    RD, TITLE       ; no title: the name
        LDN     RD
        BNZ     NP6
        LOAD    RA, PNAME
NP5:    LDA     RA
        STR     RD
        INC     RD
        BNZ     NP5
NP6:    SEP     R4
        DW      SAVEOK
        LOAD    RD, FROMOV      ; from the overview: on the screen, to add its tasks
        LDN     RD
        LBNZ    SCREEN
        SEP     R4
        DW      PIN
        DB      'Made ',0
        LOAD    R8, LNAME
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      ': LTPLAN ',0
        LOAD    R8, PNAME
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      ' to add its tasks.',0DH,0AH,0
        LBR     K_MAIN
        INCL    "mkfold.inc"    ; MK1 (and its DONE)

; ---- troubles
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        BR      FAILST
; ==== kept in LTPLAN3.OVL (rarely wanted): the usage, -l NAME, H
USAGE:  LDI     1               ; (in LTPLAN1.OVL)
        SEP     R4
        DW      OVLOAD
        LBR     OVLA + 9
LISTP:  LDI     3
        SEP     R4
        DW      OVLOAD
        LBR     OVLA + 6
KHEAD:  LDI     3               ; H: the project's title, status, end, note (back: KCHG)
        SEP     R4
        DW      OVLOAD
        LBR     OVLA + 9
FAILST: LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     K_MAIN
; (these six in LTPLAN3.OVL: OVLA + 3, GLMAX = which)
NOPROJ: LDI     0
        LSKP
NOTASK: LDI     1
        LSKP
TOOBIG: LDI     2
        LSKP
TOOMANY: LDI    3
        LSKP
BADNM:  LDI     4
        LSKP
SAMEPJ: LDI     5
        PLO     R7
        LOAD    RD, GLMAX
        GLO     R7
        STR     RD
        LDI     3
        SEP     R4
        DW      OVLOAD
        LBR     OVLA + 3
RDFAIL: SEP     R4
        DW      PIN
        DB      'The project could not be read.',0DH,0AH,0
        LBR     FAILST
SAVEOK: SEP     R4              ; saved, or the message and K_MAIN
        DW      SAVEP
        LBDF    SVBAD
        SEP     R5
SVBAD:  SEP     R4
        DW      PIN
        DB      'Not saved: the card or the folder may be full.',0DH,0AH,0
        LBR     FAILST
SPLDIR: DB      '/PLANS',0
SPLDONE: DB     '/PLANS/DONE/',0
SPLANS: DB      '/PLANS/',0
SPLN:   DB      '.PLN',0

; ==== the project on the screen
SCREEN: SEP     R4
        DW      SCRDRW
KLOOP:  LOAD    RD, CUR         ; OLDC OLDT = CUR TOP
        LDA     RD
        PLO     RC
        LDN     RD
        PHI     RC
        LOAD    RD, OLDC
        GLO     RC
        STR     RD
        INC     RD
        GHI     RC
        STR     RD
        SEP     R4              ; the cursor's task's note, on the message row
        DW      SHOWNT
        SEP     R4
        DW      RKEYV
        LOAD    RD, MSGON       ; a message: gone at the next key
        LDN     RD
        BZ      KL1
        LDI     0
        STR     RD
        SEP     R4
        DW      CLRMSG
KL1:    LOAD    RD, KEY
        LDN     RD
        SEP     R4
        DW      UPC
        PLO     R7
        GLO     R7
        XRI     KUP
        LBZ     KUPK
        GLO     R7
        XRI     KDOWN
        LBZ     KDNK
        GLO     R7
        XRI     ' '
        LBZ     KSPACE
        GLO     R7
        XRI     'W'
        LBZ     KWAIT
        GLO     R7
        XRI     'A'
        LBZ     KADD
        GLO     R7
        XRI     'E'
        LBZ     KEDIT
        GLO     R7
        XRI     'T'
        LBZ     KDUE
        GLO     R7
        XRI     'S'
        LBZ     KBEG
        GLO     R7
        XRI     'U'
        LBZ     KURG
        GLO     R7
        XRI     'M'
        LBZ     KMILE
        GLO     R7
        XRI     'P'
        LBZ     KAFTER
        GLO     R7
        XRI     'D'
        LBZ     KREM
        GLO     R7
        XRI     7FH
        LBZ     KREM
        GLO     R7
        XRI     08H
        LBZ     KREM
        GLO     R7
        XRI     'H'
        LBZ     KHEAD
        GLO     R7
        XRI     'N'
        LBZ     KNOTE
        GLO     R7
        XRI     'L'
        LBZ     KLINE
        GLO     R7
        XRI     '?'
        LBZ     KEYS
        GLO     R7
        XRI     0BH             ; ^K, as ?
        LBZ     KEYS
        GLO     R7
        XRI     11H             ; ^Q
        LBZ     KQUIT
        GLO     R7
        XRI     1BH             ; Esc: back to the projects (if it came from them)
        LBNZ    KLOOP
        LOAD    RD, FROMOV
        LDN     RD
        LBZ     KLOOP
        LBR     QUIT
KEYS:   LDI     3               ; ?: every key (LTPLAN3.OVL)
        SEP     R4
        DW      OVLOAD
        LBR     OVLA + 12
KQUIT:  LOAD    RD, FROMOV      ; ^Q: saved, then out of LTPLAN
        LDI     0
        STR     RD
        LBR     QUIT
VKEYS:  LDI     3               ; the projects' ?: every key there, then the projects again
        SEP     R4
        DW      OVLOAD
        LBR     OVLA + 15
        LBR     KLOOP
KUPK:   LOAD    RD, CUR
        LDN     RD
        LBZ     KLOOP
        SMI     1
        STR     RD
        LBR     KMOVED
KDNK:   LOAD    RD, CUR
        LDN     RD
        ADI     1
        PLO     R8
        LOAD    RC, NREC
        LDN     RC
        STR     R2
        GLO     R8
        SM
        LBDF    KLOOP
        GLO     R8
        STR     RD
KMOVED: SEP     R4
        DW      FIXTOP
        LOAD    RD, TOP         ; the view moved: all of it drawn; else the two rows
        LDN     RD
        STR     R2
        LOAD    RD, OLDT
        LDN     RD
        XOR
        BZ      KM2
        SEP     R4
        DW      DRAWLIST
        LBR     KLOOP
KM2:    LOAD    RD, OLDC
        LDN     RD
        SEP     R4
        DW      TOPREL
        SEP     R4
        DW      DRAWROW
        LOAD    RD, CUR
        LDN     RD
        SEP     R4
        DW      TOPREL
        SEP     R4
        DW      DRAWROW
        LBR     KLOOP
KSPACE: SEP     R4              ; to do -> doing -> done -> to do (waiting -> doing); the cursor stays
        DW      CURREC
        LBDF    KLOOP
        INC     RA
        LDN     RA
        DEC     RA
        ADI     LOW(NEXTST)
        PLO     RD
        LDI     HIGH(NEXTST)
        ADCI    0
        PHI     RD
        LDN     RD
        SEP     R4
        DW      SETST
        LBR     KCHG
NEXTST: DB      1, 3, 1, 0
KWAIT:  SEP     R4              ; waiting, or to do again
        DW      CURREC
        LBDF    KLOOP
        INC     RA
        LDN     RA
        DEC     RA
        XRI     2
        BZ      KW1
        LDI     2
        LSKP
KW1:    LDI     0
        SEP     R4
        DW      SETST
        LBR     KCHGF
KURG:   LDI     F_URG           ; urgent or not
        LSKP
KMILE:  LDI     F_MILE          ; a milestone or not
        PLO     R7
        SEP     R4
        DW      CURREC
        LBDF    KLOOP
        INC     RA
        INC     RA
        GLO     R7
        STR     R2
        LDN     RA
        XOR
        STR     RA
        LBR     KCHGF
KEDIT:  SEP     R4
        DW      CURREC
        LBDF    KLOOP
        SEP     R4
        DW      TXT2LB
        LOAD    R8, QTASK
        SEP     R4
        DW      GETTEXT
        LBDF    KCANC
        LBR     KCHGF
KDUE:   SEP     R4
        DW      CURREC
        LBDF    KLOOP
        SEP     R4
        DW      DUEP
        LOAD    R8, QDUE
        BR      KD1
KBEG:   SEP     R4
        DW      CURREC
        LBDF    KLOOP
        SEP     R4              ; TDP TFP TFM: its start date
        DW      DUEP
        LOAD    RD, TDP + 1
        LDN     RD
        ADI     T_BEG - T_DUE
        STR     RD
        LOAD    RD, TFM
        LDI     F_BEG
        STR     RD
        LOAD    R8, QBEG
KD1:    GHI     R8              ; (DT2LB uses R8: the question kept in RA)
        PHI     RA
        GLO     R8
        PLO     RA
        SEP     R4
        DW      DT2LB
        GHI     RA
        PHI     R8
        GLO     RA
        PLO     R8
        SEP     R4
        DW      ASKDATE
        LBDF    KCANC
        LBR     KCHGF
KADD:   LOAD    RD, NREC        ; room for one more?
        LDN     RD
        XRI     NMAX
        LBZ     KFULL
        SEP     R4
        DW      ROOMOK
        LBNF    KFULL
        LOAD    RD, NREC        ; the next task: cleared, a number
        LDN     RD
        SEP     R4
        DW      RECADR
        SEP     R4
        DW      SETTGT
        SEP     R4
        DW      CLRREC
        SEP     R4
        DW      NEWNUM
        PLO     R7
        SEP     R4
        DW      TGTRA
        GLO     R7
        STR     RA
        LOAD    RD, LBUF
        LDI     0
        STR     RD
        LOAD    R8, QNEW
        SEP     R4
        DW      GETTEXT
        LBDF    KCANC
        SEP     R4
        DW      TGTRA
        SEP     R4
        DW      DUEP
        LOAD    RD, LBUF
        LDI     0
        STR     RD
        LOAD    R8, QDUE
        SEP     R4
        DW      ASKDATE
        LBDF    KCANC
        SEP     R4              ; it is in
        DW      ADDORD
        LBR     KCHGF
KFULL:  LOAD    R8, MFULL
        LBR     KMSG
KAFTER: SEP     R4              ; the tasks it comes after
        DW      CURREC
        LBDF    KLOOP
        SEP     R4
        DW      DEP2LB
        LOAD    R8, QAFTER
KA1:    LOAD    RD, GLMAX
        LDI     20
        STR     RD
        SEP     R4
        DW      GETLINE
        LBDF    KCANC
        SEP     R4
        DW      SETDEPS
        LBNF     KCHGF
        LOAD    R8, QAFTER2
        LBR     KA1
KNOTE:  SEP     R4              ; N: its note (LTPLAN3.OVL; GLMAX = 1: there is room in the file)
        DW      CURREC
        LBDF    KLOOP
        SEP     R4
        DW      ROOMOK
        LDI     0
        SHLC
        PLO     R7
        LOAD    RD, GLMAX
        GLO     R7
        STR     RD
        LDI     3
        SEP     R4
        DW      OVLOAD
        LBR     OVLA + 18
KREM:   LDI     3               ; D, Del: removed, after a Y (LTPLAN3.OVL)
        SEP     R4
        DW      OVLOAD
        LBR     OVLA + 21
KLINE:  LDI     1               ; L: the timeline (LTPLAN1.OVL, in the file's room: the tasks stay; Esc there: SCREEN)
        SEP     R4
        DW      OVLOAD
        LBR     OVLA + 3
KCHGF:  SEP     R4              ; changed: sorted, the cursor on the task TGT
        DW      SORT
        SEP     R4
        DW      TGTRA
        SEP     R4
        DW      RECNUM
        SEP     R4
        DW      FOLLOW
        LBR     KCH2
KCHG:   SEP     R4              ; changed: sorted, the cursor where it was
        DW      SORT
KCH2:   LOAD    RD, CHG
        LDI     1
        STR     RD
        SEP     R4              ; the question answered: gone
        DW      CLRMSG
        SEP     R4
        DW      FIXTOP
        SEP     R4
        DW      DRAWALL
        LBR     KLOOP
KCANC:  SEP     R4              ; a question given up
        DW      CLRMSG
        LBR     KLOOP
KMSG:   SEP     R4              ; the message at R8, until the next key
        DW      SHOWMSG
        LBR     KLOOP
QUIT:   LOAD    RD, CHG
        LDN     RD
        LBZ     QT5
        LOAD    R8, MSAVING
        SEP     R4
        DW      SHOWMSG
        SEP     R4
        DW      SAVEP
        LBNF    QT4
        LOAD    RD, QFAIL       ; it failed: a second ^Q or Esc leaves all the same
        LDN     RD
        LBNZ    QT6
        LDI     1
        STR     RD
        SEP     R4              ; (from the timeline: the project's screen again)
        DW      SCRDRW
        LOAD    R8, MNOSAVE
        LBR     KMSG
QT4:    LOAD    RD, SAVED
        LDI     1
        STR     RD
QT5:    LOAD    RD, FROMOV      ; from the overview: back to it
        LDN     RD
        LBNZ    OVERVIEW
        SEP     R4
        DW      PIN
        DB      1BH,'[?25h',1BH,'[2J',1BH,'[H',0
        LOAD    RD, OMODE
        LDI     3
        STR     RD
        LOAD    RD, SAVED
        LDN     RD
        LBZ     QT51
        SEP     R4
        DW      PIN
        DB      'Saved ',0
QT51:   LOAD    R8, LNAME
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      ': ',0
        SEP     R4
        DW      PCOUNT
        SEP     R4
        DW      PIN
        DB      '.',0DH,0AH,0
        LBR     LEAVE
QT6:    LOAD    RD, FROMOV
        LDN     RD
        LBNZ    OVERVIEW
        SEP     R4
        DW      PIN
        DB      1BH,'[?25h',1BH,'[2J',1BH,'[H','Not saved.',0DH,0AH,0
        LBR     FAILST
QTASK:  DB      'Task: ',0
QNEW:   DB      'New task: ',0
QDUE:   DB      'Due date (Enter: none): ',0
QBEG:   DB      'Start date (Enter: none): ',0
QBADD:  DB      'Not a date - YYYY-MM-DD, MM-DD, T or +n (Enter: none): ',0
QAFTER: DB      'Comes after (task numbers; Enter: none): ',0
QAFTER2: DB     'Task numbers, 4 at most, not itself, no loop: ',0
QSTAT:  DB      'Status: P planned, A active, H on hold, D done (Enter: as it is) ',0
MFULL:  DB      'The project is full: 40 tasks, or as much text as a project can hold.',0
MSAVING: DB     'Saving ...',0
MNOSAVE: DB     'Not saved: the card or folder full, or the project too long? Again: leave it.',0

; ---- the screen's parts
; SCRDRW: all of a project's screen
SCRDRW: LOAD    RD, OMODE
        LDI     1
        STR     RD
        LOAD    RD, TLINE
        LDI     0
        STR     RD
        INC     RD              ; MSGROW
        LDI     MROW
        STR     RD
        SEP     R4
        DW      PIN
        DB      1BH,'[0m',1BH,'[?25l',1BH,'[2J',0
        SEP     R4
        DW      FIXTOP
        SEP     R4
        DW      DRAWALL
        LDI     23
        SEP     R4
        DW      GOTO
        SEP     R4
        DW      PIN
        DB      'Space next  W wait  A add  E edit  T due  S start  U urgent  M milestone',0
        LDI     24
        SEP     R4
        DW      GOTO
        SEP     R4
        DW      PIN
        DB      'N note  P after  D remove  H title, status, end  L timeline  ? keys  ^Q quit',0
        SEP     R5
DRAWALL: SEP    R4
        DW      HEADER
DRAWLIST: LDI   0               ; (R9: DRAWROW leaves it alone)
        PLO     R9
DL1:    GLO     R9
        SEP     R4
        DW      DRAWROW
        INC     R9
        GLO     R9
        XRI     NROWS
        BNZ     DL1
        SEP     R5
TOPREL: STR     R2              ; D = a place in the list -> its row on the screen (0 = the first)
        LOAD    RD, TOP
        LDN     RD
        SD
        SEP     R5
; DRAWROW: row D (0 - NROWS-1) of the list drawn (R7 R8 RA-RD RF used)
DRAWROW: PLO    R7
        SMI     NROWS
        LBDF    DR9
        GLO     R7
        ADI     LROW
        SEP     R4
        DW      GOTO
        LOAD    RD, TOP         ; R7.1 = the place in the list
        LDN     RD
        STR     R2
        GLO     R7
        ADD
        PHI     R7
        LOAD    RD, NREC
        LDN     RD
        STR     R2
        GHI     R7
        SM
        LBNF    DR2
        GLO     R7              ; past the end: empty (the first row of an empty project says so)
        LBNZ    DR8
        LOAD    RD, NREC
        LDN     RD
        LBNZ    DR8
        SEP     R4
        DW      PIN
        DB      '  No tasks yet: A adds one.',0
        LBR      DR8
DR2:    LOAD    RD, CUR
        LDN     RD
        STR     R2
        GHI     R7
        XOR
        BNZ     DR3
        SEP     R4
        DW      PIN
        DB      '> ',0
        BR      DR4
DR3:    SEP     R4
        DW      PIN
        DB      '  ',0
DR4:    GHI     R7
        SEP     R4
        DW      ORDP
        LDN     RD
        SEP     R4
        DW      RECADR
        SEP     R4
        DW      PROW
DR8:    LBR     EOL
DR9:    SEP     R5
; HEADER: row 1 - LTPLAN, the name, the title, today; row 2 - the status, the end, the counts
HEADER: SEP     R4
        DW      TOPLN
        LBR     HD5
; TOPLN: row 1 - LTPLAN, PHEAD's text, today. PHEAD is counted first (OMODE 4); if it would come closer than 2 spaces
;        to today, the title is shown cut short, "..". (R7-R9 RA-RD RF used)
TOPLN:  LDI     1
        SEP     R4
        DW      GOTO
        SEP     R4
        DW      PIN
        DB      1BH,'[7m LTPLAN ',1BH,'[0m  ',0
        LOAD    RD, OMODE
        LDI     4
        STR     RD
        LOAD    R9, 0
        SEP     R4
        DW      PHEAD           ; R9 = its length
        LOAD    RD, OMODE
        LDI     1
        STR     RD
        SEP     R4
        DW      TDCOL
        SMI     10 + 2 + 1      ; the room: "LTPLAN" before it, 2 spaces after
        STR     R2
        GLO     R9
        SM
        PLO     R7              ; R7.0 = how much too long
        LBNF    TPL2
        LBZ     TPL2
        LOAD    R9, TITLE
TPL1:   LDA     R9
        LBNZ    TPL1
        GLO     R7              ; R9 = where the ".." goes: 3 bytes kept on the stack, '.' '.' 0 there
        ADI     3
        STR     R2
        GLO     R9
        SM
        PLO     R9
        LDN     R9
        STXD
        LDI     '.'
        STR     R9
        INC     R9
        LDN     R9
        STXD
        LDI     '.'
        STR     R9
        INC     R9
        LDN     R9
        STXD
        LDI     0
        STR     R9
        SEP     R4
        DW      PHEAD
        IRX                     ; the title as it was
        LDXA
        STR     R9
        DEC     R9
        LDXA
        STR     R9
        DEC     R9
        LDX
        STR     R9
        LBR     TPL3
TPL2:   SEP     R4
        DW      PHEAD
TPL3:   SEP     R4
        DW      EOL
; PTODAY: at the end of row 1, "Wednesday 2026-12-02" (no clock: nothing)
PTODAY: LOAD    RD, HAVET
        LDN     RD
        LBZ     HD9X
        SEP     R4
        DW      PIN
        DB      1BH,'[1;',0
        SEP     R4
        DW      TDCOL
        SEP     R4
        DW      PN
        LDI     'H'
        SEP     R4
        DW      PUTC
        SEP     R4              ; the weekday's name: the D-th in WDNAME
        DW      WDAY
        PLO     RC
        LOAD    R8, WDNAME
HD1:    GLO     RC
        LBZ     HD3
HD2:    LDA     R8
        LBNZ    HD2
        DEC     RC
        LBR     HD1
HD3:    SEP     R4
        DW      TSTR
        LDI     ' '
        SEP     R4
        DW      PUTC
        LOAD    R8, TY
        LBR     PDATE3
HD9X:   SEP     R5
; TDCOL: D = the column today starts at, to end at 80 (no clock: 81) (RA-RD RF used)
TDCOL:  LOAD    RD, HAVET
        LDN     RD
        LBNZ    TC1
        LDI     81
        SEP     R5
TC1:    SEP     R4
        DW      WDAY
        ADI     LOW(WDCOL)
        PLO     RD
        LDI     HIGH(WDCOL)
        ADCI    0
        PHI     RD
        LDN     RD
        SEP     R5
WDCOL:  DB      64, 64, 63, 61, 62, 64, 62      ; (Sunday first: 80 - its letters - 10)
HD5:    LDI     2
        SEP     R4
        DW      GOTO
        SEP     R4
        DW      PIN
        DB      '  ',0
        SEP     R4
        DW      PCOUNT
        LOAD    RD, NOTE
        LDN     RD
        LBZ     HD9
        SEP     R4
        DW      PIN
        DB      '   ',0
        LOAD    R8, NOTE        ; the note, as much as fits
        LDI     40
        PLO     R7
HD6:    LDA     R8
        BZ      HD9
        SEP     R4
        DW      PUTC
        DEC     R7
        GLO     R7
        BNZ     HD6
HD9:    LBR     EOL
; PHEAD: "ELF21  Elf21 board - active, ends 2027-03-01"; on the timeline (TLINE = 1) "ELF21  Elf21 board - timeline"
PHEAD:  LOAD    R8, PNAME
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      '  ',0
        LOAD    R8, TITLE
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      ' - ',0
        LOAD    R8, STLINE
        LOAD    RD, TLINE
        LDN     RD
        LBNZ    TSTR
        SEP     R4
        DW      PSTAT
        LOAD    RD, HASEND
        LDN     RD
        LBZ     PH9
        SEP     R4
        DW      PIN
        DB      ', ends ',0
        LOAD    R8, ENDS
        LBR     PDATE3
PH9:    SEP     R5
; PSTAT: the project's status as a word
PSTAT:  LOAD    RD, PST
        LDN     RD
PSTATD: PLO     RC              ; (D = a status)
        LOAD    R8, STWORDS
PS1:    GLO     RC
        LBZ     TSTR
PS2:    LDA     R8
        BNZ     PS2
        DEC     RC
        BR      PS1
STLINE: DB      'timeline',0
STWORDS: DB     'planned',0,'active',0,'on hold',0,'done',0
; PCOUNT: "7 of 10 done, 1 late" (NDONE NLATE NREC)
PCOUNT: SEP     R4
        DW      COUNT
        LOAD    RD, NDONE
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' of ',0
        LOAD    RD, NREC
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' done',0
        LOAD    RD, NLATE
        LDN     RD
        BZ      PC9
        SEP     R4
        DW      PIN
        DB      ', ',0
        LOAD    RD, NLATE
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' late',0
PC9:    SEP     R5
; COUNT: NDONE NLATE
COUNT:  LOAD    RD, NDONE
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        PLO     R7
CO1:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        LBDF    CO9
        GLO     R7
        SEP     R4
        DW      RECADR
        INC     RA
        LDN     RA
        DEC     RA
        XRI     S_DONE
        BNZ     CO2
        LOAD    RD, NDONE
        LBR     CO4
CO2:    SEP     R4
        DW      DSTATE
        XRI     2
        BNZ     CO5
        LOAD    RD, NLATE
CO4:    LDN     RD
        ADI     1
        STR     RD
CO5:    INC     R7
        LBR     CO1
CO9:    SEP     R5
; PROW: the task at RA: "12 [~] 2026-12-20 !* Fit the board <1,2". On the screen an overdue date in reverse
;       video, today's bold; to the output "(overdue)" / "(today)" after it. (R8 RB-RD RF used; RA kept)
PROW:   LDN     RA              ; the number, in two columns
        SMI     10
        BDF     PR1
        LDI     ' '
        SEP     R4
        DW      PUTC
PR1:    LDN     RA
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' [',0
        INC     RA
        LDN     RA
        DEC     RA
        ADI     LOW(STCH)
        PLO     RD
        LDI     HIGH(STCH)
        ADCI    0
        PHI     RD
        LDN     RD
        SEP     R4
        DW      PUTC
        SEP     R4
        DW      PIN
        DB      '] ',0
        SEP     R4
        DW      DSTATE
        INC     RA
        INC     RA
        LDN     RA
        DEC     RA
        DEC     RA
        ANI     F_DATE
        LBZ     PR6
        LOAD    RD, OMODE       ; on the screen: overdue reverse, today bold
        LDN     RD
        XRI     1
        LBNZ     PR4
        LOAD    RD, DST
        LDN     RD
        XRI     2
        BNZ     PR3
        SEP     R4
        DW      PIN
        DB      1BH,'[7m',0
        BR      PR4
PR3:    LDN     RD
        XRI     1
        BNZ     PR4
        SEP     R4
        DW      PIN
        DB      1BH,'[1m',0
PR4:    GLO     RA
        ADI     T_DUE
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      PDATE3
        LOAD    RD, OMODE
        LDN     RD
        XRI     1
        LBNZ    PR7
        SEP     R4
        DW      PIN
        DB      1BH,'[0m',0
        LBR     PR7
PR6:    SEP     R4
        DW      PIN
        DB      '          ',0
PR7:    LDN     RA              ; + (it has a note) ! and *
        SEP     R4
        DW      FINDNT
        LDI     '+'
        LSNF
        LDI     ' '
        SEP     R4
        DW      PUTC
        INC     RA
        INC     RA
        LDN     RA
        DEC     RA
        DEC     RA
        ANI     F_URG
        BZ      PR71
        LDI     '!'
        LSKP
PR71:   LDI     ' '
        SEP     R4
        DW      PUTC
        INC     RA
        INC     RA
        LDN     RA
        DEC     RA
        DEC     RA
        ANI     F_MILE
        BZ      PR72
        LDI     '*'
        LSKP
PR72:   LDI     ' '
        SEP     R4
        DW      PUTC
        LDI     ' '
        SEP     R4
        DW      PUTC
        SEP     R4              ; DBUF = "<1,2", RC.1 = its length
        DW      DEPSTR
        GHI     RC              ; the text: 56 - (its length + 1) at most when there is one, else 56
        BZ      PR73
        SDI     55
        LSKP
PR73:   LDI     56
        PLO     RC
        GLO     RA
        ADI     T_TXT
        PLO     R8
        GHI     RA
        PHI     R8
PR8:    GLO     RC
        BZ      PR9
        LDA     R8
        BZ      PR9
        SEP     R4
        DW      PUTC
        DEC     RC
        BR      PR8
PR9:    LOAD    RD, DBUF        ; then its "<1,2"
        LDN     RD
        LBZ     PR10
        LDI     ' '
        SEP     R4
        DW      PUTC
        LOAD    R8, DBUF
        SEP     R4
        DW      TSTR
PR10:   LOAD    RD, OMODE       ; to the output: (overdue) (today)
        LDN     RD
        LBNZ    PRX
        LOAD    RD, DST
        LDN     RD
        XRI     2
        BNZ     PRA
        SEP     R4
        DW      PIN
        DB      '  (overdue)',0
        LBR     PRX
PRA:    LDN     RD
        XRI     1
        LBNZ    PRX
        SEP     R4
        DW      PIN
        DB      '  (today)',0
PRX:    SEP     R5
STCH:   DB      ' ~?x'
; SHOWNT: the note of the task at the cursor on the message row (none: empty), unless a message is there
SHOWNT: LOAD    RD, MSGON
        LDN     RD
        LBNZ    SN9
        SEP     R4
        DW      GOMSG
        SEP     R4
        DW      CURREC
        LBDF    EOL
        LDN     RA
        SEP     R4
        DW      FINDNT
        LBDF    EOL
        SEP     R4
        DW      PIN
        DB      'Note: ',0
        SEP     R4
        DW      PNT
        LBR     EOL
; PNT: the note at R8 printed (73 characters at most)
PNT:    LDI     73
        PLO     RC
SN1:    GLO     RC
        LBZ     SN9
        LDA     R8
        SMI     20H
        LBNF    SN9
        ADI     20H
        SEP     R4
        DW      PUTC
        DEC     RC
        LBR     SN1
SN9:    SEP     R5
; FINDNT: the note of task number D, among the lines kept: DF = 0, R8 at its text; DF = 1: none.
;         DBUF = "@12 " (RC RD used; RA kept)
FINDNT: PHI     RC
        LOAD    R8, DBUF
        LDI     '@'
        STR     R8
        INC     R8
        GHI     RC
        SEP     R4
        DW      NUM2B
        LDI     ' '
        STR     R8
        INC     R8
        LDI     0
        STR     R8
        LOAD    R8, EXTRA
FT1:    LOAD    RD, EXLEN       ; the end of them? (EXTRA starts a page)
        LDA     RD
        ADI     HIGH(EXTRA)
        STR     R2
        GHI     R8
        XOR
        LBNZ    FT2
        LDN     RD
        STR     R2
        GLO     R8
        XOR
        LBZ     FT8
FT2:    LOAD    RC, DBUF
FT3:    LDN     RC
        LBZ     FT7
        STR     R2
        LDA     R8
        XOR
        INC     RC
        LBZ     FT3
        DEC     R8
FT5:    LDA     R8              ; the next line
        XRI     0AH
        LBNZ    FT5
        LBR     FT1
FT7:    ADI     0
        SEP     R5
FT8:    SMI     0
        SEP     R5
; DEPSTR: the task at RA's "comes after" -> DBUF as "<1,2" (none: empty), RC.1 = its length (R8 RB used)
DEPSTR: LOAD    R8, DBUF
        GLO     RA
        ADI     T_DEP
        PLO     RB
        GHI     RA
        PHI     RB
        LDN     RB
        BZ      DS8
        LDI     '<'
        STR     R8
        INC     R8
        LDI     4
        PHI     RC
DS1:    LDA     RB
        BZ      DS8
        SEP     R4
        DW      NUM2B
        GHI     RC
        SMI     1
        PHI     RC
        BZ      DS8
        LDN     RB
        BZ      DS8
        LDI     ','
        STR     R8
        INC     R8
        BR      DS1
DS8:    LDI     0
        STR     R8
        GLO     R8
        SMI     LOW(DBUF)
        PHI     RC
        SEP     R5
; NUM2B: D (0-99) as digits at R8 (R8 moved on; RD used)
NUM2B:  PLO     RD
        LDI     0
        PHI     RD
NB1:    GLO     RD
        SMI     10
        LBNF    NB2
        PLO     RD
        GHI     RD
        ADI     1
        PHI     RD
        LBR     NB1
NB2:    GHI     RD
        BZ      NB3
        ADI     '0'
        STR     R8
        INC     R8
NB3:    GLO     RD
        ADI     '0'
        STR     R8
        INC     R8
        SEP     R5
; DSTATE: the task at RA, not done and with a due date: D (and DST) = 1 today, 2 overdue, 3 later; 0: none
;         (or no clock). RC RD used.
DSTATE: LOAD    RD, HAVET
        LDN     RD
        BZ      DT0
        INC     RA
        LDN     RA
        INC     RA
        XRI     S_DONE
        BZ      DT00
        LDN     RA
        DEC     RA
        DEC     RA
        ANI     F_DATE
        BZ      DT0
        GLO     RA
        ADI     T_DUE
        PLO     RC
        GHI     RA
        PHI     RC
        LOAD    RD, TY
        LDA     RD
        STR     R2
        LDA     RC
        SM
        BNZ     DT5
        LDA     RD
        STR     R2
        LDA     RC
        SM
        BNZ     DT5
        LDA     RD
        STR     R2
        LDA     RC
        SM
        BNZ     DT5
        LDI     1
        BR      DT9
DT5:    BDF     DT6
        LDI     2
        BR      DT9
DT6:    LDI     3
        BR      DT9
DT00:   DEC     RA
        DEC     RA
DT0:    LDI     0
DT9:    PLO     RC
        LOAD    RD, DST
        GLO     RC
        STR     RD
        SEP     R5

; ---- questions
; GETTEXT: a task's text asked (the question at R8, LBUF to start with) -> the task at TGT. DF = 1: Esc, or nothing
GETTEXT: LOAD   RD, GLMAX
        LDI     TMAX
        STR     RD
        SEP     R4
        DW      GETLINE
        LBDF    GT9
        LOAD    RF, LBUF
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     GT8
        SEP     R4
        DW      TGTRA
        GLO     RA
        ADI     T_TXT
        PLO     R8
        GHI     RA
        PHI     R8
        LDI     TMAX
        PLO     R7
        SEP     R4
        DW      COPYS
        ADI     0
        SEP     R5
GT8:    SMI     0
GT9:    SEP     R5
; DUEP: TDP TFP TFM = the task at RA's due date, its flags, F_DATE
DUEP:   LOAD    RD, TDP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        ADI     T_DUE
        STR     RD
        INC     RD              ; TFP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        ADI     T_FL
        STR     RD
        INC     RD              ; TFM
        LDI     F_DATE
        STR     RD
        SEP     R5
; ASKDATE: the date at TDP asked (the question at R8, LBUF to start with; TFP's TFM bit says it is there).
;          Enter alone: none. DF = 1: Esc
ASKDATE: LOAD   RD, GLMAX
        LDI     10
        STR     RD
AD0:    SEP     R4
        DW      GETLINE
        LBDF    AD9
        LOAD    RF, LBUF
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     AD5
        SEP     R4
        DW      PARSEDT
        BDF     AD4
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        BNZ     AD4
        LOAD    RC, PY          ; the date ...
        SEP     R4
        DW      TDPRD
        LDA     RC
        STR     RD
        INC     RD
        LDA     RC
        STR     RD
        INC     RD
        LDN     RC
        STR     RD
        SEP     R4              ; ... and the bit
        DW      TFPRD
        LOAD    RC, TFM
        LDN     RC
        STR     R2
        LDN     RD
        OR
        STR     RD
        LBR     AD8
AD4:    LOAD    R8, QBADD
        LBR     AD0
AD5:    SEP     R4              ; none: the bit off, the date 0
        DW      TFPRD
        LOAD    RC, TFM
        LDN     RC
        XRI     0FFH
        STR     R2
        LDN     RD
        AND
        STR     RD
        SEP     R4
        DW      TDPRD
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
AD8:    ADI     0
AD9:    SEP     R5
TDPRD:  LOAD    RD, TDP         ; RD = TDP's pointer
        BR      TP1
TFPRD:  LOAD    RD, TFP
TP1:    LDA     RD
        STR     R2
        LDN     RD
        PLO     RD
        LDN     R2
        PHI     RD
        SEP     R5
; DT2LB: the date at TDP ("2026-12-05", or nothing if TFP's TFM bit is off) -> LBUF
DT2LB:  LOAD    R9, LBUF
        SEP     R4
        DW      TFPRD
        LOAD    RC, TFM
        LDN     RC
        STR     R2
        LDN     RD
        AND
        BZ      DB9
        LOAD    RD, OMODE       ; printed into LBUF
        LDI     2
        STR     RD
        SEP     R4
        DW      TDPRD
        GHI     RD
        PHI     R8
        GLO     RD
        PLO     R8
        SEP     R4
        DW      PDATE3
        LOAD    RD, OMODE
        LDI     1
        STR     RD
DB9:    LDI     0
        STR     R9
        SEP     R5
; TXT2LB: the text of the task at RA -> LBUF. TGT = RA.
TXT2LB: SEP     R4
        DW      SETTGT
        GLO     RA
        ADI     T_TXT
        PLO     R8
        GHI     RA
        PHI     R8
        LOAD    RD, LBUF
TL1:    LDA     R8
        STR     RD
        INC     RD
        BNZ     TL1
        SEP     R5
SETTGT: LOAD    RD, TGT         ; TGT = RA
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        SEP     R5
TGTRA:  LOAD    RD, TGT         ; RA = TGT
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        SEP     R5
; CURREC: RA (and TGT) = the task at the cursor; DF = 1: none
CURREC: LOAD    RD, NREC
        LDN     RD
        LBZ     CR8
        LOAD    RD, CUR
        LDN     RD
        SEP     R4
        DW      ORDP
        LDN     RD
        SEP     R4
        DW      RECADR
        SEP     R4
        DW      SETTGT
        ADI     0
        SEP     R5
CR8:    SMI     0
        SEP     R5
; DEP2LB: the task at RA's "comes after" -> LBUF as "1 2" (TGT = RA)
DEP2LB: SEP     R4
        DW      SETTGT
        LOAD    R8, LBUF
        GLO     RA
        ADI     T_DEP
        PLO     RB
        GHI     RA
        PHI     RB
        LDI     4
        PHI     RC
DL2:    LDA     RB
        LBZ     DL9
        SEP     R4
        DW      NUM2B
        LDI     ' '
        STR     R8
        INC     R8
        GHI     RC
        SMI     1
        PHI     RC
        LBNZ     DL2
DL9:    LDI     0
        STR     R8
        SEP     R5
; SETDEPS: LBUF ("1 2", "1,2") -> the task at TGT's "comes after". DF = 1: not right (not a task, itself, more
;          than 4, or a loop: a task it comes after that comes, however far back, after it) - nothing changed.
SETDEPS: LOAD   RD, DBUF        ; the numbers, into DBUF first (4 at most, a 0 after)
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        LOAD    RF, LBUF
        LDI     0
        PLO     R9              ; R9.0 = how many
SD1:    SEP     R4
        DW      SKIPSEP
        LDN     RF
        LBZ     SD5
        GLO     R9
        XRI     4
        LBZ     SDBAD
        SEP     R4
        DW      DECNUM
        LBDF    SDBAD
        GHI     RD
        LBNZ    SDBAD
        GLO     RD
        LBZ     SDBAD
        PLO     R8
        SEP     R4              ; a task, and not itself
        DW      TGTRA
        LDN     RA
        STR     R2
        GLO     R8
        XOR
        LBZ     SDBAD
        GLO     R8
        SEP     R4
        DW      FINDNUM
        LBDF    SDBAD
        GLO     R9
        ADI     LOW(DBUF)
        PLO     RD
        LDI     HIGH(DBUF)
        PHI     RD
        GLO     R8
        STR     RD
        INC     R9
        LBR     SD1
SD5:    LOAD    RD, MARK        ; the loop check: MARK[n] = 1 for each, then the ones they come after ...
        LDI     100
        PLO     RC
SD51:   LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     SD51
        LOAD    R8, DBUF
SD52:   LDA     R8
        BZ      SD6
        SEP     R4
        DW      MARKN
        BR      SD52
SD6:    LDI     0               ; ... until nothing more: R9.0 = 1 while something was marked
        PLO     R9
        PLO     R7
SD61:   LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        BDF     SD69
        GLO     R7
        SEP     R4
        DW      RECADR
        LDN     RA              ; MARK = 1 (not yet followed)?
        ADI     LOW(MARK)
        PLO     RD
        LDI     HIGH(MARK)
        PHI     RD
        LDN     RD
        XRI     1
        BNZ     SD68
        LDI     2
        STR     RD
        GLO     RA              ; its own: marked
        ADI     T_DEP
        PLO     R8
        GHI     RA
        PHI     R8
        LDI     4
        PHI     R7
SD62:   LDA     R8
        BZ      SD67
        SEP     R4
        DW      MARKN
        GHI     R7
        SMI     1
        PHI     R7
        BNZ     SD62
SD67:   LDI     1
        PLO     R9
SD68:   INC     R7
        BR      SD61
SD69:   GLO     R9
        BNZ     SD6
        SEP     R4              ; itself marked: a loop
        DW      TGTRA
        LDN     RA
        ADI     LOW(MARK)
        PLO     RD
        LDI     HIGH(MARK)
        PHI     RD
        LDN     RD
        LBNZ    SDBAD
        GLO     RA              ; all right: DBUF -> its 4
        ADI     T_DEP
        PLO     RD
        GHI     RA
        PHI     RD
        LOAD    R8, DBUF
        LDI     4
        PLO     RC
SD7:    LDA     R8
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    SD7
        ADI     0
        SEP     R5
SDBAD:  LDI     1
        SHR
        SEP     R5
MARKN:  ADI     LOW(MARK)       ; MARK[D] = 1 if it is 0 (RD used)
        PLO     RD
        LDI     HIGH(MARK)
        PHI     RD
        LDN     RD
        BNZ     MN9
        LDI     1
        STR     RD
MN9:    SEP     R5
; SKIPSEP: RF past spaces, Tabs and commas
SKIPSEP: LDN    RF
        XRI     ','
        BZ      SKS1
        LDN     RF
        XRI     ' '
        BZ      SKS1
        LDN     RF
        XRI     09H
        BZ      SKS1
        SEP     R5
SKS1:   INC     RF
        LBR     SKIPSEP
PSKEYS: DB      'PAHD',0
; FOLLOW: CUR = where the task at place D (in RECS) is in the list
FOLLOW: PLO     R7
        LDI     0
        PLO     R8
FO1:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R8
        SM
        LBDF     FO9
        GLO     R8
        SEP     R4
        DW      ORDP
        LDN     RD
        STR     R2
        GLO     R7
        XOR
        BZ      FO8
        INC     R8
        LBR     FO1
FO8:    LOAD    RD, CUR
        GLO     R8
        STR     RD
FO9:    SEP     R5

; ==== the tasks in memory
; SETST: the task at RA's status = D; done: the day done (today, if there is a clock); else that day forgotten
SETST:  INC     RA
        STR     RA
        INC     RA              ; RA = its flags
        XRI     S_DONE
        LBNZ    SS5
        LDN     RA
        ANI     0FFH - F_DON
        STR     RA
        LOAD    RD, HAVET
        LDN     RD
        LBZ     SS9
        LDN     RA
        ORI     F_DON
        STR     RA
        GLO     RA
        ADI     T_DON - T_FL
        PLO     RD
        GHI     RA
        PHI     RD
        LOAD    RC, TY
        LDA     RC
        STR     RD
        INC     RD
        LDA     RC
        STR     RD
        INC     RD
        LDN     RC
        STR     RD
        BR      SS9
SS5:    LDN     RA
        ANI     0FFH - F_DON
        STR     RA
SS9:    DEC     RA
        DEC     RA
        SEP     R5
; FINDNUM: task number D -> RA (DF = 0); DF = 1: none (R7 RC used)
FINDNUM: PLO    RC
        LDI     0
        PLO     R7
FN1:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        BDF     FN9
        GLO     R7
        SEP     R4
        DW      RECADR
        LDN     RA
        STR     R2
        GLO     RC
        XOR
        BZ      FN8
        INC     R7
        BR      FN1
FN8:    ADI     0
FN9:    SEP     R5
; NEWNUM: D = a number for a new task: one more than the highest; past 99, the lowest free
NEWNUM: LDI     0
        PLO     R9
        PLO     R7
NN1:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        BDF     NN3
        GLO     R7
        SEP     R4
        DW      RECADR
        GLO     R9
        STR     R2
        LDN     RA
        SM
        BNF     NN2
        LDN     RA
        PLO     R9
NN2:    INC     R7
        BR      NN1
NN3:    GLO     R9
        ADI     1
        SMI     100
        BDF     NN4
        GLO     R9
        ADI     1
        SEP     R5
NN4:    LDI     1               ; the lowest free
        PLO     R9
NN5:    GLO     R9
        SEP     R4
        DW      FINDNUM
        BDF     NN6
        INC     R9
        LBR      NN5
NN6:    GLO     R9
        SEP     R5
; CLRREC: the 64 bytes at RA: 0
CLRREC: GLO     RA
        PLO     R8
        GHI     RA
        PHI     R8
        LDI     RECSZ
        PLO     RC
CL1:    LDI     0
        STR     R8
        INC     R8
        DEC     RC
        GLO     RC
        BNZ     CL1
        SEP     R5
; ORD0: ORD = 0, 1, .. N - 1 (then SORT)
ORD0:   LDI     0
        PLO     R7
OR1:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        BDF     OR9
        GLO     R7
        SEP     R4
        DW      ORDP
        GLO     R7
        STR     RD
        INC     R7
        LBR     OR1
OR9:    SEP     R5
; CMPREC: DF = 1 if the task at RA comes after the one at RB: done, not urgent, no date (in that order), then the
;         due date, then the number. R8 R9 RC used.
CMPREC: GLO     RB
        PLO     R9
        GHI     RB
        PHI     R9
        SEP     R4
        DW      SKEY
        PHI     RC              ; (not on the stack: the next call writes there)
        GLO     RA
        PLO     R9
        GHI     RA
        PHI     R9
        SEP     R4
        DW      SKEY
        PLO     RC
        GHI     RC
        STR     R2
        GLO     RC
        SM
        BNZ     CM9
        GLO     RA
        ADI     T_DUE
        PLO     R8
        GHI     RA
        PHI     R8
        GLO     RB
        ADI     T_DUE
        PLO     R9
        GHI     RB
        PHI     R9
        LDI     3
        PLO     RC
CM1:    LDA     R9
        STR     R2
        LDA     R8
        SM
        BNZ     CM9
        DEC     RC
        GLO     RC
        BNZ     CM1
        LDN     RB              ; the number
        STR     R2
        LDN     RA
        SM
        BNZ     CM9
        ADI     0               ; the same: DF = 0
CM9:    SEP     R5
SKEY:   INC     R9              ; the task at R9: done * 4 + not urgent * 2 + no date (R9 moved; M(R2) kept)
        LDN     R9
        INC     R9
        XRI     S_DONE
        BNZ     SK1
        LDN     R9
        ANI     F_URG + F_DATE
        XRI     F_URG + F_DATE
        ADI     4
        SEP     R5
SK1:    LDN     R9
        ANI     F_URG + F_DATE
        XRI     F_URG + F_DATE
        SEP     R5

; ==== reading and writing the project
; KEEPDIR: MYDIR = WDIR (the project's folder, for saving)
KEEPDIR: LOAD   RD, KS_WDIR
        LOAD    RA, MYDIR
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
        SEP     R5
; OPENP: the project LNAME read (none: NOPROJ)
OPENP:  SEP     R4
        DW      PRESET
        LOAD    RD, TITLE
        LDI     0
        STR     RD
        LOAD    RF, LNAME
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        LBDF    NOPROJ
        SEP     R4
        DW      KEEPDIR
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBDF    NOPROJ
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    NOPROJ
        LOAD    RD, KS_DSIZE    ; fits? (its size is big-endian)
        LDA     RD
        LBNZ    TOOBIG
        LDA     RD
        LBNZ    TOOBIG
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GLO     RC
        SDI     LOW(FBTOP - FBUF - 1)
        GHI     RC
        SDBI    HIGH(FBTOP - FBUF - 1)
        LBNF    TOOBIG
        LOAD    RD, KS_LDDST
        LDI     HIGH(FBUF)
        STR     RD
        INC     RD
        LDI     LOW(FBUF)
        STR     RD
        LOAD    RD, KS_LDSKIP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_LOADF
        LBDF    RDFAIL
        LOAD    RD, KS_LDEND    ; a 0 after it
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LDI     0
        STR     RA
        LOAD    RD, PST         ; no STATUS line: active
        LDI     1
        STR     RD
        LOAD    RF, FBUF
; the lines
OP1:    LDN     RF
        LBZ     OP9
        LOAD    RD, LSTART      ; where the line starts (kept as it is if it is not understood)
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R4
        DW      SKIPWS
        LDN     RF
        LBZ     OP9
        SMI     '0'             ; a digit: a task
        BNF     OP2
        SMI     10
        LBNF    OPTASK
OP2:    LOAD    R8, HDRKW       ; PROJECT: STATUS: ENDS: NOTE:
        SEP     R4
        DW      KWHDR
        LBZ     OPX
        PLO     R7
        SEP     R4
        DW      SKIPWS
        GLO     R7
        XRI     1
        BNZ     OP3
        LOAD    R8, TITLE
        LDI     TITMAX
        PLO     R7
        SEP     R4
        DW      COPYS
        LBR     OPNXT
OP3:    GLO     R7
        XRI     4
        BNZ     OP4
        LOAD    R8, NOTE
        LDI     NOTMAX
        PLO     R7
        SEP     R4
        DW      COPYS
        LBR     OPNXT
OP4:    GLO     R7
        XRI     3
        LBNZ    OP5
        LOAD    RD, STRICT      ; ENDS: a date
        LDI     1
        STR     RD
        SEP     R4
        DW      PARSEDT
        LOAD    RD, STRICT
        LDI     0
        STR     RD
        LBDF    OPX
        LOAD    RC, PY
        LOAD    RD, ENDS
        LDA     RC
        STR     RD
        INC     RD
        LDA     RC
        STR     RD
        INC     RD
        LDN     RC
        STR     RD
        LOAD    RD, HASEND
        LDI     1
        STR     RD
        LBR     OPNXT
OP5:    LOAD    R8, STKW        ; STATUS: a word
        SEP     R4
        DW      KWHDR
        LBZ     OPX
        ADI     LOW(STMAP - 1)
        PLO     RD
        LDI     HIGH(STMAP - 1)
        ADCI    0
        PHI     RD
        LDN     RD
        PLO     RC
        LOAD    RD, PST
        GLO     RC
        STR     RD
        BR      OPNXT
OPX:    SEP     R4              ; not understood: kept as it is (blank lines left out)
        DW      KEEPLN
OPNXT:  LDN     RF              ; to the next line
        BZ      OP9
        LDA     RF
        XRI     0AH
        BNZ     OPNXT
        LBR     OP1
OP9:    SEP     R4
        DW      ORD0
        LBR     SORT
; a task line
OPTASK: LOAD    RD, NREC
        LDN     RD
        XRI     NMAX
        LBZ     TOOMANY
        SEP     R4
        DW      DECNUM          ; its number: 1-99, not one already there
        GHI     RD
        LBNZ     OPX
        GLO     RD
        LBZ     OPX
        SMI     100
        LBDF     OPX
        GLO     RD
        PLO     R9
        SEP     R4
        DW      FINDNUM
        LBNF    OPX
        SEP     R4
        DW      NRECA
        SEP     R4
        DW      CLRREC
        GLO     R9
        STR     RA
        SEP     R4
        DW      SKIPWS
        LDN     RF              ; [ ] [~] [?] [x]
        XRI     '['
        LBNZ    OT3
        INC     RF
        LDA     RF
        PLO     RB
        LDN     RF
        XRI     ']'
        BZ      OT1
        DEC     RF
        DEC     RF
        LBR     OT3
OT1:    INC     RF
        LDI     0
        PLO     RC
        LOAD    R8, STCH        ; which?  (an unknown one: done if not a space, as in TODO)
OT11:   GLO     RB
        STR     R2
        LDA     R8
        XOR
        BZ      OT2
        INC     RC
        GLO     RC
        XRI     4
        BNZ     OT11
        LDI     3               ; another (X, *): done, as in TODO
        PLO     RC
OT2:    SEP     R4
        DW      NRECA
        INC     RA
        GLO     RC
        STR     RA
OT3:    LOAD    RD, STRICT      ; the due date
        LDI     1
        STR     RD
        SEP     R4
        DW      SKIPWS
        LDI     T_DUE
        PLO     R7
        LDI     F_DATE
        PHI     R7
        SEP     R4
        DW      TKDATE
OT4:    SEP     R4              ; then < > = ! * in any order
        DW      SKIPWS
        LDN     RF
        XRI     '<'
        LBZ     OTDEP
        LDN     RF
        XRI     '>'
        BNZ     OT5
        INC     RF
        LDI     T_BEG
        PLO     R7
        LDI     F_BEG
        PHI     R7
        BR      OT45
OT5:    LDN     RF
        XRI     '='
        BNZ     OT6
        INC     RF
        LDI     T_DON
        PLO     R7
        LDI     F_DON
        PHI     R7
OT45:   SEP     R4
        DW      TKDATE
        BNF     OT4
        DEC     RF              ; (not a date: text)
        LBR     OT9
OT6:    LDN     RF
        XRI     '!'
        BNZ     OT7
        LDI     F_URG
        BR      OT75
OT7:    LDN     RF
        XRI     '*'
        LBNZ    OT9
        LDI     F_MILE
OT75:   PLO     R7
        INC     RF
        SEP     R4
        DW      WORDEND
        BDF     OT76
        DEC     RF
        LBR     OT9
OT76:   SEP     R4
        DW      NRECA
        INC     RA
        INC     RA
        GLO     R7
        STR     R2
        LDN     RA
        OR
        STR     RA
        LBR     OT4
OTDEP:  INC     RF              ; <1,2,3 (4 at most)
        SEP     R4
        DW      NRECA
        GLO     RA
        ADI     T_DEP
        PLO     R9
        GHI     RA
        PHI     R9
        LDI     4
        PLO     R7
OD1:    SEP     R4
        DW      DECNUM
        LBDF    OT4
        GLO     R7
        BZ      OD2
        GLO     RD
        STR     R9
        INC     R9
        DEC     R7
OD2:    LDN     RF
        XRI     ','
        LBNZ    OT4
        INC     RF
        LBR     OD1
OT9:    LOAD    RD, STRICT      ; the text
        LDI     0
        STR     RD
        SEP     R4
        DW      NRECA
        GLO     RA
        ADI     T_TXT
        PLO     R8
        GHI     RA
        PHI     R8
        LDI     TMAX
        PLO     R7
        SEP     R4
        DW      COPYS
        SEP     R4
        DW      NRECA
        SEP     R4              ; NREC + 1 (ORD made at the end)
        DW      ADDORD
        LBR     OPNXT
; TKDATE: a date at RF -> the task NREC's bytes at offset R7.0, flag R7.1 set. DF = 1: none (RF as it was)
TKDATE: SEP     R4
        DW      PARSEDT
        LBDF    TK9
        SEP     R4
        DW      NRECA
        INC     RA
        INC     RA
        GHI     R7
        STR     R2
        LDN     RA
        OR
        STR     RA
        DEC     RA
        DEC     RA
        GLO     RA
        STR     R2
        GLO     R7
        ADD
        PLO     RD
        GHI     RA
        PHI     RD
        LOAD    RC, PY
        LDA     RC
        STR     RD
        INC     RD
        LDA     RC
        STR     RD
        INC     RD
        LDN     RC
        STR     RD
        ADI     0
TK9:    SEP     R5
NRECA:  LOAD    RD, NREC        ; RA = task NREC's room
        LDN     RD
        LBR     RECADR
; KEEPLN: the line from LSTART to its end (CR LF after it) -> EXTRA, if there is room; a blank one left out
KEEPLN: LOAD    RD, LSTART
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        LOAD    RD, EXLEN       ; R9 = where it goes
        LDA     RD
        ADI     HIGH(EXTRA)
        PHI     R9
        LDN     RD
        PLO     R9
        LDI     0
        PLO     RC              ; RC.0 = 1: it has more than spaces
KL5:    LDN     R8
        BZ      KL7
        XRI     0DH
        BZ      KL7
        LDN     R8
        XRI     0AH
        BZ      KL7
        GHI     R9              ; room? (2 for CR LF)
        XRI     HIGH(EXTRA + EXMAX - 1)
        BNZ     KL6
        GLO     R9
        SMI     0FDH
        BDF     KL9
KL6:    LDA     R8
        STR     R9
        INC     R9
        XRI     ' '
        BZ      KL5
        LDI     1
        PLO     RC
        BR      KL5
KL7:    GLO     RC
        BZ      KL9
        LDI     0DH
        STR     R9
        INC     R9
        LDI     0AH
        STR     R9
        INC     R9
        LOAD    RD, EXLEN       ; kept
        GHI     R9
        SMI     HIGH(EXTRA)
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
KL9:    SEP     R5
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
        BZ      KH5
        LDA     R9
        SEP     R4
        DW      UPC
        STR     R2
        LDA     R8
        XOR
        BZ      KH2
KH3:    LDA     R8
        BNZ     KH3
        INC     R7
        BR      KH1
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
        BZ      KH6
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
; SAVEP: the project written to FBUF and saved (K_SAVER, in its folder). DF = 1: not saved
SAVEP:  SEP     R4
        DW      BUILDF
        LOAD    RD, OVF
        LDN     RD
        LBNZ    SV9
        GLO     R9              ; RC = the bytes
        SMI     LOW(FBUF)
        PLO     RC
        GHI     R9
        SMBI    HIGH(FBUF)
        PHI     RC
        LOAD    RD, MYDIR       ; WDIR = the project's folder
        LOAD    RF, KS_WDIR
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        LOAD    RD, FN11
        LOAD    RA, FBUF
        SEP     R4
        DW      K_SAVER
        BDF     SV8
        LOAD    RD, SYNCME      ; saved: LTPSYNC on the way out
        LDI     1
        STR     RD
        ADI     0               ; (D = 1: DF = 0)
SV8:    SEP     R5
SV9:    LDI     1
        SHR
        SEP     R5
; ROOMOK: DF = 1 if there is room in FBUF for one more task (its longest line: 110 bytes)
ROOMOK: SEP     R4
        DW      BUILDF
        LOAD    RD, OVF
        LDN     RD
        BNZ     RO8
        GLO     R9
        SDI     LOW(FBTOP - 110)
        GHI     R9
        SDBI    HIGH(FBTOP - 110)
        SEP     R5
RO8:    ADI     0               ; (D = 1: DF = 0)
        SEP     R5
; BUILDF: the project as text -> FBUF, R9 its end (OVF = 1: it did not fit)
BUILDF: LOAD    RD, OVF
        LDI     0
        STR     RD
        LOAD    RD, OMODE
        LDN     RD
        PLO     RC
        LDI     2
        STR     RD
        LOAD    RD, SVOM
        GLO     RC
        STR     RD
        LOAD    R9, FBUF
        SEP     R4
        DW      PIN
        DB      'PROJECT: ',0
        LOAD    R8, TITLE
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      0DH,0AH,'STATUS: ',0
        SEP     R4
        DW      PSTAT
        SEP     R4
        DW      CRLF
        LOAD    RD, HASEND
        LDN     RD
        LBZ     BF1
        SEP     R4
        DW      PIN
        DB      'ENDS: ',0
        LOAD    R8, ENDS
        SEP     R4
        DW      PDATE3
        SEP     R4
        DW      CRLF
BF1:    LOAD    RD, NOTE
        LDN     RD
        BZ      BF2
        SEP     R4
        DW      PIN
        DB      'NOTE: ',0
        LOAD    R8, NOTE
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      CRLF
BF2:    LDI     0               ; the lines kept as they were: those not like a task ...
        SEP     R4
        DW      WEXTRA
BF5:    LDI     0               ; the tasks, as they are in RECS
        PLO     R7
BF6:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        LBDF    BF9
        GLO     R7
        SEP     R4
        DW      RECADR
        SEP     R4
        DW      WTASK
        INC     R7
        LBR     BF6
BF9:    LDI     1               ; ... and those like one (a number that was not taken), after the tasks: read
        SEP     R4              ;  again, they stay what they were
        DW      WEXTRA
        LOAD    RD, SVOM
        LDN     RD
        PLO     RC
        LOAD    RD, OMODE
        GLO     RC
        STR     RD
        SEP     R5
; WEXTRA: EXTRA's lines out - D = 0: those that do not start (after spaces) with a digit; 1: those that do.
;         (R7 R8 RA-RC used; R9, FBUF's place, kept)
WEXTRA: PLO     R7              ; R7.0 = which
        LOAD    RD, EXLEN       ; RC = EXTRA's bytes, R8 the line
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    R8, EXTRA
WX1:    GLO     RC
        BNZ     WX2
        GHI     RC
        BZ      WX9
WX2:    GHI     R8              ; like a task? (RA: past its spaces)
        PHI     RA
        GLO     R8
        PLO     RA
WX3:    LDN     RA
        XRI     ' '
        BNZ     WX4
        INC     RA
        BR      WX3
WX4:    LDI     0
        PLO     RB
        LDN     RA
        SMI     '0'
        BNF     WX5
        SMI     10
        BDF     WX5
        INC     RB
WX5:    GLO     RB              ; RB.1 = 0: this kind - written
        STR     R2
        GLO     R7
        XOR
        PHI     RB
WX6:    LDA     R8              ; to its LF
        PLO     RA
        DEC     RC
        GHI     RB
        BNZ     WX7
        GLO     RA
        SEP     R4
        DW      PUTC
WX7:    GLO     RA
        XRI     0AH
        BNZ     WX6
        LBR     WX1
WX9:    SEP     R5
; WTASK: the task at RA as a line of the file (R7 R9 kept)
WTASK:  LDN     RA
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' [',0
        INC     RA
        LDN     RA
        DEC     RA
        ADI     LOW(STCH)
        PLO     RD
        LDI     HIGH(STCH)
        ADCI    0
        PHI     RD
        LDN     RD
        SEP     R4
        DW      PUTC
        SEP     R4
        DW      PIN
        DB      '] ',0
        LDI     F_DATE          ; the due date
        PHI     RB
        LDI     T_DUE
        PLO     RB
        LDI     0
        SEP     R4
        DW      WDATE
        SEP     R4              ; <1,2
        DW      DEPSTR
        LOAD    RD, DBUF
        LDN     RD
        LBZ     WT1
        LOAD    R8, DBUF
        SEP     R4
        DW      TSTR
        LDI     ' '
        SEP     R4
        DW      PUTC
WT1:    LDI     F_BEG           ; >start
        PHI     RB
        LDI     T_BEG
        PLO     RB
        LDI     '>'
        SEP     R4
        DW      WDATE
        LDI     F_DON           ; =done
        PHI     RB
        LDI     T_DON
        PLO     RB
        LDI     '='
        SEP     R4
        DW      WDATE
        INC     RA
        INC     RA
        LDN     RA
        DEC     RA
        DEC     RA
        ANI     F_URG
        BZ      WT2
        SEP     R4
        DW      PIN
        DB      '! ',0
WT2:    INC     RA
        INC     RA
        LDN     RA
        DEC     RA
        DEC     RA
        ANI     F_MILE
        BZ      WT3
        SEP     R4
        DW      PIN
        DB      '* ',0
WT3:    GLO     RA
        ADI     T_TXT
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      TSTR
        LBR     CRLF
; WDATE: if the task at RA has flag RB.1: D (if not 0), its date at offset RB.0, a space
WDATE:  STXD
        INC     RA
        INC     RA
        GHI     RB
        STR     R2
        LDN     RA
        DEC     RA
        DEC     RA
        AND
        IRX
        LBZ     WD9
        LDX
        BZ      WDT1
        SEP     R4
        DW      PUTC
WDT1:   GLO     RA
        STR     R2
        GLO     RB
        ADD
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      PDATE3
        LDI     ' '
        LBR     PUTC
WD9:    SEP     R5
; COPYS: the text at RF -> R8: R7.0 characters at most (the rest passed over), to a 0, CR or LF (RF left there);
;        a Tab is a space, other control characters left out, spaces at the end too. D = its length.
COPYS:  LDI     0
        PLO     RC
CS1:    LDN     RF
        LBZ     CS8
        XRI     0AH
        LBZ     CS8
        LDN     RF
        XRI     0DH
        LBZ     CS8
        LDA     RF
        PLO     RB
        XRI     09H
        BNZ     CS2
        LDI     ' '
        PLO     RB
CS2:    GLO     RB
        SMI     20H
        LBNF    CS1
        GLO     RB
        XRI     7FH
        LBZ     CS1
        GLO     RC
        STR     R2
        GLO     R7
        XOR
        LBZ     CS1
        GLO     RB
        STR     R8
        INC     R8
        INC     RC
        LBR     CS1
CS8:    GLO     RC
        BZ      CS9
        DEC     R8
        LDN     R8
        INC     R8
        XRI     ' '
        BNZ     CS9
        DEC     R8
        DEC     RC
        BR      CS8
CS9:    LDI     0
        STR     R8
        GLO     RC
        SEP     R5

; ==== shared with TODO (todo.asm): messages, the line editor, the view, the list, words and dates, printing,
;      the terminal, the clock
; SHOWMSG: the text at R8 on the message row, until the next key. CLRMSG: that row emptied
SHOWMSG: SEP    R4
        DW      GOMSG
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      EOL
        LOAD    RD, MSGON
        LDI     1
        STR     RD
        SEP     R5
CLRMSG: SEP     R4
        DW      GOMSG
        LBR     EOL
GOMSG:  LOAD    RD, MSGROW      ; the cursor to the message row
        LDN     RD
        LBR     GOTO
; ASKYN: the question at R8; DF = 1: Y
ASKYN:  SEP     R4
        DW      SHOWMSG
        SEP     R4
        DW      RKEYV
        LOAD    RD, KEY
        LDN     RD
        SEP     R4
        DW      UPC
        PLO     R7
        SEP     R4
        DW      CLRMSG
        LOAD    RD, MSGON
        LDI     0
        STR     RD
        GLO     R7
        XRI     'Y'
        BZ      AY1
        ADI     0               ; DF = 0 (XRI leaves DF as it was)
        SEP     R5
AY1:    SMI     0               ; DF = 1
        SEP     R5
; GETLINE: the question at R8 on the message row, then a line typed after what LBUF holds: Backspace, Enter
;          (DF = 0) or Esc (DF = 1). R7 the end of it (LBUF page-relative: R7.0 - $80 = its length).
GETLINE: SEP    R4
        DW      GOMSG
        SEP     R4
        DW      TSTR
        LOAD    R7, LBUF
GL1:    LDA     R7
        LBZ     GL2
        SEP     R4
        DW      PUTC
        LBR     GL1
GL2:    DEC     R7
        SEP     R4
        DW      PIN
        DB      1BH,'[K',1BH,'[?25h',0
GL3:    SEP     R4
        DW      RKEYV
        LOAD    RD, KEY
        LDN     RD
        XRI     0DH
        LBZ     GL8
        LDN     RD
        XRI     1BH
        LBZ     GL9
        LDN     RD
        XRI     08H
        LBZ     GL5
        LDN     RD
        XRI     7FH
        LBZ     GL5
        LDN     RD
        SMI     20H
        LBNF    GL3
        LDN     RD
        SMI     7FH
        LBDF    GL3
        LOAD    RC, GLMAX       ; room?
        LDN     RC
        ADI     LOW(LBUF)
        STR     R2
        GLO     R7
        XOR
        LBZ     GL3
        LDN     RD
        STR     R7
        INC     R7
        SEP     R4
        DW      PUTC
        LDI     0
        STR     R7
        LBR     GL3
GL5:    GLO     R7              ; Backspace
        XRI     LOW(LBUF)
        LBZ     GL3
        DEC     R7
        LDI     0
        STR     R7
        SEP     R4
        DW      PIN
        DB      08H,' ',08H,0
        LBR     GL3
GL8:    SEP     R4
        DW      PIN
        DB      1BH,'[?25l',0
        ADI     0
        SEP     R5
GL9:    SEP     R4
        DW      PIN
        DB      1BH,'[?25l',0
        SMI     0
        SEP     R5
; FIXTOP: CUR inside the list, TOP so that CUR is on the screen and the screen is as full as it can be
FIXTOP: LOAD    RD, NREC
        LDN     RD
        LBNZ    FX1
        LOAD    RD, CUR
        LDI     0
        STR     RD
        INC     RD              ; (TOP follows CUR)
        STR     RD
        SEP     R5
FX1:    SMI     1
        PLO     R8              ; R8.0 = N - 1
        LOAD    RD, CUR
        LDN     RD
        STR     R2
        GLO     R8
        SM
        BDF     FX2
        GLO     R8
        STR     RD
FX2:    LOAD    RD, CUR
        LDN     RD
        PLO     R7              ; R7.0 = CUR
        LOAD    RD, TOP
        LDN     RD
        STR     R2
        GLO     R7
        SM                      ; CUR - TOP
        BDF     FX3
        GLO     R7
        STR     RD
FX3:    LOAD    RD, TOP
        LDN     RD
        ADI     NROWS
        STR     R2
        GLO     R7
        SM                      ; CUR - (TOP + 20)
        BNF     FX4
        GLO     R7
        SMI     NROWS - 1
        STR     RD
FX4:    LOAD    RD, NREC          ; TOP <= N - 20 (0 if that is less)
        LDN     RD
        SMI     NROWS
        BDF     FX5
        LDI     0
FX5:    PLO     R8
        LOAD    RD, TOP
        LDN     RD
        STR     R2
        GLO     R8
        SM
        BDF     FX9
        GLO     R8
        STR     RD
FX9:    SEP     R5
; RECADR: D = a task's number -> RA = where it is
RECADR: PLO     RA
        SHR
        SHR
        ADI     HIGH(RECS)
        PHI     RA
        GLO     RA
        ANI     3
        SHL
        SHL
        SHL
        SHL
        SHL
        SHL
        PLO     RA
        SEP     R5
; RECNUM: RA -> D = its number
RECNUM: GHI     RA
        SMI     HIGH(RECS)
        SHL
        SHL
        STR     R2
        GLO     RA
        SHR
        SHR
        SHR
        SHR
        SHR
        SHR
        OR
        SEP     R5
; ORDP: D = a place in the list -> RD = ORD + it
ORDP:   ADI     LOW(ORD)
        PLO     RD
        LDI     HIGH(ORD)
        ADCI    0
        PHI     RD
        SEP     R5
; ADDORD: the task NREC put at the list's end, NREC + 1
ADDORD: LOAD    RD, NREC
        LDN     RD
        PLO     R7
        ADI     1
        STR     RD
        GLO     R7
        SEP     R4
        DW      ORDP
        GLO     R7
        STR     RD
        SEP     R5
; SORT: the list in order (an insertion sort of ORD: a task moves up past those that should come after it)
SORT:   LOAD    RD, NREC
        LDN     RD
        SMI     2
        LBNF    SO9
        LDI     1
        PLO     R7              ; R7.0 = i
SO1:    GLO     R7
        PHI     R7              ; R7.1 = j
SO2:    GHI     R7
        LBZ     SO5
        SEP     R4
        DW      ORDP
        LDN     RD              ; RB = task ORD[j]
        SEP     R4
        DW      RECADR
        GHI     RA
        PHI     RB
        GLO     RA
        PLO     RB
        DEC     RD              ; RA = task ORD[j - 1]
        LDN     RD
        SEP     R4
        DW      RECADR
        SEP     R4
        DW      CMPREC
        LBNF    SO5
        LDA     RD              ; swapped
        PLO     RC
        LDN     RD
        DEC     RD
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        GHI     R7
        SMI     1
        PHI     R7
        LBR     SO2
SO5:    INC     R7
        LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        LBNF    SO1
SO9:    SEP     R5
; SKIPWS: RF past spaces and Tabs
SKIPWS: LDN     RF
        XRI     ' '
        BZ      SW1
        LDN     RF
        XRI     09H
        BNZ     SW9
SW1:    INC     RF
        BR      SKIPWS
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
        BZ      WE1
        ADI     0
        BNF     WE9             ; (DF = 0 for sure: D was not 0FFH + 1)
WE1:    SMI     0
WE9:    SEP     R5
; UPC: D in upper case
UPC:    STR     R2
        SMI     'a'
        BNF     UPC9
        SMI     26
        BDF     UPC9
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
        BNF     DN9
        SMI     10
        BDF     DN9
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
        BR      DN1
DN9:    GLO     RC
        BNZ     DN8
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
        BNZ     PX1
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
        BNZ     PX3
        LDA     RA
        STR     R2
        LDA     RD
        SD
        BNZ     PX3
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
        BNZ     PDP2
        GHI     RD
        BNZ     PDP2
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
        LBDF     PDP1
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
        BDF     PDBAD
PDOK:   SEP     R4
        DW      WORDEND
        BNF     PDBAD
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
        BZ      IS1
        LDN     RF
        XRI     '/'
        BZ      IS1
        LDN     RF
        XRI     '.'
        BZ      IS1
        ADI     0
        BNF     IS9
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
; ==== printing: to the output (OMODE 0), the screen through the UART (1), FBUF at R9 (2), the screen (3), only
;      counted in R9 (4)
PUTC:   PLO     RF
        LOAD    RD, OMODE
        LDN     RD
        LBZ      PC0
        SMI     1
        LBZ      PC1
        SMI     1
        LBZ      PC2
        SMI     2
        BZ      PC4
        GLO     RF
        LBR     K_TTY
PC4:    INC     R9
        SEP     R5
PC0:    GLO     RF
        LBR     K_OUT
PC1:    GLO     RF
        LBR     TXB
PC2:    GHI     R9              ; (FBUF full: not put, OVF = 1)
        XRI     HIGH(FBTOP)
        BZ      PC3
        GLO     RF
        STR     R9
        INC     R9
        SEP     R5
PC3:    LOAD    RD, OVF
        LDI     1
        STR     RD
        SEP     R5
; PIN: the text after the call. TSTR: the text at R8. CRLF. EOL: to the line's end. (PUTC: RD RF used)
PIN:    LDA     R6
        LBZ     PI9
        SEP     R4
        DW      PUTC
        LBR     PIN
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
        BDF     PN31
        SEP     R4
        DW      PIN
        DB      ' ',0
PN31:   IRX
        LDX
PN:     PLO     RB
        SMI     10
        BDF     PN1A
        GLO     RB
        ADI     '0'
        LBR     PUTC
PN1A:   GLO     RB
Q2D:    PLO     RB
        LDI     '0'
        PHI     RB
Q2A:    GLO     RB
        SMI     10
        BNF     Q2B
        PLO     RB
        GHI     RB
        ADI     1
        PHI     RB
        BR      Q2A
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
        BR      Q2D
; ---- the terminal (LTCALC's): the UART directly; a key that comes while sending goes into the ring
        INCL    "ttykey.inc"
; RKEYV: KEY = the next key: an arrow is KUP-KLEFT, Delete 7FH, a lone Esc 1BH, any other sequence 0.
RKEYV:  SEP     R4
        DW      RKEY
        LOAD    RD, KEY
        GLO     RC
        STR     RD
        SEP     R5
LETT:   DB      'A',KUP,'B',KDOWN,'C',KRIGHT,'D',KLEFT,0
DIGT:   DB      '3',7FH,0

; ---- the clock: RTCGET, WDAY and their tables, from rtc.inc (only what TODO uses)
RTCGET: LDI     8BH             ; register B: $FF = no clock
        SEP     R4
        DW      KS_RTCRD
        PLO     RB              ; RB.0 = B (KS_RTCBIN reads it there)
        XRI     0FFH
        BNZ     RG1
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
        BNZ     RG6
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
        BNZ     RG5
        LDI     80H             ; the seconds again: the same?
        SEP     R4
        DW      KS_RTCRD
        SEP     R4
        DW      KS_RTCBIN
        STR     R2
        LOAD    RD, SEC
        LDN     RD
        XOR
        BZ      RG7
        DEC     R9
        GLO     R9
        LBNZ    RG2
RG7:    GLO     RB              ; 12-hour: 12 -> 0, then PM + 12
        ANI     02H
        LBNZ    RG8
        LOAD    RD, HOUR
        LDN     RD
        XRI     12
        BNZ     RG7A
        STR     RD
RG7A:   GHI     R9
        LBZ     RG8
        LDN     RD
        ADI     12
        STR     RD
RG8:    GLO     RB              ; the year: binary - 28 (from 1972 to from 2000)
        ANI     04H
        BZ      RG9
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
        BNZ     WD1
        GLO     RB
        SMI     3
        BNF     WD1
        INC     RA
WD1:    GLO     RA              ; mod 7
WD2:    SMI     7
        BDF     WD2
        ADI     7
        SEP     R5
CUM7:   DB      0, 3, 3, 6, 1, 4, 6, 2, 5, 0, 3, 5      ; the days before each month, mod 7
DIM:    DB      31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31

        INCL    "hold.inc"
        INCL    "startup.inc"
PEND:
; ---- the variables (0 at the start; not in the file)
VARS:
SEC:    DS      1               ; RTCGET's: SEC MIN HOUR DAY MON YY, in this order
MIN:    DS      1
HOUR:   DS      1
DAY:    DS      1
MON:    DS      1
YY:     DS      1
TY:     DS      1               ; today: TY TM TD (YY MM DD), in this order
TM:     DS      1
TD:     DS      1
HAVET:  DS      1               ; 1: there is a clock
PY:     DS      1               ; PARSEDT's date: PY PM PD, in this order
PM:     DS      1
PD:     DS      1
PN1:    DS      2
PN2:    DS      1
PSAV:   DS      2
STRICT: DS      1
MODE:   DS      1               ; 0 the screen, 1 -l, 2 -d, 3 -n
HAVEN:  DS      1
ARGN:   DS      2
SVRF:   DS      2
OMODE:  DS      1
SVOM:   DS      1
OVF:    DS      1               ; 1: FBUF was too small
DST:    DS      1
PSTART:                         ; the project's state (PRESET: 0) ...
NREC:   DS      1
CUR:    DS      1               ; CUR TOP, in this order
TOP:    DS      1
OLDC:   DS      1               ; OLDC OLDT, in this order
OLDT:   DS      1
CHG:    DS      1
SAVED:  DS      1
QFAIL:  DS      1
MSGON:  DS      1
PST:    DS      1               ; its status (0 planned 1 active 2 on hold 3 done)
HASEND: DS      1               ; an end date?
ENDS:   DS      3
EXLEN:  DS      2               ; EXTRA's bytes (big-endian)
PSEND:                          ; ... to here
FROMOV: DS      1               ; 1: the screen came from the overview (Esc goes back to it)
SYNCME: DS      1               ; 1: a project was saved - LTPSYNC on the way out
NEWST:  DS      1               ; STATGO's status
TLINE:  DS      1               ; TLINE MSGROW, in this order. 1: the timeline is on the screen
MSGROW: DS      1               ; the row for messages and questions
OVPTR:  DS      2
OVPART: DS      1               ; the part being loaded
OVDC:   DS      28              ; each part's place once found (4 parts): 1, then its KS_DCLUS KS_DSIZE (6)
OLDDIR: DS      2               ; archive: the folder it was in
KEY:    DS      1
RHEAD:  DS      1               ; RHEAD RTAIL, in this order
RTAIL:  DS      1
NDONE:  DS      1               ; NDONE NLATE, in this order
NLATE:  DS      1
TGT:    DS      2
GLMAX:  DS      1
MYDIR:  DS      2
FN11:   DS      11
LSTART: DS      2
TDP:    DS      2               ; ASKDATE's: the date, the flags byte, the bit - in this order
TFP:    DS      2
TFM:    DS      1
VEND:
FBUF:                           ; the file read or written: from here to FBTOP
OVLA:                           ;  (or LTPLAN0.OVL, the overview, when no project is open)
        END
