; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; todo.asm - TODO.PRG: a to-do list in a plain text file.
;
;   TODO                        the list on the whole screen: arrows move, Space ticks a task done (or not),
;                               A adds, E edits, T sets the due date, U urgent or not, D / Del removes,
;                               C clears the done ones, Esc saves (if anything changed) and quits
;   TODO [-u] [-t date] text    add a task (-u: urgent; -t: due that day)
;   TODO -l [when]              the list, numbered (to the output: TODO -l > LIST.TXT works); when: today,
;                               tomorrow, week (today to Sunday), nextweek, month (to its end), overdue,
;                               +n (today and n days on), a date, or two (from - to): only the tasks not done
;                               that are due then, the overdue ones first; undone: every task not done (the
;                               overdue first, then in the list's order). On the screen: F asks the same.
;   TODO -d n                   task n done        TODO -r n    remove task n        TODO -c    clear the done ones
;   -b file                     another list (/TODO.TXT when not said; no extension: .TXT)
;
; A date: YYYY-MM-DD (or / or . between), MM-DD (the next one to come), T or TODAY, +n (n days from today).
; All but the first need the clock.
;
; The list (/TODO.TXT): one task a line, so TYPE, NANO, GREP and SED work on it -
;
;   [ ] 2026-12-01 ! Ring the bank
;   [ ] 2026-12-05 Buy stamps
;   [ ] Fix the Q LED
;   [x] Back up the card
;
; "[x]" done ("[ ]" not; a line with no box is a task not done), then a date if it has one, then "!" if it is
; urgent, then the text (59 characters at most: more is left out). Blank lines are left out. TODO keeps the list
; in order: not done before done, urgent first, then by date (the soonest first), then those with no date - and
; writes it back that way, CR LF after each line. A task overdue shows its date in reverse video on the screen,
; one due today in bold (TODO -l: "(overdue)", "(today)").
;
; At most 50 tasks. The whole list is read into memory and written back in one go (K_SAVER).
; Memory: the code and variables $3000-$4FFF; the tasks $5000-$5C7F (50 x 64 bytes: flags, YY MM DD, the text
; and a 0); the file read or written $5C80-$6BFF; the key ring $7700, a line typed $7780, more variables $7800-$793F
; (free to programs).
; The terminal, on the whole screen: the UART directly, as LTCALC and NANO (a key that comes while the screen is
; written is kept, a ring of 128). verify_todo.py runs it on the simulated Elf2K.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

RECSZ   EQU     64              ; a task: flags, YY, MM, DD, the text (TMAX + a 0)
NMAX    EQU     50              ; tasks at most
TMAX    EQU     59              ; a task's text: this many characters at most
NROWS   EQU     20              ; the list's rows on the screen
LROW    EQU     3               ; ... the first of them
F_DATE  EQU     1               ; the flags (so that (flags & 7) XOR 3 is the first sort key)
F_URG   EQU     2
F_DONE  EQU     4
KUP     EQU     80H             ; RKEY's codes for the arrows
KDOWN   EQU     81H
KRIGHT  EQU     82H
KLEFT   EQU     83H
RECS    EQU     5000H           ; the tasks (page-aligned: task n at RECS + n * 64)
RING    EQU     7700H           ; the key ring (128 bytes, page-aligned; $7700-$7BFF: free to programs)
LBUF    EQU     7780H           ; a line typed (TMAX + 1)
HIGHV   EQU     7800H           ; (free to programs) more variables, 0 at the start:
NEWR    EQU     7800H           ;  a task being made (RECSZ)
ORD     EQU     7840H           ;  the list's order: task numbers (NMAX)
VW      EQU     7880H           ;  the view: places in the list (NMAX)
FTXT    EQU     78C0H           ;  the when asked, to show (24)
LNAME   EQU     7900H           ;  the list's name (64)
FUND    EQU     7940H           ;  1: undone - every task not done (FON too)
HIGHE   EQU     7941H
FBUF    EQU     5C80H           ; the file as read or written (50 x 78 bytes at most)
FBTOP   EQU     PTOP

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:1.0',0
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
        LOAD    RD, HIGHV       ; and those at $7800: 0
ST01:   LDI     0
        STR     RD
        INC     RD
        GLO     RD
        XRI     LOW(HIGHE)
        LBNZ    ST01
        LOAD    RD, K_STAT
        LDI     0
        STR     RD
        LOAD    RD, OMODE       ; messages to the screen
        LDI     3
        STR     RD
        LOAD    RD, SVRF        ; RF (the arguments) kept over RTCGET
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RA, DEFNM       ; /TODO.TXT unless -b
        LOAD    RD, LNAME
ST1:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    ST1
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
; ---- the words typed
AR1:    SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     AR9
        XRI     '-'
        LBNZ    ATEXT
        INC     RF
        LDA     RF
        SEP     R4
        DW      UPC
        PLO     RB
        LDN     RF              ; one letter, then a space or the end
        LBZ     AR2
        XRI     ' '
        LBZ     AR2
        DEC     RF              ; (else it is text: "-5 degrees")
        DEC     RF
        LBR     ATEXT
AR2:    GLO     RB
        XRI     'L'
        LBNZ    AR3
        LOAD    RD, MODE        ; -l [when ...]: the rest of the line says when
        LDN     RD
        LBNZ    USAGE
        LDI     1
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     AR1
        LOAD    RD, FTXT        ; kept, to show
        LDI     23
        PLO     RC
AL1:    LDA     RF
        STR     RD
        INC     RD
        LBZ     AL2
        DEC     RC
        GLO     RC
        LBNZ    AL1
        LBR     BADFL
AL2:    LOAD    RF, FTXT
        SEP     R4
        DW      FPARSE
        LBDF    BADFL
        LBR     AR9
AR3:    GLO     RB
        XRI     'C'
        LBNZ    AR4
        LDI     4
        LBR     ASETM
AR4:    GLO     RB
        XRI     'D'
        LBNZ    AR5
        LDI     2
        LBR     ANUM
AR5:    GLO     RB
        XRI     'R'
        LBNZ    AR6
        LDI     3
        LBR     ANUM
AR6:    GLO     RB
        XRI     'U'
        LBNZ    AR7
        LOAD    RD, NEWR
        LDN     RD
        ORI     F_URG
        STR     RD
        LBR     AFLAG
AR7:    GLO     RB
        XRI     'T'
        LBNZ    AR8
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USAGE
        SEP     R4
        DW      PARSEDT
        LBDF    BADDT
        LOAD    RA, NEWR
        SEP     R4
        DW      SETDATE
AFLAG:  LOAD    RD, AFL
        LDI     1
        STR     RD
        LBR     AR1
AR8:    GLO     RB
        XRI     'B'
        LBNZ    USAGE
        SEP     R4              ; -b file
        DW      K_SKIPSP
        LDN     RF
        LBZ     USAGE
        LOAD    RD, LNAME
        LDI     58
        PLO     RC
        LDI     0
        PHI     RC              ; RC.1: a '.' since the last '/'
AB1:    LDN     RF
        LBZ     AB8
        XRI     ' '
        LBZ     AB8
        LDN     RF
        XRI     '.'
        LBNZ    AB2
        LDI     1
        PHI     RC
AB2:    LDN     RF
        XRI     '/'
        LBNZ    AB3
        LDI     0
        PHI     RC
AB3:    LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    AB1
AB8:    GHI     RC              ; no extension: .TXT
        LBNZ    AB9
        LOAD    RA, DOTTXT
AB81:   LDA     RA
        STR     RD
        INC     RD
        LBNZ    AB81
        DEC     RD
AB9:    LDI     0
        STR     RD
AB10:   LDN     RF              ; (the rest of the word)
        LBZ     AR1
        XRI     ' '
        LBZ     AR1
        INC     RF
        LBR     AB10
ASETM:  PLO     RC              ; a mode (one only)
        LOAD    RD, MODE
        LDN     RD
        LBNZ    USAGE
        GLO     RC
        STR     RD
        LBR     AR1
ANUM:   PLO     RC              ; -d n / -r n
        LOAD    RD, MODE
        LDN     RD
        LBNZ    USAGE
        GLO     RC
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        SEP     R4
        DW      DECNUM
        LBDF    USAGE
        LOAD    RA, ARGN
        GHI     RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        LBR     AR1
ATEXT:  LOAD    RA, NEWR        ; the rest of the line is the task
        SEP     R4
        DW      COPYTXT
        LBZ     AR9
        LOAD    RD, HAVETX
        LDI     1
        STR     RD
; ---- what to do
AR9:    LOAD    RD, MODE
        LDN     RD
        LBNZ    AR92
        LOAD    RD, HAVETX      ; no -l -d -r -c: text - add it; none - the screen
        LDN     RD
        LBZ     AR91
        LOAD    RD, MODE
        LDI     5
        STR     RD
        LBR     AR95
AR91:   LOAD    RD, AFL         ; -u / -t with nothing to add
        LDN     RD
        LBNZ    USAGE
        LBR     AR95
AR92:   LOAD    RD, HAVETX      ; -l -d -r -c: no text, no -u -t
        LDN     RD
        LBNZ    USAGE
        LOAD    RD, AFL
        LDN     RD
        LBNZ    USAGE
AR95:   LOAD    RF, LNAME       ; the list's name
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        LBDF    BADNM
        LOAD    RD, FN11
        LDI     11
        PLO     RC
AR96:   LDA     RD
        XRI     '?'
        LBZ     BADNM
        DEC     RC
        GLO     RC
        LBNZ    AR96
        LOAD    RD, KS_WDIR     ; its folder, kept for saving
        LOAD    RA, MYDIR
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
        SEP     R4
        DW      LOADLIST
        SEP     R4
        DW      SORT
        LOAD    RD, MODE
        LDN     RD
        LBZ     SCREEN
        SMI     1
        LBZ     LIST
        SMI     1
        LBZ     CDONE
        SMI     1
        LBZ     CREM
        SMI     1
        LBZ     CCLEAR
; ==== add (MODE 5)
CADD:   LOAD    RD, NREC
        LDN     RD
        XRI     NMAX
        LBZ     FULL
        LDN     RD
        SEP     R4
        DW      RECADR
        LOAD    RB, NEWR
        SEP     R4
        DW      CPYREC
        SEP     R4
        DW      ADDORD
        SEP     R4
        DW      SORT
        SEP     R4
        DW      SAVEOK
        SEP     R4
        DW      PIN
        DB      'Added: ',0
        LOAD    R8, NEWR + 4
        LBR     CDMSG
; ==== -d n (MODE 2) and -r n (3)
CDONE:  SEP     R4
        DW      ARGTASK
        LDN     RA
        ANI     F_DONE
        LBZ     CD1
        SEP     R4
        DW      PIN
        DB      'Done already: ',0
        LBR     CDMSG1
CD1:    LDN     RA
        ORI     F_DONE
        STR     RA
        SEP     R4
        DW      SORT
        SEP     R4
        DW      SAVEOK
        SEP     R4
        DW      PIN
        DB      'Done: ',0
        LBR     CDMSG1
CREM:   SEP     R4
        DW      ARGTASK
        SEP     R4              ; its text kept for the message (REMOVE may move another task over it)
        DW      TXT2LB
        LOAD    RD, ARGN + 1
        LDN     RD
        SMI     1
        SEP     R4
        DW      REMOVE
        SEP     R4
        DW      SAVEOK
        SEP     R4
        DW      PIN
        DB      'Removed: ',0
        LOAD    R8, LBUF
        LBR     CDMSG
CDMSG1: LOAD    RD, TGT         ; the task's text
        LDA     RD
        PHI     R8
        LDN     RD
        ADI     4
        PLO     R8
CDMSG:  SEP     R4
        DW      TSTR
        SEP     R4
        DW      CRLF
        LBR     K_MAIN
; ==== -c (MODE 4)
CCLEAR: SEP     R4
        DW      CLEARD
        LOAD    RD, NCLR
        LDN     RD
        LBNZ    CC1
        SEP     R4
        DW      PIN
        DB      'No done tasks to clear.',0DH,0AH,0
        LBR     K_MAIN
CC1:    SEP     R4
        DW      SAVEOK
        SEP     R4
        DW      PIN
        DB      'Cleared ',0
        LOAD    RD, NCLR
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' done task',0
        LOAD    RD, NCLR
        LDN     RD
        XRI     1
        LBZ     CC2
        LDI     's'
        SEP     R4
        DW      PUTC
CC2:    SEP     R4
        DW      PIN
        DB      '.',0DH,0AH,0
        LBR     K_MAIN
; ==== -l (MODE 1)
LIST:   LOAD    RD, NREC
        LDN     RD
        LBNZ    LS1
        SEP     R4
        DW      PIN
        DB      'Nothing to do.',0DH,0AH,0
        LBR     K_MAIN
LS1:    SEP     R4              ; those to show (all, or due then)
        DW      BUILDV
        LOAD    RD, NV
        LDN     RD
        LBNZ    LS10
        SEP     R4
        DW      PIN
        DB      'Nothing due then. ',0
        SEP     R4
        DW      SUMMARY
        SEP     R4
        DW      PIN
        DB      '.',0DH,0AH,0
        LBR     FAILST
LS10:   LOAD    RD, OMODE       ; the list to the output
        LDI     0
        STR     RD
        LDI     0
        PLO     R7
LS2:    LOAD    RD, NV
        LDN     RD
        STR     R2
        GLO     R7
        SM
        LBDF    LS9
        GLO     R7              ; its number: its place in the whole list
        SEP     R4
        DW      VWP
        ADI     1
        SEP     R4
        DW      PN3
        LDI     ' '
        SEP     R4
        DW      PUTC
        GLO     R7
        SEP     R4
        DW      VWP
        SEP     R4
        DW      ORDP
        LDN     RD
        SEP     R4
        DW      RECADR
        SEP     R4
        DW      PTASK
        SEP     R4
        DW      CRLF
        INC     R7
        LBR     LS2
LS9:    LOAD    RD, OMODE       ; the counts to the screen
        LDI     3
        STR     RD
        LOAD    RD, FON
        LDN     RD
        LBZ     LS91
        LOAD    RD, NV
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' due then; ',0
LS91:   SEP     R4
        DW      SUMMARY
        SEP     R4
        DW      PIN
        DB      '.',0DH,0AH,0
        LBR     K_MAIN

; ---- the command line's troubles
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        LBR     FAILST
USAGE:  SEP     R4
        DW      PIN
        DB      'Usage:  TODO                       the list on the screen',0DH,0AH
        DB      '        TODO [-u] [-t date] text   add a task (-u urgent, -t due date)',0DH,0AH
        DB      '        TODO -l                    the list, numbered',0DH,0AH
        DB      '        TODO -d n | -r n | -c      task n done | remove it | clear the done',0DH,0AH
        DB      '        -b file                    another list (not /TODO.TXT)',0DH,0AH,0
FAILST: LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     K_MAIN
BADDT:  SEP     R4
        DW      PIN
        DB      'Not a date: YYYY-MM-DD, MM-DD, T (today) or +n (days on).',0DH,0AH,0
        LBR     FAILST
BADFL:  SEP     R4
        DW      PIN
        DB      'When? today tomorrow week nextweek month overdue undone, +n (days), a date or two.',0DH,0AH,0
        LBR     FAILST
BADNM:  SEP     R4
        DW      PIN
        DB      'That is not a name for a list.',0DH,0AH,0
        LBR     FAILST
FULL:   SEP     R4
        DW      PIN
        DB      'The list is full (50 tasks): TODO -c clears the done ones.',0DH,0AH,0
        LBR     FAILST
NOTASK: SEP     R4
        DW      PIN
        DB      'There is no such task: TODO -l numbers them.',0DH,0AH,0
        LBR     FAILST
; ARGTASK: RA (and TGT) = task ARGN in the list's order (none: NOTASK)
ARGTASK: LOAD   RD, ARGN
        LDA     RD
        LBNZ    NOTASK
        LDN     RD
        LBZ     NOTASK
        SMI     1
        PLO     R7
        LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        LBDF    NOTASK
        GLO     R7
        SEP     R4
        DW      ORDP
        LDN     RD
        SEP     R4
        DW      RECADR
        LOAD    RD, TGT
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        SEP     R5
; SAVEOK: the list saved, or the message and K_MAIN
SAVEOK: SEP     R4
        DW      SAVELIST
        LBDF    SVBAD
        SEP     R5
SVBAD:  SEP     R4
        DW      PIN
        DB      'Not saved: the card or the folder may be full.',0DH,0AH,0
        LBR     FAILST

; ==== the list on the whole screen
SCREEN: SEP     R4
        DW      BUILDV
        LOAD    RD, OMODE
        LDI     1
        STR     RD
        SEP     R4
        DW      PIN
        DB      1BH,'[0m',1BH,'[?25l',1BH,'[2J',0
        SEP     R4
        DW      FIXTOP
        SEP     R4
        DW      DRAWALL
        LDI     24
        SEP     R4
        DW      GOTO
        SEP     R4
        DW      PIN
        DB      'Space done  A add  E edit  T date  U urgent  D del  C clear  F show  Esc quit',0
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
        SEP     R4
        DW      RKEY
        LOAD    RD, MSGON       ; a message: gone at the next key
        LDN     RD
        LBZ     KL1
        LDI     0
        STR     RD
        SEP     R4
        DW      CLRMSG
KL1:    LOAD    RD, KEY
        LDN     RD
        SEP     R4
        DW      UPC
        PLO     R7
        XRI     KUP
        LBZ     KUPK
        GLO     R7
        XRI     KDOWN
        LBZ     KDNK
        GLO     R7
        XRI     ' '
        LBZ     KSPACE
        GLO     R7
        XRI     'A'
        LBZ     KADD
        GLO     R7
        XRI     'E'
        LBZ     KEDIT
        GLO     R7
        XRI     'T'
        LBZ     KDATE
        GLO     R7
        XRI     'U'
        LBZ     KURG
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
        XRI     'C'
        LBZ     KCLR
        GLO     R7
        XRI     'F'
        LBZ     KFIND
        GLO     R7
        XRI     1BH
        LBZ     QUIT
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
        LOAD    RC, NV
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
        LBZ     KM2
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
KSPACE: SEP     R4              ; done or not again: the cursor stays where it is (the task moves)
        DW      CURREC
        LBDF    KLOOP
        LDN     RA
        XRI     F_DONE
        STR     RA
        LBR     KCHG
KURG:   SEP     R4              ; urgent or not: the cursor goes with the task
        DW      CURREC
        LBDF    KLOOP
        LDN     RA
        XRI     F_URG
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
        LOAD    RD, TGT
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RB, NEWR
        SEP     R4
        DW      CPYTXT
        LBR     KCHGF
KDATE:  SEP     R4
        DW      CURREC
        LBDF    KLOOP
        SEP     R4
        DW      DT2LB
        SEP     R4
        DW      ASKDATE
        LBDF    KCANC
        LBR     KCHGF
KADD:   LOAD    RD, NREC
        LDN     RD
        XRI     NMAX
        LBNZ    KA1
        LOAD    R8, MFULL
        LBR     KMSG
KA1:    LOAD    RD, LBUF
        LDI     0
        STR     RD
        LOAD    R8, QNEW
        SEP     R4
        DW      GETTEXT
        LBDF    KCANC
        LOAD    RD, NEWR        ; NEWR: no flags, no date yet
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, TGT
        LDI     HIGH(NEWR)
        STR     RD
        INC     RD
        LDI     LOW(NEWR)
        STR     RD
        LOAD    RD, LBUF
        LDI     0
        STR     RD
        SEP     R4
        DW      ASKDATE
        LBDF    KCANC
        LOAD    RD, NREC        ; NEWR -> the next task
        LDN     RD
        SEP     R4
        DW      RECADR
        LOAD    RB, NEWR
        SEP     R4
        DW      CPYREC
        SEP     R4
        DW      ADDORD
        LOAD    RD, NREC
        LDN     RD
        SMI     1
        SEP     R4
        DW      RECADR
        LOAD    RD, TGT
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LBR     KCHGF
KREM:   SEP     R4
        DW      CURREC
        LBDF    KLOOP
        LOAD    R8, QREM
        SEP     R4
        DW      ASKYN
        LBNF    KLOOP
        LOAD    RD, CUR
        LDN     RD
        SEP     R4
        DW      VWP
        SEP     R4
        DW      REMOVE
        LBR     KCHG
KCLR:   SEP     R4
        DW      COUNT
        LOAD    RD, NDONE
        LDN     RD
        LBNZ    KC1
        LOAD    R8, MNODONE
        LBR     KMSG
KC1:    LOAD    R8, QCLR
        SEP     R4
        DW      ASKYN
        LBNF    KLOOP
        SEP     R4
        DW      CLEARD
        LBR     KCHG
KCHGF:  SEP     R4              ; changed: sorted, the cursor on the task TGT
        DW      SORT
        SEP     R4
        DW      BUILDV
        LOAD    RD, TGT
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        SEP     R4
        DW      RECNUM
        SEP     R4
        DW      FOLLOW
        LBR     KCH2
KCHG:   SEP     R4              ; changed: sorted, the cursor where it was
        DW      SORT
        SEP     R4
        DW      BUILDV
KCH2:   LOAD    RD, CHG
        LDI     1
        STR     RD
        SEP     R4
        DW      FIXTOP
        SEP     R4
        DW      DRAWALL
        LBR     KLOOP
KFIND:  LOAD    RD, LBUF        ; F: which to show
        LDI     0
        STR     RD
        LOAD    RD, GLMAX
        LDI     21
        STR     RD
        LOAD    R8, QSHOW
KF1:    SEP     R4
        DW      GETLINE
        LBDF    KCANC
        LOAD    RF, LBUF
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     KF5
        SEP     R4
        DW      FPARSE
        LBNF    KF2
        LOAD    R8, QSHOW2
        LBR     KF1
KF2:    LOAD    RA, LBUF        ; FTXT = what was typed
        LOAD    RD, FTXT
KF3:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    KF3
        LBR     KF8
KF5:    LOAD    RD, FON         ; Enter alone: all of them
        LDI     0
        STR     RD
KF8:    SEP     R4
        DW      CLRMSG
        SEP     R4
        DW      BUILDV
        LOAD    RD, CUR
        LDI     0
        STR     RD
        INC     RD
        STR     RD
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
        DW      SAVELIST
        LBNF    QT4
        LOAD    RD, QFAIL       ; it failed: a second Esc quits all the same
        LDN     RD
        LBNZ    QT6
        LDI     1
        STR     RD
        LOAD    R8, MNOSAVE
        LBR     KMSG
QT4:    LOAD    RD, SAVED
        LDI     1
        STR     RD
QT5:    SEP     R4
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
        DW      SUMMARY
        SEP     R4
        DW      PIN
        DB      '.',0DH,0AH,0
        LBR     K_MAIN
QT6:    SEP     R4
        DW      PIN
        DB      1BH,'[?25h',1BH,'[2J',1BH,'[H','Not saved.',0DH,0AH,0
        LBR     FAILST
QSHOW:  DB      'Show: today tomorrow week nextweek month overdue undone +n dates: ',0
QSHOW2: DB      'Try: today tomorrow week nextweek month overdue undone +n: ',0
QTASK:  DB      'Task: ',0
QNEW:   DB      'New task: ',0
QDATE:  DB      'Due date (Enter: none): ',0
QBADD:  DB      'Not a date - YYYY-MM-DD, MM-DD, T or +n (Enter: none): ',0
QREM:   DB      'Remove this task? Y/N ',0
QCLR:   DB      'Clear the done tasks? Y/N ',0
MFULL:  DB      'The list is full (50 tasks): C clears the done ones.',0
MNODONE: DB     'No done tasks to clear.',0
MSAVING: DB     'Saving ...',0
MNOSAVE: DB     'Not saved: the card or the folder may be full. Esc again quits all the same.',0
DEFNM:  DB      '/TODO.TXT',0
DOTTXT: DB      '.TXT',0

; ---- the screen's parts
; DRAWALL: the top line and the list
DRAWALL: SEP    R4
        DW      HEADER
; DRAWLIST: the list's rows
DRAWLIST: LDI   0
        PLO     R9
DL1:    GLO     R9
        SEP     R4
        DW      DRAWROW
        INC     R9
        GLO     R9
        XRI     NROWS
        LBNZ    DL1
        SEP     R5
; TOPREL: D = a place in the list -> D = its row on the screen (0 = the first)
TOPREL: STR     R2
        LOAD    RD, TOP
        LDN     RD
        SD
        SEP     R5
; DRAWROW: the list's row D (0-19) drawn (R7 R8 RA-RD RF used)
DRAWROW: PLO    R7
        SMI     NROWS           ; (one past the screen: nothing)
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
        LOAD    RD, NV
        LDN     RD
        STR     R2
        GHI     R7
        SM
        LBNF    DR2
        GLO     R7              ; past the end: empty (the first row of an empty list says so)
        LBNZ    DR8
        LOAD    RD, NV
        LDN     RD
        LBNZ    DR8
        LOAD    RD, FON
        LDN     RD
        LBZ     DR1
        SEP     R4
        DW      PIN
        DB      '  Nothing due then: F and Enter show them all.',0
        LBR     DR8
DR1:    SEP     R4
        DW      PIN
        DB      '  Nothing to do: A adds a task.',0
        LBR     DR8
DR2:    LOAD    RD, CUR
        LDN     RD
        STR     R2
        GHI     R7
        XOR
        LBNZ    DR3
        SEP     R4
        DW      PIN
        DB      '> ',0
        LBR     DR4
DR3:    SEP     R4
        DW      PIN
        DB      '  ',0
DR4:    GHI     R7
        SEP     R4
        DW      VWP
        SEP     R4
        DW      ORDP
        LDN     RD
        SEP     R4
        DW      RECADR
        SEP     R4
        DW      PTASK
DR8:    LBR     EOL
DR9:    SEP     R5
; HEADER: the top line: TODO, the list's name, the counts, today
HEADER: LDI     1
        SEP     R4
        DW      GOTO
        SEP     R4
        DW      PIN
        DB      1BH,'[7m TODO ',1BH,'[0m  ',0
        LOAD    R8, LNAME
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      '   ',0
        SEP     R4
        DW      SUMMARY
        SEP     R4
        DW      EOL
        LDI     2               ; row 2: what is shown
        SEP     R4
        DW      GOTO
        LOAD    RD, FON
        LDN     RD
        LBZ     HD0
        SEP     R4
        DW      PIN
        DB      '  Showing: ',1BH,'[1m',0
        LOAD    R8, FTXT
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      1BH,'[0m   (F and Enter: all)',0
HD0:    SEP     R4
        DW      EOL
        LOAD    RD, HAVET
        LDN     RD
        LBZ     HD9
        SEP     R4
        DW      PIN
        DB      1BH,'[1;61H',0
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
        SEP     R4
        DW      PDATE3
HD9:    SEP     R5
; SHOWMSG: the text at R8 on the message row, until the next key. CLRMSG: that row emptied
SHOWMSG: LDI    23
        SEP     R4
        DW      GOTO
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      EOL
        LOAD    RD, MSGON
        LDI     1
        STR     RD
        SEP     R5
CLRMSG: LDI     23
        SEP     R4
        DW      GOTO
        LBR     EOL
; ASKYN: the question at R8; DF = 1: Y
ASKYN:  SEP     R4
        DW      SHOWMSG
        SEP     R4
        DW      RKEY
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
        LBZ     AY1
        ADI     0               ; DF = 0 (XRI leaves DF as it was)
        SEP     R5
AY1:    SMI     0               ; DF = 1
        SEP     R5
; GETTEXT: a task's text asked (the question at R8, LBUF to start with) -> NEWR's text. DF = 1: Esc, or nothing
GETTEXT: LOAD   RD, GLMAX
        LDI     TMAX
        STR     RD
        SEP     R4
        DW      GETLINE
        LBDF    GT9
        LOAD    RF, LBUF
        SEP     R4
        DW      K_SKIPSP
        LOAD    RA, NEWR
        SEP     R4
        DW      COPYTXT
        LBZ     GT8
        ADI     0
        SEP     R5
GT8:    SMI     0
GT9:    SEP     R5
; ASKDATE: the due date of the task at TGT asked (LBUF to start with). Enter alone: no date. DF = 1: Esc
ASKDATE: LOAD   RD, GLMAX
        LDI     10
        STR     RD
        LOAD    R8, QDATE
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
        LBDF    AD4
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBNZ    AD4
        SEP     R4
        DW      TGTRA
        SEP     R4
        DW      SETDATE
        LBR     AD8
AD4:    LOAD    R8, QBADD
        LBR     AD0
AD5:    SEP     R4              ; none
        DW      TGTRA
        LDN     RA
        ANI     0FFH - F_DATE
        STR     RA
        INC     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        INC     RA
        STR     RA
AD8:    ADI     0
AD9:    SEP     R5
TGTRA:  LOAD    RD, TGT
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        SEP     R5
; GETLINE: the question at R8 on the message row, then a line typed after what LBUF holds: Backspace, Enter
;          (DF = 0) or Esc (DF = 1). R7 the end of it (LBUF page-relative: R7.0 - $80 = its length).
GETLINE: LDI    23
        SEP     R4
        DW      GOTO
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
        DW      RKEY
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
; TXT2LB: the text of the task at RA -> LBUF. DT2LB: its date ("2026-12-05", or nothing) -> LBUF. TGT = RA.
TXT2LB: SEP     R4
        DW      SETTGT
        GLO     RA
        ADI     4
        PLO     R8
        GHI     RA
        PHI     R8
        LOAD    RD, LBUF
TL1:    LDA     R8
        STR     RD
        INC     RD
        LBNZ    TL1
        SEP     R5
DT2LB:  SEP     R4
        DW      SETTGT
        LOAD    R9, LBUF
        LDN     RA
        ANI     F_DATE
        LBZ     DB9
        LOAD    RD, OMODE       ; printed into LBUF
        LDI     2
        STR     RD
        GLO     RA
        ADI     1
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      PDATE3
        LOAD    RD, OMODE
        LDI     1
        STR     RD
DB9:    LDI     0
        STR     R9
        SEP     R5
SETTGT: LOAD    RD, TGT
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        SEP     R5
; CURREC: RA (and TGT) = the task at the cursor; DF = 1: the list is empty
CURREC: LOAD    RD, NV
        LDN     RD
        LBZ     CR8
        LOAD    RD, CUR
        LDN     RD
        SEP     R4
        DW      VWP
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
; FIXTOP: CUR inside the list, TOP so that CUR is on the screen and the screen is as full as it can be
FIXTOP: LOAD    RD, NV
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
        LBDF    FX2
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
        LBDF    FX3
        GLO     R7
        STR     RD
FX3:    LOAD    RD, TOP
        LDN     RD
        ADI     NROWS
        STR     R2
        GLO     R7
        SM                      ; CUR - (TOP + 20)
        LBNF    FX4
        GLO     R7
        SMI     NROWS - 1
        STR     RD
FX4:    LOAD    RD, NV          ; TOP <= N - 20 (0 if that is less)
        LDN     RD
        SMI     NROWS
        LBDF    FX5
        LDI     0
FX5:    PLO     R8
        LOAD    RD, TOP
        LDN     RD
        STR     R2
        GLO     R8
        SM
        LBDF    FX9
        GLO     R8
        STR     RD
FX9:    SEP     R5
; FOLLOW: CUR = where task number D is in the list
FOLLOW: PLO     R7
        LDI     0
        PLO     R8
FO1:    LOAD    RD, NV
        LDN     RD
        STR     R2
        GLO     R8
        SM
        LBDF    FO9
        GLO     R8
        SEP     R4
        DW      VWP
        SEP     R4
        DW      ORDP
        LDN     RD
        STR     R2
        GLO     R7
        XOR
        LBZ     FO8
        INC     R8
        LBR     FO1
FO8:    LOAD    RD, CUR
        GLO     R8
        STR     RD
FO9:    SEP     R5

; ==== which to show: all, or those due then (FON)
; VWP: D = a place in the view -> D = its place in the list (VW)
VWP:    ADI     LOW(VW)
        PLO     RD
        LDI     HIGH(VW)
        ADCI    0
        PHI     RD
        LDN     RD
        SEP     R5
; BUILDV: VW NV = the places in the list to show: all of them; or (FON) those not done that are due FLO-FHI,
;         and first (FOVR) those overdue. (R7 R9 RA RC RD used)
BUILDV: LOAD    RD, NV
        LDI     0
        STR     RD
        LOAD    RD, FON
        LDN     RD
        LBNZ    BV2
        PLO     R7              ; all
BV1:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        LBDF    BV9
        GLO     R7
        SEP     R4
        DW      VWADD
        INC     R7
        LBR     BV1
BV2:    LDI     0               ; R9.0 = the pass: 0 the overdue ones, 1 those in the range
        PLO     R9
BV3:    LDI     0
        PLO     R7
BV4:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        LBDF    BV8
        GLO     R7
        SEP     R4
        DW      ORDP
        LDN     RD
        SEP     R4
        DW      RECADR
        LDN     RA              ; not done, with a date (undone: with or without one)
        ANI     F_DONE
        LBNZ    BV7
        LDN     RA
        ANI     F_DATE
        LBNZ    BVD
        LOAD    RD, FUND        ; no date: only for undone, in pass 1
        LDN     RD
        LBZ     BV7
        GLO     R9
        LBZ     BV7
        LBR     BV6
BVD:        SEP     R4
        DW      DSTATE
        XRI     2
        LBNZ    BV5
        LOAD    RD, FOVR        ; overdue: in pass 0 if FOVR, else never in pass 1
        LDN     RD
        LBZ     BV5
        GLO     R9
        LBNZ    BV7
        LBR     BV6
BV5:    GLO     R9              ; in the range: pass 1
        LBZ     BV7
        LOAD    RD, FUND        ; (undone: no range)
        LDN     RD
        LBNZ    BV6
        GLO     RA              ; FLO <= its date
        ADI     1
        PLO     RC
        GHI     RA
        PHI     RC
        LOAD    RD, FLO
        SEP     R4
        DW      DCMP
        LBNF    BV7
        GLO     RA              ; its date <= FHI
        ADI     1
        PLO     RD
        GHI     RA
        PHI     RD
        LOAD    RC, FHI
        SEP     R4
        DW      DCMP
        LBNF    BV7
BV6:    GLO     R7
        SEP     R4
        DW      VWADD
BV7:    INC     R7
        LBR     BV4
BV8:    INC     R9
        GLO     R9
        XRI     2
        LBNZ    BV3
BV9:    SEP     R5
VWADD:  STXD                    ; D -> the view's end
        LOAD    RD, NV
        LDN     RD
        ADI     1
        STR     RD
        SMI     1
        SEP     R4
        DW      VWP             ; (RD = VW + it)
        IRX
        LDX
        STR     RD
        SEP     R5
; DCMP: the date at RC against the one at RD (YY MM DD): DF = 1 if RC's is the same or later (RC RD moved)
DCMP:   LDI     3
        PLO     RB
DC1:    LDA     RD
        STR     R2
        LDA     RC
        SM
        LBNZ    DC9
        DEC     RB
        GLO     RB
        LBNZ    DC1
        SMI     0               ; the same: DF = 1
DC9:    SEP     R5
; FPARSE: when, at RF -> FLO FHI FOVR, FON = 1. DF = 1: not understood. today, tomorrow, week (today to
;         Sunday), nextweek (Monday to Sunday), month (today to its end), overdue, +n (today and n days on),
;         a date, or two dates (that day, or from one to the other). Overdue tasks are shown too, first.
FPARSE: LOAD    RD, FOVR
        LDI     1
        STR     RD
        LOAD    RD, FUND
        LDI     0
        STR     RD
        SEP     R4
        DW      KWMATCH
        LBZ     FP5
        PLO     R7              ; a word: 1 tomorrow 2 nextweek 3 week 4 month 5 overdue 6 undone
        XRI     6
        LBNZ    FP0
        LOAD    RD, FUND        ; undone: every task not done (no clock needed)
        LDI     1
        STR     RD
        LBR     FPOK
FP0:        LOAD    RD, HAVET       ; (all need the clock)
        LDN     RD
        LBZ     FPBAD
        GLO     R7
        XRI     5
        LBNZ    FP1
        LOAD    RD, FLO         ; overdue: FLO > FHI, so only the overdue ones
        LDI     0FFH
        STR     RD
        LOAD    RD, FHI
        LDI     0
        STR     RD
        LBR     FPOK
FP1:    SEP     R4
        DW      TODAY
        GLO     R7
        XRI     4
        LBNZ    FP2
        SEP     R4              ; month: today to the month's last day
        DW      SETLO
        SEP     R4
        DW      MLEN
        PLO     RC
        LOAD    RD, PD
        GLO     RC
        STR     RD
        LBR     FPHI
FP2:    GLO     R7
        XRI     1
        LBNZ    FP3
        LOAD    RD, 1           ; tomorrow
        LBR     FPDAY
FP3:    SEP     R4              ; week, nextweek: the days to Sunday = (7 - weekday) mod 7 (WDAY: today's)
        DW      SETLO
        GLO     RF
        STXD
        GHI     RF
        STXD
        SEP     R4
        DW      WDAY
        PLO     RC
        IRX
        LDXA
        PHI     RF
        LDX
        PLO     RF
        GLO     RC
        LBZ     FP31
        SDI     7
FP31:   PLO     RD
        LDI     0
        PHI     RD
        GLO     R7
        XRI     3
        LBZ     FPADD           ; week: today to Sunday
        INC     RD              ; nextweek: Monday to Sunday
        SEP     R4
        DW      ADDDAYS
        LBDF    FPBAD
        SEP     R4
        DW      SETLO
        LOAD    RD, 6
        LBR     FPADD
FPDAY:  SEP     R4              ; RD days on: that day alone (LO = HI)
        DW      ADDDAYS
        LBDF    FPBAD
        SEP     R4
        DW      SETLO
        LBR     FPHI
FPADD:  SEP     R4              ; LO already set: RD days on is HI
        DW      ADDDAYS
        LBDF    FPBAD
FPHI:   SEP     R4
        DW      SETHI
FPOK:   SEP     R4              ; nothing more
        DW      K_SKIPSP
        LDN     RF
        LBNZ    FPBAD
        LOAD    RD, FON
        LDI     1
        STR     RD
        ADI     0
        SEP     R5
FP5:    LDN     RF              ; +n: today and n days on
        XRI     '+'
        LBNZ    FP6
        LOAD    RD, HAVET
        LDN     RD
        LBZ     FPBAD
        INC     RF
        SEP     R4
        DW      DECNUM
        LBDF    FPBAD
        SEP     R4
        DW      WORDEND
        LBNF    FPBAD
        SEP     R4
        DW      TODAY
        SEP     R4
        DW      SETLO
        LBR     FPADD
FP6:    SEP     R4              ; a date ...
        DW      PARSEDT
        LBDF    FPBAD
        SEP     R4
        DW      SETLO
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     FPHI
        SEP     R4              ; ... and another
        DW      PARSEDT
        LBDF    FPBAD
        LBR     FPHI
FPBAD:  LDI     1
        SHR
        SEP     R5
SETLO:  LOAD    RA, FLO         ; FLO / FHI = PY PM PD (RA RC used; RD kept)
        LBR     SETX
SETHI:  LOAD    RA, FHI
SETX:   LOAD    RC, PY
        LDA     RC
        STR     RA
        INC     RA
        LDA     RC
        STR     RA
        INC     RA
        LDN     RC
        STR     RA
        SEP     R5
; KWMATCH: a word at RF from KWTAB (any case, the whole word): D = its number (1 ..), RF past it; D = 0: none
KWMATCH: LOAD   R8, KWTAB
        LDI     1
        PLO     R7
KW1:    LDN     R8
        LBZ     KW9
        GHI     RF
        PHI     R9
        GLO     RF
        PLO     R9
KW2:    LDN     R8
        LBZ     KW5
        LDA     R9
        SEP     R4
        DW      UPC
        STR     R2
        LDA     R8
        XOR
        LBZ     KW2
KW3:    LDA     R8              ; not this one: the next
        LBNZ    KW3
        INC     R7
        LBR     KW1
KW5:    INC     R8              ; all of it: and the word ends there?
        LDN     R9
        LBZ     KW6
        XRI     ' '
        LBZ     KW6
        INC     R7
        LBR     KW1
KW6:    GHI     R9
        PHI     RF
        GLO     R9
        PLO     RF
        GLO     R7
        SEP     R5
KW9:    LDI     0
        SEP     R5
KWTAB:  DB      'TOMORROW',0,'NEXTWEEK',0,'WEEK',0,'MONTH',0,'OVERDUE',0,'UNDONE',0,0

; ==== the list in memory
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
; CPYREC: the 64 bytes at RB -> RA. CPYTXT: the text at RB + 4 -> RA + 4 (RA RB kept)
CPYREC: LDI     0
        LSKP
CPYTXT: LDI     4
        PLO     RC
        GLO     RB
        STR     R2
        GLO     RC
        ADD
        PLO     R8
        GHI     RB
        ADCI    0
        PHI     R8
        GLO     RA
        STR     R2
        GLO     RC
        ADD
        PLO     R9
        GHI     RA
        ADCI    0
        PHI     R9
        GLO     RC
        SDI     RECSZ
        PLO     RC
CP1:    LDA     R8
        STR     R9
        INC     R9
        DEC     RC
        GLO     RC
        LBNZ    CP1
        SEP     R5
; SETDATE: the date PY PM PD -> the task at RA
SETDATE: LDN    RA
        ORI     F_DATE
        STR     RA
        GLO     RA
        PLO     R8
        GHI     RA
        PHI     R8
        INC     R8
        LOAD    RD, PY
        LDA     RD
        STR     R8
        INC     R8
        LDA     RD
        STR     R8
        INC     R8
        LDN     RD
        STR     R8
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
; CMPREC: DF = 1 if the task at RA comes after the one at RB: (flags & 7) XOR 3 (done, not urgent, no date),
;         then YY MM DD. R8 R9 RC used.
CMPREC: LDN     RB
        ANI     7
        XRI     3
        STR     R2
        LDN     RA
        ANI     7
        XRI     3
        SM
        LBNZ    CM9
        GLO     RA
        PLO     R8
        GHI     RA
        PHI     R8
        GLO     RB
        PLO     R9
        GHI     RB
        PHI     R9
        INC     R8
        INC     R9
        LDI     3
        PLO     RC
CM1:    LDA     R9
        STR     R2
        LDA     R8
        SM
        LBNZ    CM9
        DEC     RC
        GLO     RC
        LBNZ    CM1
        ADI     0               ; the same: DF = 0
CM9:    SEP     R5
; REMOVE: the task at place D in the list removed (the last task moved into its room)
REMOVE: PLO     R7              ; R7.0 = the place
        SEP     R4
        DW      ORDP
        LDN     RD
        PHI     R7              ; R7.1 = the task's number
        LOAD    RC, NREC
        LDN     RC
        SMI     1
        STR     RC
        PLO     R8              ; R8.0 = the new N = the last task's number
        GLO     R7
        SEP     R4
        DW      ORDP
        GLO     R8              ; the places after it, one back
        STR     R2
        GLO     R7
        SD
        PLO     R9
RM1:    GLO     R9
        LBZ     RM2
        INC     RD
        LDN     RD
        DEC     RD
        STR     RD
        INC     RD
        DEC     R9
        LBR     RM1
RM2:    GLO     R8              ; R7.0 = the last task's number (CPYREC uses R8)
        PLO     R7
        GHI     R7              ; the last task: moved into its room
        STR     R2
        GLO     R7
        XOR
        LBZ     RM9
        GLO     R7
        SEP     R4
        DW      RECADR
        GHI     RA
        PHI     RB
        GLO     RA
        PLO     RB
        GHI     R7
        SEP     R4
        DW      RECADR
        SEP     R4
        DW      CPYREC
        LDI     0               ; ... and its place in the list says so
        PLO     R9
RM3:    GLO     R7
        STR     R2
        GLO     R9
        SM
        LBDF    RM9
        GLO     R9
        SEP     R4
        DW      ORDP
        LDN     RD
        STR     R2
        GLO     R7
        XOR
        LBNZ    RM4
        GHI     R7
        STR     RD
RM4:    INC     R9
        LBR     RM3
RM9:    SEP     R5
; CLEARD: the done tasks removed; NCLR = how many
CLEARD: LOAD    RD, NREC
        LDN     RD
        PLO     R7
        LOAD    RD, CLRP        ; CLRP = the place after the one to look at
        GLO     R7
        STR     RD
CL1:    LOAD    RD, CLRP
        LDN     RD
        LBZ     CL9
        SMI     1
        STR     RD
        SEP     R4
        DW      ORDP
        LDN     RD
        SEP     R4
        DW      RECADR
        LDN     RA
        ANI     F_DONE
        LBZ     CL1
        LOAD    RD, NCLR
        LDN     RD
        ADI     1
        STR     RD
        LOAD    RD, CLRP
        LDN     RD
        SEP     R4
        DW      REMOVE
        LBR     CL1
CL9:    SEP     R5
; COUNT: NOPEN NDONE NOVER
COUNT:  LOAD    RD, NOPEN
        LDI     0
        STR     RD
        INC     RD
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
        LDN     RA
        ANI     F_DONE
        LBZ     CO2
        LOAD    RD, NDONE
        LBR     CO4
CO2:    LOAD    RD, NOPEN
        SEP     R4
        DW      INC8
        SEP     R4
        DW      DSTATE
        XRI     2
        LBNZ    CO5
        LOAD    RD, NOVER
CO4:    SEP     R4
        DW      INC8
CO5:    INC     R7
        LBR     CO1
CO9:    SEP     R5
INC8:   LDN     RD
        ADI     1
        STR     RD
        SEP     R5
; DSTATE: the task at RA, not done and with a date: D (and DST) = 1 today, 2 overdue, 3 later; 0: none (or no
;         clock). RC RD used.
DSTATE: LOAD    RD, HAVET
        LDN     RD
        LBZ     DS0
        LDN     RA
        ANI     F_DONE + F_DATE
        XRI     F_DATE
        LBNZ    DS0
        GLO     RA
        ADI     1
        PLO     RC
        GHI     RA
        PHI     RC
        LOAD    RD, TY
        LDA     RD
        STR     R2
        LDA     RC
        SM
        LBNZ    DS5
        LDA     RD
        STR     R2
        LDA     RC
        SM
        LBNZ    DS5
        LDA     RD
        STR     R2
        LDA     RC
        SM
        LBNZ    DS5
        LDI     1
        LBR     DS9
DS5:    LBDF    DS6
        LDI     2
        LBR     DS9
DS6:    LDI     3
        LBR     DS9
DS0:    LDI     0
DS9:    PLO     RC
        LOAD    RD, DST
        GLO     RC
        STR     RD
        SEP     R5

; ==== reading and writing the list
; LOADLIST: the file (FN11 in WDIR) -> the tasks. None there: an empty list.
LOADLIST: LOAD  RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBDF    LL9
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    BADNM           ; a folder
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
        LOAD    RF, FBUF
LL1:    LDN     RF              ; a line
        LBZ     LL9
        LOAD    RD, NREC        ; (a 51st, past the end: in FBUF's room, already read)
        LDN     RD
        SEP     R4
        DW      RECADR
        GLO     RA              ; the task cleared
        PLO     R8
        GHI     RA
        PHI     R8
        LDI     RECSZ
        PLO     RC
LL2:    LDI     0
        STR     R8
        INC     R8
        DEC     RC
        GLO     RC
        LBNZ    LL2
        SEP     R4
        DW      SKIPWS
        LDN     RF              ; "[x]" or "[ ]"
        XRI     '['
        LBNZ    LL4
        INC     RF
        LDA     RF
        PLO     RB
        LDN     RF
        XRI     ']'
        LBZ     LL3
        DEC     RF
        DEC     RF
        LBR     LL4
LL3:    INC     RF
        GLO     RB
        XRI     ' '
        LBZ     LL31
        LDN     RA
        ORI     F_DONE
        STR     RA
LL31:   SEP     R4
        DW      SKIPWS
LL4:    LOAD    RD, STRICT      ; a date: YYYY-MM-DD only
        LDI     1
        STR     RD
        SEP     R4
        DW      PARSEDT
        LBDF    LL41
        SEP     R4              ; (PARSEDT uses RA)
        DW      NRECA
        SEP     R4
        DW      SETDATE
        SEP     R4
        DW      SKIPWS
        LBR     LL5
LL41:   SEP     R4
        DW      NRECA
LL5:    LOAD    RD, STRICT
        LDI     0
        STR     RD
        LDN     RF              ; "!" alone: urgent
        XRI     '!'
        LBNZ    LL6
        INC     RF
        SEP     R4
        DW      WORDEND
        LBDF    LL51
        DEC     RF
        LBR     LL6
LL51:   LDN     RA
        ORI     F_URG
        STR     RA
        SEP     R4
        DW      SKIPWS
LL6:    SEP     R4              ; the text (none: no task)
        DW      COPYTXT
        LBZ     LL7
        LOAD    RD, NREC
        LDN     RD
        XRI     NMAX
        LBZ     TOOMANY
        SEP     R4
        DW      ADDORD
LL7:    LDN     RF              ; to the next line
        LBZ     LL9
        LDA     RF
        XRI     0AH
        LBNZ    LL7
        LBR     LL1
LL9:    SEP     R5
NRECA:  LOAD    RD, NREC        ; RA = task NREC
        LDN     RD
        LBR     RECADR
TOOBIG: SEP     R4
        DW      PIN
        DB      'That list is too big for memory.',0DH,0AH,0
        LBR     FAILST
TOOMANY: SEP    R4
        DW      PIN
        DB      'That list has more than 50 tasks.',0DH,0AH,0
        LBR     FAILST
RDFAIL: SEP     R4
        DW      PIN
        DB      'The list could not be read.',0DH,0AH,0
        LBR     FAILST
; SAVELIST: the list written to FBUF and saved (K_SAVER, in the list's folder). DF = 1: not saved.
SAVELIST: LOAD  RD, OMODE
        LDN     RD
        PLO     RC
        LDI     2
        STR     RD
        LOAD    RD, SVOM
        GLO     RC
        STR     RD
        LOAD    RD, PFORM
        LDI     1
        STR     RD
        LOAD    R9, FBUF
        LDI     0
        PLO     R7
SL1:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        LBDF    SL5
        GLO     R7
        SEP     R4
        DW      ORDP
        LDN     RD
        SEP     R4
        DW      RECADR
        SEP     R4
        DW      PTASK
        INC     R7
        LBR     SL1
SL5:    LOAD    RD, PFORM
        LDI     0
        STR     RD
        LOAD    RD, SVOM
        LDN     RD
        PLO     RC
        LOAD    RD, OMODE
        GLO     RC
        STR     RD
        GLO     R9              ; RC = the bytes
        SMI     LOW(FBUF)
        PLO     RC
        GHI     R9
        SMBI    HIGH(FBUF)
        PHI     RC
        LOAD    RD, MYDIR       ; WDIR = the list's folder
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
        SEP     R5

; ==== a task's words
; COPYTXT: the text at RF -> RA + 4: TMAX characters at most (the rest passed over), to a 0, CR or LF (RF left
;          there); a Tab is a space, other control characters left out, spaces at the end too. D = its length.
COPYTXT: GLO    RA
        ADI     4
        PLO     R8
        GHI     RA
        ADCI    0
        PHI     R8
        LDI     0
        PLO     RC
CT1:    LDN     RF
        LBZ     CT8
        XRI     0AH
        LBZ     CT8
        LDN     RF
        XRI     0DH
        LBZ     CT8
        LDA     RF
        PLO     RB
        XRI     09H
        LBNZ    CT2
        LDI     ' '
        PLO     RB
CT2:    GLO     RB
        SMI     20H
        LBNF    CT1
        GLO     RB
        XRI     7FH
        LBZ     CT1
        GLO     RC
        XRI     TMAX
        LBZ     CT1
        GLO     RB
        STR     R8
        INC     R8
        INC     RC
        LBR     CT1
CT8:    GLO     RC              ; spaces at the end left out
        LBZ     CT9
        DEC     R8
        LDN     R8
        INC     R8
        XRI     ' '
        LBNZ    CT9
        DEC     R8
        DEC     RC
        LBR     CT8
CT9:    LDI     0
        STR     R8
        GLO     RC
        SEP     R5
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

; ==== printing: to the output (OMODE 0), the screen through the UART (1), FBUF at R9 (2), the screen (3)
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
        LBR     TXB
PC2:    GLO     RF
        STR     R9
        INC     R9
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
; SUMMARY: "3 to do, 2 done, 1 overdue"
SUMMARY: SEP    R4
        DW      COUNT
        LOAD    RD, NOPEN
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' to do, ',0
        LOAD    RD, NDONE
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' done',0
        LOAD    RD, NOVER
        LDN     RD
        LBZ     SU9
        SEP     R4
        DW      PIN
        DB      ', ',0
        LOAD    RD, NOVER
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' overdue',0
SU9:    SEP     R5
; PTASK: the task at RA: "[x] 2026-12-05 ! text". PFORM 0: in columns (the date's room kept; on the screen
;        an overdue date in reverse video, today's bold; to the output "(overdue)" / "(today)" after it).
;        PFORM 1: as in the file, CR LF after it. (R8 RB-RD RF used; RA kept)
PTASK:  LOAD    RD, DST
        LDI     0
        STR     RD
        SEP     R4
        DW      PIN
        DB      '[',0
        LDN     RA
        ANI     F_DONE
        LBZ     PT1
        LDI     'x'
        LBR     PT2
PT1:    LDI     ' '
PT2:    SEP     R4
        DW      PUTC
        SEP     R4
        DW      PIN
        DB      '] ',0
        LDN     RA
        ANI     F_DATE
        LBZ     PT6
        SEP     R4
        DW      DSTATE
        LOAD    RD, OMODE       ; on the screen: overdue reverse, today bold
        LDN     RD
        XRI     1
        LBNZ    PT4
        LOAD    RD, DST
        LDN     RD
        XRI     2
        LBNZ    PT3
        SEP     R4
        DW      PIN
        DB      1BH,'[7m',0
        LBR     PT4
PT3:    LDN     RD
        XRI     1
        LBNZ    PT4
        SEP     R4
        DW      PIN
        DB      1BH,'[1m',0
PT4:    GLO     RA
        ADI     1
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      PDATE3
        LOAD    RD, OMODE
        LDN     RD
        XRI     1
        LBNZ    PT5
        SEP     R4
        DW      PIN
        DB      1BH,'[0m',0
PT5:    SEP     R4
        DW      PIN
        DB      ' ',0
        LBR     PT7
PT6:    LOAD    RD, PFORM
        LDN     RD
        LBNZ    PT7
        SEP     R4
        DW      PIN
        DB      '           ',0
PT7:    LDN     RA
        ANI     F_URG
        LBZ     PT8
        SEP     R4
        DW      PIN
        DB      '! ',0
        LBR     PT9
PT8:    LOAD    RD, PFORM
        LDN     RD
        LBNZ    PT9
        SEP     R4
        DW      PIN
        DB      '  ',0
PT9:    GLO     RA
        ADI     4
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      TSTR
        LOAD    RD, PFORM
        LDN     RD
        LBNZ    PTF
        LOAD    RD, OMODE       ; to the output: (overdue) (today)
        LDN     RD
        LBNZ    PTX
        LOAD    RD, DST
        LDN     RD
        XRI     2
        LBNZ    PTA
        SEP     R4
        DW      PIN
        DB      '  (overdue)',0
        LBR     PTX
PTA:    LDN     RD
        XRI     1
        LBNZ    PTX
        SEP     R4
        DW      PIN
        DB      '  (today)',0
PTX:    SEP     R5
PTF:    LBR     CRLF

; ---- the terminal (LTCALC's): the UART directly; a key that comes while sending goes into the ring
TXB:    PLO     RF
TX1:    LDI     15H             ; the status: a key in?
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        ANI     01H
        LBZ     TX2
        LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        SEP     R4
        DW      PUSHK
        LBR     TX1
TX2:    LDN     R2              ; free to send?
        ANI     20H
        LBZ     TX1
        LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        GLO     RF
        STR     R2
        OUT     DATPORT
        DEC     R2
        SEP     R5
; RXPOLL: a key that came -> the ring (RD RF used)
RXPOLL: LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        ANI     01H
        LBZ     RXP9
        LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        LBR     PUSHK
RXP9:   SEP     R5
; PUSHK: D -> the ring (dropped when it is full). RD RF.1 used.
PUSHK:  PHI     RF
        LOAD    RD, RTAIL
        LDN     RD
        ADI     1
        ANI     7FH
        STR     R2
        DEC     RD
        LDN     RD              ; = RHEAD: full
        XOR
        LBZ     PK9
        INC     RD
        LDN     RD
        PLO     RD
        LDI     HIGH(RING)
        PHI     RD
        GHI     RF
        STR     RD
        LOAD    RD, RTAIL
        LDN     R2
        STR     RD
PK9:    SEP     R5
; POPK: DF = 1 and D = the oldest key in the ring; DF = 0: none
POPK:   LOAD    RD, RHEAD
        LDA     RD
        STR     R2
        LDN     RD
        XOR
        LBZ     PP9
        LDN     R2
        PLO     RD
        LDI     HIGH(RING)
        PHI     RD
        LDN     RD
        PHI     RF
        LOAD    RD, RHEAD
        LDN     RD
        ADI     1
        ANI     7FH
        STR     RD
        GHI     RF
        SMI     0               ; DF = 1
        GHI     RF
        SEP     R5
PP9:    ADI     0               ; DF = 0
        SEP     R5
; GETK: D = the next key (waits)
GETK:   SEP     R4
        DW      POPK
        LBDF    GK9
        SEP     R4
        DW      RXPOLL
        LBR     GETK
GK9:    SEP     R5
; ESCW: the next key if it comes soon (a sequence's next byte): DF = 1, D. DF = 0: none (~70 ms). R9 used.
ESCW:   LOAD    R9, 150
EW1:    SEP     R4
        DW      POPK
        LBDF    EW9
        SEP     R4
        DW      RXPOLL
        DEC     R9
        GLO     R9
        LBNZ    EW1
        GHI     R9
        LBNZ    EW1
        LDI     0
        SHR
EW9:    SEP     R5
; RKEY: KEY = the next key: an arrow is KUP-KLEFT, Delete 7FH, a lone Esc 1BH, any other sequence 0.
RKEY:   SEP     R4
        DW      GETK
        PLO     RC
        XRI     1BH
        LBNZ    RK8
        SEP     R4
        DW      ESCW
        LBNF    RK8             ; alone: Esc
        PLO     RB
        XRI     '['
        LBZ     RK2
        GLO     RB
        XRI     'O'
        LBZ     RK2
RK0:    LDI     0
        PLO     RC
        LBR     RK8
RK2:    SEP     R4
        DW      ESCW
        LBNF    RK0
        PLO     RB
        LDI     KUP
        PLO     RC
        GLO     RB
        XRI     'A'
        LBZ     RK8
        INC     RC
        GLO     RB
        XRI     'B'
        LBZ     RK8
        INC     RC
        GLO     RB
        XRI     'C'
        LBZ     RK8
        INC     RC
        GLO     RB
        XRI     'D'
        LBZ     RK8
        GLO     RB              ; ESC [ number ~ : Delete is 3
        XRI     '3'
        LBNZ    RK4
        LDI     7FH
        PLO     RC
        LBR     RK5
RK4:    LDI     0
        PLO     RC
RK5:    GLO     RB              ; to the end of the sequence
        SMI     40H
        LBDF    RK8
        SEP     R4
        DW      ESCW
        LBNF    RK8
        PLO     RB
        LBR     RK5
RK8:    LOAD    RD, KEY
        GLO     RC
        STR     RD
        SEP     R5

; ---- the clock: RTCGET, WDAY and their tables, from rtc.inc (only what TODO uses)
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
HAVET:  DS      1               ; 1: there is a clock (TY TM TD)
PY:     DS      1               ; PARSEDT's date: PY PM PD, in this order
PM:     DS      1
PD:     DS      1
PN1:    DS      2
PN2:    DS      1
PSAV:   DS      2
STRICT: DS      1
MODE:   DS      1               ; 0 the screen, 1 -l, 2 -d, 3 -r, 4 -c, 5 add
ARGN:   DS      2
AFL:    DS      1               ; -u or -t given
HAVETX: DS      1               ; text given
SVRF:   DS      2
OMODE:  DS      1
SVOM:   DS      1
PFORM:  DS      1
DST:    DS      1
NREC:   DS      1
CUR:    DS      1               ; CUR TOP, in this order
TOP:    DS      1
OLDC:   DS      1               ; OLDC OLDT, in this order
OLDT:   DS      1
CHG:    DS      1
SAVED:  DS      1
QFAIL:  DS      1
MSGON:  DS      1
KEY:    DS      1
RHEAD:  DS      1               ; RHEAD RTAIL, in this order
RTAIL:  DS      1
NOPEN:  DS      1               ; NOPEN NDONE NOVER, in this order
NDONE:  DS      1
NOVER:  DS      1
NCLR:   DS      1
CLRP:   DS      1
TGT:    DS      2
FON:    DS      1               ; 1: only those due then are shown (FLO-FHI; FOVR: the overdue too)
FOVR:   DS      1
FLO:    DS      3
FHI:    DS      3
NV:     DS      1               ; the view: NV places in the list, VW
GLMAX:  DS      1               ; GETLINE: this many characters at most
MYDIR:  DS      2
FN11:   DS      11
VEND:
        END
