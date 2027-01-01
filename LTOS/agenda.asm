; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; agenda.asm - AGENDA.PRG: events and the days they are on, in a plain text file.
;
;   AGENDA                          a week on the whole screen, from today: arrows, A adds, E edits, D removes, Left and
;                                   Right a week, T today, G a day, ? the keys, ^Q quits (each change is saved at once)
;   AGENDA -t day [time] what       adds one:  -t 01-05 15:00 Dentist    -t weekly Sun 11:00 Church
;   AGENDA -l [from [to]]           the events of a day, or from one to another (not said: seven days from today)
;   AGENDA -c                       takes out the ones that are over (not weekly, monthly or yearly ones)
;
; The file, /AGENDA.TXT: a line each, so TYPE, NANO, GREP and SED work on it, and TODAY reads it -
;
;   2027-01-05 15:00 Dentist            once (the time can be left out)
;   weekly Sun 11:00 Church
;   monthly 31 Pay the rent             (not in a month without that day)
;   yearly 03-17 St Patrick's Day       (02-29: 1 March in a year without one)
;
; Any other line is kept as it is. 4,000 bytes and 90 events at most; 60 letters typed for each. Dates typed: as
; dates.lib.in's getday says (2027-03-17, 03-17 the next, T, TOMORROW, +3, Tue).
;
; The dates and the reading of an event are /LIB/DATES.LIB's routines (dates.lib.in), the form, the keys and the screen
; /LIB/FORM.LIB's (form.lib.in), both for CC programs: values in RF RD RC, the answer in RD, all other registers lost.
; build.py (dates_lib) puts them in out/agenda_lib.inc. So what must last is kept in memory here.
; Memory: the code and variables $3000-$58FF; the events $5900; the file $5C00-$6BFF; lines and rows $7700-$7AFF (free to
; programs). verify_agenda.py runs it on the simulated Elf2K.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

MOST    EQU     90              ; events, and rows of a week, at most
EVT     EQU     5900H           ; an event, 8 bytes: its line's address, where in it its text is, kind, when (2), time (2)
BUF     EQU     5C00H           ; the file
BTOP    EQU     6BA0H           ;  ... 4,000 bytes
CMDL    EQU     7700H           ; the words typed after the name
OB      EQU     7800H           ; a line being made (in one page)
LN      EQU     7900H           ; a line read (in one page)
OE      EQU     7A00H           ; the rows of the week: the event of each (255: a day with none)
OD      EQU     7A80H           ;  ... and its day, 0-6
TOP     EQU     3               ; the list's first row on the screen, and how many
NROWS   EQU     18

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:1.0',0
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
        DW      K_SKIPSP
        LOAD    RD, CMDL        ; the words kept: 200 at most
        LDI     200
        PLO     RC
ST1:    LDN     RF
        STR     RD
        LBZ     ST2
        INC     RF
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    ST1
        LDI     0
        STR     RD
ST2:    LOAD    RD, TODAY       ; no clock: 65535
        LDI     0FFH
        STR     RD
        INC     RD
        STR     RD
        SEP     R4
        DW      RTCGET
        LBDF    ST3
        LOAD    R8, YY
        LDN     R8
        PLO     RF
        DEC     R8
        LDN     R8
        PLO     RD
        DEC     R8
        LDN     R8
        PLO     RC
        SEP     R4
        DW      dayno
        SEP     R4
        DW      PW
        DW      TODAY
ST3:    LOAD    RD, CMDL
        LDA     RD
        LBZ     SCREEN
        XRI     '-'
        LBNZ    USAGE
        LDA     RD
        ORI     20H
        PLO     RC
        LDN     RD              ; (a space after it, or the end)
        LBZ     ST4
        XRI     ' '
        LBNZ    USAGE
ST4:    GLO     RC
        XRI     't'
        LBZ     CADD
        GLO     RC
        XRI     'l'
        LBZ     CLIST
        GLO     RC
        XRI     'c'
        LBNZ    USAGE
        LDN     RD
        LBNZ    USAGE
        SEP     R4
        DW      NEEDT
        LBR     CCLEAR

; ==== at the prompt
; -t: one more
CADD:   SEP     R4
        DW      LOADF
        LOAD    RF, CMDL + 2
        SEP     R4
        DW      GD
        DW      TODAY
        SEP     R4
        DW      event
        GLO     RD
        LBZ     ADDUS
        LDI     3               ; with a text?
        PLO     RF
        SEP     R4
        DW      ev
        LDN     RD
        LBZ     ADDUS
        SEP     R4
        DW      LINE
        LBDF    FULL
        SEP     R4
        DW      SAVE
        LBDF    NOTSAV
        SEP     R4
        DW      GOUTO
        SEP     R4
        DW      K_PIN
        DB      'Added: ',0
        LOAD    RF, OB
        LOAD    RD, 99
        SEP     R4
        DW      show
        SEP     R4
        DW      K_PCRLF
        LBR     K_MAIN
ADDUS:  SEP     R4
        DW      K_PIN
        DB      'AGENDA -t day [time] what:  -t 01-05 15:00 Dentist   -t weekly Sun 11:00 Church',0DH,0AH,0
        LBR     FAILST
; -l: from one day to another
CLIST:  LOAD    RA, CMDL + 2
        SEP     R4
        DW      d_skip
        LDN     RA
        LBNZ    CL1
        SEP     R4              ; not said: seven days
        DW      NEEDT
        SEP     R4
        DW      GD
        DW      TODAY
        SEP     R4
        DW      PW
        DW      FROM
        LDI     6
        SEP     R4
        DW      d_add
        SEP     R4
        DW      PW
        DW      TILL
        LBR     CL3
CL1:    SEP     R4
        DW      TYPED
        LBDF    LISTUS
        SEP     R4
        DW      PW
        DW      FROM
        SEP     R4
        DW      PW
        DW      TILL
        SEP     R4
        DW      after
        GHI     RD
        PHI     RA
        GLO     RD
        PLO     RA
        SEP     R4
        DW      d_skip
        LDN     RA
        LBZ     CL3
        SEP     R4
        DW      TYPED
        LBDF    LISTUS
        SEP     R4
        DW      PW
        DW      TILL
        SEP     R4
        DW      after
        LDN     RD
        LBNZ    LISTUS
CL3:    SEP     R4
        DW      LOADF
        SEP     R4
        DW      GOUTO
        LOAD    RD, CNT
        LDI     0
        STR     RD
CL4:    SEP     R4              ; past the last?
        DW      GW
        DW      FROM
        SEP     R4
        DW      GD
        DW      TILL
        SEP     R4
        DW      CMPDF           ; RD - RF: DF = 0 if the day is past it
        LBNF    CL8
        LOAD    RD, NROW
        LDI     0
        STR     RD
        LDI     0
        SEP     R4
        DW      FINDD           ; its events
        LOAD    RD, K
        LDI     0
        STR     RD
CL5:    LOAD    RD, NROW
        LDN     RD
        STR     R2
        LOAD    RD, K
        LDN     RD
        XOR
        LBZ     CL7
        LDN     RD
        SEP     R4
        DW      ROW
        LOAD    RF, OB + 2
        LOAD    RD, 79
        SEP     R4
        DW      show
        SEP     R4
        DW      K_PCRLF
        LOAD    RD, CNT
        LDI     1
        STR     RD
        SEP     R4
        DW      INCB
        DW      K
        LBR     CL5
CL7:    SEP     R4
        DW      GD
        DW      FROM
        INC     RD
        SEP     R4
        DW      PW
        DW      FROM
        LBR     CL4
CL8:    LOAD    RD, CNT
        LDN     RD
        LBNZ    K_MAIN
        SEP     R4
        DW      K_PIN
        DB      'No events then.',0DH,0AH,0
        LBR     K_MAIN
LISTUS: SEP     R4
        DW      K_PIN
        DB      'AGENDA -l [from [to]]:  a day is 2027-01-05, 01-05, Tue, T or +3',0DH,0AH,0
        LBR     FAILST
TYPED:  GHI     RA              ; the day at RA -> RD; DF = 1: not one
        PHI     RF
        GLO     RA
        PLO     RF
        SEP     R4
        DW      GD
        DW      TODAY
        SEP     R4
        DW      getday
ISNO:   GHI     RD              ; RD = 65535? DF = 1
        XRI     0FFH
        LBNZ    DF0
        GLO     RD
        XRI     0FFH
        LBNZ    DF0
DF1:    SMI     0
        SEP     R5
DF0:    ADI     0
        SEP     R5
; -c: the old ones out
CCLEAR: SEP     R4
        DW      LOADF
        LOAD    RD, CNT
        LDI     0
        STR     RD
        LOAD    RD, NEV         ; the last first
        LDN     RD
        PLO     RC
        LOAD    RD, K
        GLO     RC
        STR     RD
CC1:    LOAD    RD, K
        LDN     RD
        LBZ     CC9
        SMI     1
        STR     RD
        SEP     R4
        DW      EVADR
        INC     RA
        INC     RA
        INC     RA
        LDA     RA
        LBNZ    CC1
        LDA     RA              ; when
        PHI     RD
        LDN     RA
        PLO     RD
        SEP     R4
        DW      GW
        DW      TODAY
        SEP     R4
        DW      CMPDF
        LBDF    CC1
        LOAD    RD, K
        LDN     RD
        SEP     R4
        DW      DROP
        SEP     R4
        DW      INCB
        DW      CNT
        LBR     CC1
CC9:    LOAD    RD, CNT
        LDN     RD
        LBZ     CC95
        SEP     R4
        DW      SAVE
        LBDF    NOTSAV
CC95:   SEP     R4
        DW      GOUTO
        LOAD    RC, CNT
        LDN     RC
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' taken out.',0DH,0AH,0
        LBR     K_MAIN
; ---- troubles
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        LBR     FAILST
USAGE:  SEP     R4
        DW      K_PIN
        DB      'Usage:  AGENDA                       a week on the screen',0DH,0AH
        DB      '        AGENDA -t day [time] what    adds an event (-t 01-05 15:00 Dentist)',0DH,0AH
        DB      '        AGENDA -l [from [to]]        the events of those days',0DH,0AH
        DB      '        AGENDA -c                    takes out the ones that are over',0DH,0AH,0
        LBR     FAILST
TOOBIG: SEP     R4
        DW      K_PIN
        DB      '/AGENDA.TXT is too big: 4,000 bytes and 90 events at most.',0DH,0AH,0
        LBR     FAILST
FULL:   SEP     R4
        DW      K_PIN
        DB      'There is no room for it: AGENDA -c takes out the ones that are over.',0DH,0AH,0
        LBR     FAILST
RDFAIL: SEP     R4
        DW      K_PIN
        DB      '/AGENDA.TXT could not be read.',0DH,0AH,0
        LBR     FAILST
NOTSAV: SEP     R4
        DW      K_PIN
        DB      'Not saved: is the card full, or /AGENDA.TXT protected?',0DH,0AH,0
FAILST: LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     K_MAIN
NEEDT:  SEP     R4              ; no clock: said, and the end
        DW      GD
        DW      TODAY
        SEP     R4
        DW      ISNO
        LBNF    RET
        SEP     R4
        DW      K_PIN
        DB      'This needs the clock. AGENDA -l 2027-01-05 works without.',0DH,0AH,0
        LBR     FAILST

; ==== small things
GW:     LDA     R6              ; RF = the word at the address after the call
        PHI     RC
        LDA     R6
        PLO     RC
        LDA     RC
        PHI     RF
        LDN     RC
        PLO     RF
RET:    SEP     R5
GD:     LDA     R6              ; RD = it
        PHI     RC
        LDA     R6
        PLO     RC
        LDA     RC
        PHI     RD
        LDN     RC
        PLO     RD
        SEP     R5
PW:     LDA     R6              ; it = RD
        PHI     RC
        LDA     R6
        PLO     RC
        GHI     RD
        STR     RC
        INC     RC
        GLO     RD
        STR     RC
        SEP     R5
INCB:   LDA     R6              ; the byte there + 1
        PHI     RC
        LDA     R6
        PLO     RC
        LDN     RC
        ADI     1
        STR     RC
        SEP     R5
CMPDF:  GLO     RF              ; RD - RF: DF = 1 if RD is not less
        STR     R2
        GLO     RD
        SM
        GHI     RF
        STR     R2
        GHI     RD
        SMB
        SEP     R5
EVADR:  PLO     RA              ; event D -> RA
        LDI     0
        PHI     RA
        LDI     3
        PLO     RC
EA1:    GLO     RA
        SHL
        PLO     RA
        GHI     RA
        SHLC
        PHI     RA
        DEC     RC
        GLO     RC
        LBNZ    EA1
        GHI     RA
        ADI     HIGH(EVT)
        PHI     RA
        SEP     R5
; PT: the text after the call, straight to the screen. ATI: the place there (2 bytes: row, column)
PT:     LDA     R6
        LBZ     RET
        SEP     R4
        DW      k_txb
        LBR     PT
ATI:    LDA     R6
        PLO     RF
        LDA     R6
        PLO     RD
        LBR     at
CEOL:   SEP     R4
        DW      PT
        DB      1BH,'[K',0
        SEP     R5
PUTOB:  LOAD    RF, OB
        LOAD    RD, 79
        LBR     put

; ==== a line made in OB (OBP.0: its end)
NEWOB:  LOAD    RC, OBP
        LDI     0
        STR     RC
        LOAD    RC, OB
        LDI     0
        STR     RC
        SEP     R5
OC:     STXD                    ; D put at its end (RC used)
        LOAD    RC, OBP
        LDN     RC
        PLO     RE
        ADI     1
        STR     RC
        GLO     RE
        PLO     RC
        LDI     HIGH(OB)
        PHI     RC
        IRX
        LDN     R2
        STR     RC
        INC     RC
        LDI     0
        STR     RC
        SEP     R5
OT:     LDA     R6              ; the text after the call
        LBZ     RET
        SEP     R4
        DW      OC
        LBR     OT
OS:     PLO     RB              ; the text at RA, D letters at most
OS1:    GLO     RB
        LBZ     RET
        LDN     RA
        LBZ     RET
        LDA     RA
        SEP     R4
        DW      OC
        DEC     RB
        LBR     OS1
NAME3:  PLO     RF              ; the first three letters of name D
        SEP     R4
        DW      dayname
        GHI     RD
        PHI     RA
        GLO     RD
        PLO     RA
        LDI     3
        LBR     OS
PAD:    STXD                    ; spaces to column D
PAD1:   LOAD    RC, OBP
        LDN     RC
        IRX
        SM
        DEC     R2
        LBDF    PAD2
        LDI     ' '
        SEP     R4
        DW      OC
        LBR     PAD1
PAD2:   INC     R2
        SEP     R5
OU:     PLO     RB              ; D, 0-99
        SMI     10
        LBNF    TWO2
        GLO     RB
TWO:    PLO     RB              ; D in two digits
        LDI     '0'
        PHI     RB
TWO1:   GLO     RB
        SMI     10
        LBNF    TWO15
        PLO     RB
        GHI     RB
        ADI     1
        PHI     RB
        LBR     TWO1
TWO15:  GHI     RB
        SEP     R4
        DW      OC
TWO2:   GLO     RB
        ADI     '0'
        LBR     OC
CLOCK:  DEC     RD              ; the time RD (the minute + 1): 15:00
        LDI     0
        PLO     RB
CK1:    GLO     RD
        SMI     60
        PLO     RA
        GHI     RD
        SMBI    0
        LBNF    CK2
        PHI     RD
        GLO     RA
        PLO     RD
        INC     RB
        LBR     CK1
CK2:    GLO     RD
        STXD
        GLO     RB
        SEP     R4
        DW      TWO
        LDI     3AH
        SEP     R4
        DW      OC
        IRX
        LDX
        LBR     TWO
DPART:  PLO     RF              ; part(D) -> D
        SEP     R4
        DW      part
        GLO     RD
        SEP     R5
DAYOF:  SEP     R4              ; the day RF: Tue  5 Jan
        DW      split
        LDI     3
        SEP     R4
        DW      DPART
        SEP     R4
        DW      NAME3
        LDI     ' '
        SEP     R4
        DW      OC
        LDI     2
        SEP     R4
        DW      DPART
        SMI     10
        LBDF    DO1
        LDI     ' '
        SEP     R4
        DW      OC
DO1:    LDI     2
        SEP     R4
        DW      DPART
        SEP     R4
        DW      OU
        LDI     ' '
        SEP     R4
        DW      OC
        LDI     1
        SEP     R4
        DW      DPART
        ADI     6
        LBR     NAME3
YEAR:   SEP     R4              ; split()'s year: 2027
        DW      OT
        DB      '20',0
        LOAD    RC, d_y
        LDN     RC
        LBR     TWO
YMD:    SEP     R4              ; the day RF: 2027-01-05
        DW      split
        SEP     R4
        DW      YEAR
        LDI     '-'
        SEP     R4
        DW      OC
        LDI     1
        SEP     R4
        DW      DPART
        SEP     R4
        DW      TWO
        LDI     '-'
        SEP     R4
        DW      OC
        LDI     2
        SEP     R4
        DW      DPART
        LBR     TWO
GEV:    PLO     RF              ; ev(D) -> RD
        LBR     ev
; WHENIS: event()'s "when", in OB: 2027-01-05, weekly Tue, monthly 5, yearly 03-17
WHENIS: SEP     R4
        DW      NEWOB
        LDI     0
        SEP     R4
        DW      GEV
        GLO     RD
        LBNZ    WI1
        LDI     1
        SEP     R4
        DW      GEV
        GHI     RD
        PHI     RF
        GLO     RD
        PLO     RF
        LBR     YMD
WI1:    SMI     2
        LBZ     WI2
        LBDF    WI3
        SEP     R4
        DW      OT
        DB      'weekly ',0
        LDI     1
        SEP     R4
        DW      GEV
        GLO     RD
        LBR     NAME3
WI2:    SEP     R4
        DW      OT
        DB      'monthly ',0
        LDI     1
        SEP     R4
        DW      GEV
        GLO     RD
        LBR     OU
WI3:    SEP     R4
        DW      OT
        DB      'yearly ',0
        LDI     1
        SEP     R4
        DW      GEV
        GLO     RD
        STXD
        GHI     RD
        SEP     R4
        DW      TWO
        LDI     '-'
        SEP     R4
        DW      OC
        IRX
        LDX
        LBR     TWO
; LINE: event()'s event as a line, in OB and at the file's end. DF = 1: no room
LINE:   SEP     R4
        DW      WHENIS
        LDI     ' '
        SEP     R4
        DW      OC
        LDI     2
        SEP     R4
        DW      GEV
        GLO     RD
        LBNZ    LI1
        GHI     RD
        LBZ     LI2
LI1:    SEP     R4
        DW      CLOCK
        LDI     ' '
        SEP     R4
        DW      OC
LI2:    LDI     3
        SEP     R4
        DW      GEV
        GHI     RD
        PHI     RA
        GLO     RD
        PLO     RA
        LDI     60
        SEP     R4
        DW      OS
LI25:   LOAD    RC, OBP         ; (spaces at its end: off)
        LDN     RC
        SMI     1
        PLO     RA
        LDI     HIGH(OB)
        PHI     RA
        LDN     RA
        XRI     ' '
        LBNZ    LI27
        STR     RA
        GLO     RA
        STR     RC
        LBR     LI25
LI27:   LOAD    RD, NEV
        LDN     RD
        SMI     MOST
        LBDF    RET
        SEP     R4
        DW      GD
        DW      BEND
        GLO     RD              ; (room for 100 more?)
        SMI     LOW(BTOP - 100)
        GHI     RD
        SMBI    HIGH(BTOP - 100)
        LBDF    RET
        GHI     RD              ; the last line has its end?
        XRI     HIGH(BUF)
        LBNZ    LI3
        GLO     RD
        LBZ     LI4
LI3:    DEC     RD
        LDA     RD
        XRI     0AH
        LBZ     LI4
        SEP     R4
        DW      CRLFD
LI4:    LOAD    RA, OB
LI5:    LDA     RA
        LBZ     LI6
        STR     RD
        INC     RD
        LBR     LI5
LI6:    SEP     R4
        DW      CRLFD
        SEP     R4
        DW      PW
        DW      BEND
        LBR     DF0
CRLFD:  LDI     0DH
        STR     RD
        INC     RD
        LDI     0AH
        STR     RD
        INC     RD
        SEP     R5

; ==== the file
FNAM:   LOAD    RF, AFILE       ; FN11 = its name, WDIR = the root
        LOAD    RD, FN11
        LBR     K_PARSE
LOADF:  SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, BUF
        SEP     R4
        DW      PW
        DW      BEND
        SEP     R4
        DW      FNAM
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBDF    INDEX           ; none: an empty one
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    RDFAIL
        LOAD    RD, KS_DSIZE
        LDA     RD
        LBNZ    TOOBIG
        LDA     RD
        LBNZ    TOOBIG
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GLO     RC
        SMI     LOW(BTOP - BUF + 1)
        GHI     RC
        SMBI    HIGH(BTOP - BUF + 1)
        LBDF    TOOBIG
        GLO     RC
        LBNZ    LF1
        GHI     RC
        LBZ     INDEX
LF1:    LOAD    RF, AFILE
        LOAD    RA, BUF
        LOAD    RC, BTOP - BUF
        SEP     R4
        DW      K_LOADF
        GLO     RC
        ADI     LOW(BUF)
        PLO     RD
        GHI     RC
        ADCI    HIGH(BUF)
        PHI     RD
        SEP     R4
        DW      PW
        DW      BEND
        SEP     R4
        DW      INDEX
        LBDF    TOOBIG
        SEP     R5
SAVE:   SEP     R4              ; DF = 1: not saved
        DW      FNAM
        SEP     R4
        DW      GD
        DW      BEND
        GLO     RD
        PLO     RC
        GHI     RD
        SMI     HIGH(BUF)
        PHI     RC
        LOAD    RD, FN11
        LOAD    RA, BUF
        SEP     R4
        DW      K_SAVER
        SEP     R5
; GETLN: the line at RF -> LN, a 0 after it (250 letters at most; other control characters: spaces). RF at the next
GETLN:  LOAD    RA, LN
        SEP     R4
        DW      GD
        DW      BEND
GL1:    GLO     RF              ; the end?
        STR     R2
        GLO     RD
        XOR
        LBNZ    GL2
        GHI     RF
        STR     R2
        GHI     RD
        XOR
        LBZ     GL9
GL2:    LDA     RF
        XRI     0AH
        LBZ     GL9
        XRI     0AH XOR 0DH
        LBZ     GL1
        GLO     RA
        SMI     250
        LBDF    GL1
        DEC     RF
        LDA     RF
        STR     RA
        ANI     0E0H
        LBNZ    GL3
        LDI     ' '
        STR     RA
GL3:    INC     RA
        LBR     GL1
GL9:    LDI     0
        STR     RA
        SEP     R5
; INDEX: the events found in the file -> EVT, NEV. DF = 1: more than MOST
INDEX:  LOAD    RD, NEV
        LDI     0
        STR     RD
        LOAD    RD, BUF
        SEP     R4
        DW      PW
        DW      LP
IX1:    SEP     R4
        DW      GW
        DW      LP
        SEP     R4
        DW      GD
        DW      BEND
        GLO     RF
        STR     R2
        GLO     RD
        XOR
        LBNZ    IX2
        GHI     RF
        STR     R2
        GHI     RD
        XOR
        LBZ     DF0
IX2:    SEP     R4
        DW      GETLN
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        SEP     R4
        DW      PW
        DW      NP
        LOAD    RF, LN
        LOAD    RD, 0FFFFH
        SEP     R4
        DW      event
        GLO     RD
        LBZ     IX9
        LOAD    RD, NEV
        LDN     RD
        SMI     MOST
        LBDF    RET
        LDN     RD
        SEP     R4
        DW      EVADR
        LOAD    R8, LP
        LDA     R8
        STR     RA
        INC     RA
        LDN     R8
        STR     RA
        INC     RA
        LOAD    R8, d_text + 1  ; (LN starts a page)
        LDN     R8
        STR     RA
        INC     RA
        LOAD    R8, d_kind
        LDI     5
        PLO     RC
IX3:    LDA     R8
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        LBNZ    IX3
        SEP     R4
        DW      INCB
        DW      NEV
IX9:    SEP     R4
        DW      GD
        DW      NP
        SEP     R4
        DW      PW
        DW      LP
        LBR     IX1
; DROP: event D's line taken out of the file (INDEX after it)
DROP:   SEP     R4
        DW      EVADR
        LDA     RA
        PHI     RF
        LDN     RA
        PLO     RF
        GHI     RF
        PHI     R9
        GLO     RF
        PLO     R9
        SEP     R4              ; RF = the next one
        DW      GETLN
        SEP     R4
        DW      GD
        DW      BEND
DR1:    GLO     RF
        STR     R2
        GLO     RD
        XOR
        LBNZ    DR2
        GHI     RF
        STR     R2
        GHI     RD
        XOR
        LBZ     DR3
DR2:    LDA     RF
        STR     R9
        INC     R9
        LBR     DR1
DR3:    GHI     R9
        PHI     RD
        GLO     R9
        PLO     RD
        SEP     R4
        DW      PW
        DW      BEND
        SEP     R5

; ==== the events of some days
; FINDD: the events of the day RF put after the rows there are (NROW, OE), by their time; OD = D for each
FINDD:  PLO     RB
        LOAD    RC, FD
        GLO     RB
        STR     RC
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        SEP     R4
        DW      PW
        DW      FDAY
        LOAD    RD, NROW
        LDN     RD
        PLO     RC
        LOAD    RD, FS          ; where this day's start
        GLO     RC
        STR     RD
        LOAD    RD, FI
        LDI     0
        STR     RD
FD1:    LOAD    RD, NEV
        LDN     RD
        STR     R2
        LOAD    RD, FI
        LDN     RD
        XOR
        LBZ     RET
        LOAD    RD, NROW
        LDN     RD
        XRI     MOST
        LBZ     RET
        LOAD    RD, FI
        LDN     RD
        SEP     R4
        DW      EVADR
        INC     RA
        INC     RA
        INC     RA
        SEP     R4
        DW      GW
        DW      FDAY
        LDA     RA
        PLO     RD
        LDA     RA
        PHI     RC
        LDN     RA
        PLO     RC
        SEP     R4
        DW      falls
        GLO     RD
        LBZ     FD9
        LOAD    RD, FI          ; RF = its time
        LDN     RD
        SEP     R4
        DW      ETIME
        GHI     RD
        PHI     RF
        GLO     RD
        PLO     RF
        LOAD    RD, NROW        ; R9 = the place: those later than it move on
        LDN     RD
        PLO     R9
        LDI     HIGH(OE)
        PHI     R9
FD2:    LOAD    RD, FS
        LDN     RD
        STR     R2
        GLO     R9
        XOR
        LBZ     FD5
        DEC     R9
        LDN     R9
        SEP     R4
        DW      ETIME
        GLO     RD              ; RF < RD?
        STR     R2
        GLO     RF
        SM
        GHI     RD
        STR     R2
        GHI     RF
        SMB
        LBDF    FD4
        LDA     R9
        STR     R9
        DEC     R9
        LBR     FD2
FD4:    INC     R9
FD5:    LOAD    RD, FI
        LDN     RD
        STR     R9
        LOAD    RC, FD
        LDN     RC
        PLO     RB
        LOAD    RD, NROW
        LDN     RD
        ADI     LOW(OD)
        PLO     RC
        LDI     HIGH(OD)
        PHI     RC
        GLO     RB
        STR     RC
        SEP     R4
        DW      INCB
        DW      NROW
FD9:    SEP     R4
        DW      INCB
        DW      FI
        LBR     FD1
ETIME:  SEP     R4              ; event D's time -> RD
        DW      EVADR
        GLO     RA
        ADI     6
        PLO     RA
        LDA     RA
        PHI     RD
        LDN     RA
        PLO     RD
        SEP     R5
ROWE:   PLO     RC              ; row D's event -> D
        LDI     HIGH(OE)
        PHI     RC
        LDN     RC
        SEP     R5
ROWD:   ADI     LOW(OD)         ; row D's day, from 0 -> D
        LBR     ROWE
; ROW: row D in OB, its day (FROM + OD) at the day's first
ROW:    STXD
        SEP     R4
        DW      NEWOB
        SEP     R4
        DW      OT
        DB      '  ',0
        INC     R2
        LDN     R2
        DEC     R2
        LBZ     RW1
        SEP     R4
        DW      ROWD
        DEC     RC
        STR     R2
        LDN     RC
        XOR
        LBZ     RW2
RW1:    INC     R2
        LDN     R2
        DEC     R2
        SEP     R4
        DW      ROWD
        SEP     R4
        DW      DAYRF
        SEP     R4
        DW      DAYOF
RW2:    LDI     14
        SEP     R4
        DW      PAD
        INC     R2
        LDN     R2
        DEC     R2
        SEP     R4
        DW      ROWE
        XRI     0FFH
        LBNZ    RW3
        IRX
        LDI     '-'             ; none
        LBR     OC
RW3:    XRI     0FFH
        IRX
        STXD                    ; the row no longer needed: its event
        SEP     R4
        DW      ETIME
        GLO     RD
        LBNZ    RW4
        GHI     RD
        LBZ     RW5
RW4:    SEP     R4
        DW      CLOCK
RW5:    LDI     21
        SEP     R4
        DW      PAD
        INC     R2
        LDN     R2
        DEC     R2
        SEP     R4
        DW      EVADR
        LDA     RA
        PHI     RF
        LDA     RA
        PLO     RF
        LDN     RA
        STXD
        SEP     R4
        DW      GETLN
        LDI     HIGH(LN)
        PHI     RA
        IRX
        LDX
        PLO     RA
        LDI     49
        SEP     R4
        DW      OS
        IRX
        LDX
        SEP     R4
        DW      EVADR
        INC     RA
        INC     RA
        INC     RA
        LDN     RA
        LBZ     RET
        STXD
        LDI     72
        SEP     R4
        DW      PAD
        IRX
        LDX
        SMI     2
        LBZ     RW7
        LBDF    RW8
        SEP     R4
        DW      OT
        DB      'weekly',0
        SEP     R5
RW7:    SEP     R4
        DW      OT
        DB      'monthly',0
        SEP     R5
RW8:    SEP     R4
        DW      OT
        DB      'yearly',0
        SEP     R5
DAYRF:  PLO     RB              ; RF = FROM + D
        SEP     R4
        DW      GD
        DW      FROM
        GLO     RB
        SEP     R4
        DW      d_add
        GHI     RD
        PHI     RF
        GLO     RD
        PLO     RF
        SEP     R5

; ==== the screen
SCREEN: SEP     R4
        DW      NEEDT
        SEP     R4
        DW      LOADF
        SEP     R4
        DW      GD
        DW      TODAY
        SEP     R4
        DW      PW
        DW      FROM
WKDRAW: SEP     R4
        DW      WEEK
DRAWK:  SEP     R4
        DW      DRAW
KEY:    SEP     R4
        DW      waitkey
        GLO     RD
        SMI     'a'
        LBNF    KY1
        SMI     26
        LBDF    KY1
        GLO     RD
        SMI     20H
        PLO     RD
KY1:    LOAD    RC, KEYS
KY2:    LDN     RC              ; the key's place: a byte, then the address
        LBZ     KEY
        STR     R2
        GLO     RD
        XOR
        LBZ     KY3
        INC     RC
        INC     RC
        INC     RC
        LBR     KY2
KY3:    INC     RC              ; there, by R6: SEP R5 goes to it
        LDA     RC
        PHI     RB
        LDN     RC
        PLO     RB
        SEP     R4
        DW      GOTO
GOTO:   GHI     RB
        PHI     R6
        GLO     RB
        PLO     R6
        SEP     R5
KEYS:   DB      128
        DW      KUP
        DB      129
        DW      KDOWN
        DB      130
        DW      KRIGHT
        DB      131
        DW      KLEFT
        DB      'T'
        DW      KTODAY
        DB      'G'
        DW      KGO
        DB      'A'
        DW      KADD
        DB      'N'
        DW      KADD
        DB      'E'
        DW      KEDIT
        DB      13
        DW      KENTER
        DB      'D'
        DW      KDEL
        DB      136
        DW      KDEL
        DB      '?'
        DW      KHELP
        DB      11
        DW      KHELP
        DB      17
        DW      KQUIT
        DB      0
KQUIT:  SEP     R4
        DW      cls
        SEP     R4
        DW      PT
        DB      1BH,'[?25h',0
        LBR     K_MAIN
KDOWN:  LOAD    RD, NROW
        LDN     RD
        SMI     1
        STR     R2
        LOAD    RD, CUR
        LDN     RD
        XOR
        LBZ     KEY
        LDI     ' '
        SEP     R4
        DW      MARK
        SEP     R4
        DW      INCB
        DW      CUR
        LOAD    RD, TOPR        ; off the end: the list 6 on
        LDN     RD
        ADI     NROWS
        STR     R2
        LOAD    RD, CUR
        LDN     RD
        SM
        LBNF    KMARK
        LOAD    RD, TOPR
        LDN     RD
        ADI     6
KTOP:   STR     RD
        SEP     R4
        DW      LIST
        LBR     KEY
KMARK:  LDI     '>'
        SEP     R4
        DW      MARK
        LBR     KEY
KUP:    LOAD    RD, CUR
        LDN     RD
        LBZ     KEY
        LDI     ' '
        SEP     R4
        DW      MARK
        LOAD    RD, CUR
        LDN     RD
        SMI     1
        STR     RD
        STR     R2
        LOAD    RD, TOPR        ; above the first: 6 back
        LDN     RD
        SD
        LBDF    KMARK
        LDN     RD
        SMI     6
        LBDF    KTOP
        LDI     0
        LBR     KTOP
KRIGHT: SEP     R4
        DW      GD
        DW      FROM
        LDI     7
        SEP     R4
        DW      d_add
KGOTO:  SEP     R4              ; the week from RD
        DW      PW
        DW      FROM
        LBR     WKDRAW
KLEFT:  SEP     R4
        DW      GD
        DW      FROM
        GLO     RD
        SMI     7
        PLO     RD
        GHI     RD
        SMBI    0
        PHI     RD
        LBNF    KEY
        LBR     KGOTO
KTODAY: SEP     R4
        DW      GD
        DW      TODAY
        LBR     KGOTO
KGO:    LOAD    RD, FW
        LDI     0
        STR     RD
        SEP     R4
        DW      ATI
        DB      22, 1
        LOAD    RF, QDAY
        LOAD    RD, FW
        LOAD    RC, 25
        SEP     R4
        DW      field
        SEP     R4
        DW      SHOWC
        SEP     R4
        DW      form
        GLO     RD
        LBZ     KG9
        LOAD    RA, FW
        SEP     R4
        DW      d_skip
        LDN     RA
        LBZ     KG9
        SEP     R4
        DW      TYPED
        LBNF    KGOTO
        SEP     R4
        DW      MSG
        SEP     R4
        DW      PT
        DB      'A day is 2027-03-17, 03-17, Tue, T or +3',0
        LBR     KEY
KG9:    SEP     R4
        DW      MSG
        LBR     KEY
QDAY:   DB      'Which day',0
KHELP:  SEP     R4
        DW      cls
        SEP     R4
        DW      PT
        DB      1BH,'[?25l',1BH,'[7m AGENDA - every key ',1BH,'[0m',0DH,0AH,0AH
        DB      ' Up Down     choose a day or an event',0DH,0AH
        DB      ' Left Right  a week back, a week on',0DH,0AH
        DB      ' T           today again',0DH,0AH
        DB      ' G           go to a day',0DH,0AH,0AH
        DB      ' A           add an event (on the day where the cursor is, if you say no other)',0DH,0AH
        DB      ' E, Enter    change the event',0DH,0AH
        DB      ' D, Del      remove it',0DH,0AH,0AH
        DB      ' ^Q          leave (every change is saved already)',0DH,0AH
        DB      ' Esc         drops a question',0DH,0AH,0AH
        DB      ' A day is typed as 2027-03-17, 03-17 (the next one), Tue, T (today) or +3.',0DH,0AH
        DB      ' One that comes again: weekly Tue, monthly 5, yearly 03-17.',0DH,0AH,0AH
        DB      ' Any key: back.',0
        SEP     R4
        DW      waitkey
        LBR     DRAWK
KDEL:   LOAD    RD, CUR
        LDN     RD
        SEP     R4
        DW      ROWE
        PLO     RB
        XRI     0FFH
        LBZ     KEY
        GLO     RB
        STXD
        SEP     R4
        DW      MSG
        SEP     R4
        DW      SHOWC
        IRX
        LDX
        SEP     R4
        DW      EVADR
        INC     RA
        INC     RA
        INC     RA
        LOAD    RF, QREM
        LDN     RA
        LBZ     KD1
        LOAD    RF, QREMA
KD1:    SEP     R4
        DW      ask
        GLO     RD
        STXD
        SEP     R4
        DW      MSG
        IRX
        LDX
        LBZ     KEY
        LOAD    RD, CUR
        LDN     RD
        SEP     R4
        DW      ROWE
        SEP     R4
        DW      DROP
        LDI     254
        LBR     KEPT
QREM:   DB      'Remove it?',0
QREMA:  DB      'Remove it, every time it comes?',0
; KEPT: the file changed: saved, the week made again, the cursor on event D if it is there (else where it was)
KEPT:   STXD
        LOAD    RD, CNT
        LDI     0
        STR     RD
        SEP     R4
        DW      MSG
        SEP     R4
        DW      PT
        DB      'Saving ...',0
        SEP     R4
        DW      SAVE
        LBNF    KP1
        SEP     R4
        DW      MSG
        SEP     R4
        DW      PT
        DB      'Not saved: is the card full, or /AGENDA.TXT protected? Press a key.',0
        SEP     R4
        DW      waitkey
KP1:    SEP     R4
        DW      INDEX
        LOAD    RD, CUR
        LDN     RD
        STXD
        SEP     R4
        DW      WEEK
        LOAD    RD, NROW        ; where it was, or the last
        LDN     RD
        SMI     1
        IRX
        SM                      ; the last - it
        LDXA
        LBDF    KP2
        LOAD    RD, NROW
        LDN     RD
        SMI     1
KP2:    PHI     RB
        LOAD    RC, OE          ; its own row
        LOAD    RD, NROW
        LDN     RD
        PLO     RB
KP3:    LDN     RC
        XOR
        LBZ     KP4
        INC     RC
        DEC     RB
        GLO     RB
        LBNZ    KP3
        LDN     R2              ; not there: removed, or not in this week
        XRI     254
        LBZ     KP5
        LOAD    RD, CNT
        LDI     1
        STR     RD
        LBR     KP5
KP4:    GLO     RC
        PHI     RB
KP5:    LOAD    RD, CUR
        GHI     RB
        STR     RD
        SMI     NROWS - 1
        LBNF    KP6
        PLO     RB
        LOAD    RD, TOPR
        GLO     RB
        STR     RD
KP6:    SEP     R4
        DW      DRAW
        LOAD    RD, CNT
        LDN     RD
        LBZ     KEY
        SEP     R4
        DW      MSG
        SEP     R4
        DW      PT
        DB      'Saved. It is not on a day of this week.',0
        LBR     KEY
; WEEK: the rows of the seven days from FROM
WEEK:   LOAD    RD, NROW
        LDI     0
        STR     RD
        LOAD    RD, K
        LDI     0
        STR     RD
WK1:    LOAD    RD, K
        LDN     RD
        SEP     R4
        DW      DAYRF
        LOAD    RD, K
        LDN     RD
        SEP     R4
        DW      FINDD
        LOAD    RD, FS          ; none: a row for the day all the same
        LDN     RD
        STR     R2
        LOAD    RD, NROW
        LDN     RD
        XOR
        LBNZ    WK2
        LDN     RD
        XRI     MOST
        LBZ     WK2
        LDN     RD
        SEP     R4
        DW      ROWE
        LDI     0FFH
        STR     RC
        LOAD    RD, K
        LDN     RD
        PLO     RB
        GLO     RC
        ADI     LOW(OD)
        PLO     RC
        GLO     RB
        STR     RC
        SEP     R4
        DW      INCB
        DW      NROW
WK2:    SEP     R4
        DW      INCB
        DW      K
        LOAD    RD, K
        LDN     RD
        XRI     7
        LBNZ    WK1
        LOAD    RD, CUR
        LDI     0
        STR     RD
        LOAD    RD, TOPR
        LDI     0
        STR     RD
        SEP     R5
MARK:   STXD                    ; D at the cursor's row
        LOAD    RD, TOPR
        LDN     RD
        STR     R2
        LOAD    RD, CUR
        LDN     RD
        SM
        ADI     TOP
        PLO     RF
        LDI     1
        PLO     RD
        SEP     R4
        DW      at
        IRX
        LDX
        LBR     k_txb
SHOWC:  SEP     R4              ; the cursor to be seen, for typing
        DW      PT
        DB      1BH,'[?25h',0
        SEP     R5
MSG:    SEP     R4              ; the message row, empty
        DW      ATI
        DB      22, 1
        SEP     R4
        DW      PT
        DB      1BH,'[?25l',1BH,'[K',0
        SEP     R5
LIST:   LOAD    RD, LI
        LDI     0
        STR     RD
LS1:    LOAD    RD, LI
        LDN     RD
        ADI     TOP
        PLO     RF
        LDI     1
        PLO     RD
        SEP     R4
        DW      at
        SEP     R4
        DW      LROW
        STR     R2
        LOAD    RD, NROW
        LDN     RD
        SD                      ; (the row - how many there are)
        LBDF    LS2
        SEP     R4
        DW      LROW
        SEP     R4
        DW      ROW
        SEP     R4
        DW      PUTOB
LS2:    SEP     R4
        DW      CEOL
        SEP     R4
        DW      INCB
        DW      LI
        LOAD    RD, LI
        LDN     RD
        XRI     NROWS
        LBNZ    LS1
        LDI     '>'
        LBR     MARK
LROW:   LOAD    RD, TOPR        ; TOPR + LI -> D
        LDN     RD
        PLO     RC
        LOAD    RD, LI
        GLO     RC
        SEX     RD
        ADD
        SEX     R2
        SEP     R5
DRAW:   SEP     R4
        DW      cls
        SEP     R4
        DW      PT
        DB      1BH,'[?25l',1BH,'[7m AGENDA ',1BH,'[0m  ',0
        SEP     R4
        DW      NEWOB
        SEP     R4
        DW      GW
        DW      FROM
        SEP     R4
        DW      DAYOF
        SEP     R4
        DW      OT
        DB      ' to ',0
        LDI     6
        SEP     R4
        DW      DAYRF
        SEP     R4
        DW      DAYOF
        LDI     ' '
        SEP     R4
        DW      OC
        SEP     R4
        DW      YEAR
        LDI     50              ; today, at the right
        SEP     R4
        DW      PAD
        SEP     R4
        DW      OT
        DB      'Today: ',0
        SEP     R4
        DW      GW
        DW      TODAY
        SEP     R4
        DW      DAYOF
        SEP     R4
        DW      PUTOB
        SEP     R4
        DW      LIST
        SEP     R4
        DW      ATI
        DB      24, 1
        SEP     R4
        DW      PT
        DB      'A add  E edit  D remove  Left Right a week  T today  G a day  ? keys  ^Q quit',0
        SEP     R5

; ==== the form: an event typed in
KENTER: LOAD    RD, CUR         ; Enter: on a day with none, a new one
        LDN     RD
        SEP     R4
        DW      ROWE
        LBR     EDIT
KEDIT:  LOAD    RD, CUR
        LDN     RD
        SEP     R4
        DW      ROWE
        XRI     0FFH
        LBZ     KEY
        XRI     0FFH
        LBR     EDIT
KADD:   LDI     0FFH
EDIT:   PLO     RB              ; EE = the event, 255 a new one
        LOAD    RD, EE
        GLO     RB
        STR     RD
        LOAD    RD, CUR         ; EDAY = the cursor's day
        LDN     RD
        SEP     R4
        DW      ROWD
        SEP     R4
        DW      DAYRF
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        SEP     R4
        DW      PW
        DW      EDAY
        LOAD    RD, FW
        LDI     0
        STR     RD
        LOAD    RD, FT
        LDI     0
        STR     RD
        LOAD    RD, FX
        LDI     0
        STR     RD
        LOAD    RD, EE
        LDN     RD
        XRI     0FFH
        LBZ     ED1
        XRI     0FFH            ; what it is now
        SEP     R4
        DW      EVADR
        LDA     RA
        PHI     RF
        LDN     RA
        PLO     RF
        SEP     R4
        DW      GETLN
        LOAD    RF, LN
        LOAD    RD, 0FFFFH
        SEP     R4
        DW      event
        SEP     R4
        DW      WHENIS
        LOAD    RD, FW
        LDI     24
        SEP     R4
        DW      OBCPY
        LDI     2
        SEP     R4
        DW      GEV
        GLO     RD
        LBNZ    ED05
        GHI     RD
        LBZ     ED06
ED05:   SEP     R4
        DW      NEWOB
        SEP     R4              ; (RD again: NEWOB keeps it)
        DW      CLOCK
        LOAD    RD, FT
        LDI     7
        SEP     R4
        DW      OBCPY
ED06:   LDI     3
        SEP     R4
        DW      GEV
        GHI     RD
        PHI     R8
        GLO     RD
        PLO     R8
        LOAD    RD, FX
        LDI     60
        SEP     R4
        DW      CPY
ED1:    SEP     R4
        DW      cls
        SEP     R4
        DW      ATI
        DB      3, 4
        LOAD    RD, EE
        LDN     RD
        XRI     0FFH
        LBZ     ED2
        SEP     R4
        DW      PT
        DB      'Change the event',0
        LBR     ED3
ED2:    SEP     R4
        DW      PT
        DB      'A new event',0
ED3:    SEP     R4
        DW      NEWOB
        SEP     R4
        DW      OT
        DB      'When: a day - 2027-03-17, 03-17, Tue, T or +3 (empty: ',0
        SEP     R4
        DW      GW
        DW      EDAY
        SEP     R4
        DW      YMD
        LDI     ')'
        SEP     R4
        DW      OC
        SEP     R4
        DW      ATI
        DB      11, 4
        SEP     R4
        DW      PUTOB
        SEP     R4
        DW      ATI
        DB      12, 10
        SEP     R4
        DW      PT
        DB      'or, for one that comes again: weekly Tue, monthly 5, yearly 03-17',0
        SEP     R4
        DW      ATI
        DB      13, 4
        SEP     R4
        DW      PT
        DB      'Time: 15:00, or empty',0
        SEP     R4
        DW      ATI
        DB      15, 4
        SEP     R4
        DW      PT
        DB      'Enter goes on, and after the last one saves. Esc: nothing changed.',0
        SEP     R4
        DW      ATI
        DB      5, 4
        LOAD    RF, 5
        LOAD    RD, 74
        SEP     R4
        DW      box
        LOAD    RF, QWHEN
        LOAD    RD, FW
        LOAD    RC, 25
        SEP     R4
        DW      field
        LOAD    RF, QTIME
        LOAD    RD, FT
        LOAD    RC, 8
        SEP     R4
        DW      field
        LOAD    RF, QWHAT
        LOAD    RD, FX
        LOAD    RC, 61
        SEP     R4
        DW      field
        SEP     R4
        DW      SHOWC
        SEP     R4
        DW      form
        GLO     RD
        LBZ     DRAWK
        LOAD    RD, FW          ; empty: the cursor's day
        LDN     RD
        LBNZ    ED4
        SEP     R4
        DW      NEWOB
        SEP     R4
        DW      GW
        DW      EDAY
        SEP     R4
        DW      YMD
        LOAD    RD, FW
        LDI     24
        SEP     R4
        DW      OBCPY
ED4:    LOAD    RF, FW          ; the day right?
        SEP     R4
        DW      EVT0
        LBZ     BADW
        LDI     3
        SEP     R4
        DW      GEV
        LDN     RD
        LBNZ    BADW
        SEP     R4              ; all of it, in LN
        DW      NEWOB
        LOAD    RA, FW
        SEP     R4
        DW      OSP
        LOAD    RA, FT
        SEP     R4
        DW      OSP
        LOAD    RA, FX
        SEP     R4
        DW      OSP
        LOAD    RD, LN
        LDI     120
        SEP     R4
        DW      OBCPY
        LOAD    RF, LN
        SEP     R4
        DW      EVT0
        LOAD    RA, FT          ; a time typed: taken as one?
        SEP     R4
        DW      d_skip
        LDN     RA
        LBZ     ED5
        LDI     2
        SEP     R4
        DW      GEV
        GLO     RD
        LBNZ    ED5
        GHI     RD
        LBZ     BADT
ED5:    LDI     3
        SEP     R4
        DW      GEV
        LDN     RD
        LBZ     BADX
        LOAD    RD, EE          ; the new one in, then the old one out
        LDN     RD
        XRI     0FFH
        LBZ     ED6
        LOAD    RD, NEV         ; (its place among the 90 is free)
        LDN     RD
        SMI     1
        STR     RD
ED6:    SEP     R4
        DW      LINE
        LBDF    BADR
        LOAD    RD, EE
        LDN     RD
        XRI     0FFH
        LBZ     ED7
        XRI     0FFH
        SEP     R4
        DW      DROP
ED7:    SEP     R4              ; the last event now: out of this week? the week from it
        DW      INDEX
        LOAD    RD, NEV
        LDN     RD
        SMI     1
        STXD
        SEP     R4
        DW      EVADR
        INC     RA
        INC     RA
        INC     RA
        LDA     RA
        LBNZ    ED9
        LDA     RA
        PHI     RD
        LDN     RA
        PLO     RD
        SEP     R4
        DW      PW
        DW      EDAY
        SEP     R4
        DW      GW
        DW      FROM
        SEP     R4
        DW      CMPDF
        LBNF    ED8
        LDI     7
        SEP     R4
        DW      DAYRF
        SEP     R4
        DW      GD
        DW      EDAY
        SEP     R4
        DW      CMPDF
        LBNF    ED9
ED8:    SEP     R4
        DW      GD
        DW      EDAY
        SEP     R4
        DW      PW
        DW      FROM
ED9:    IRX
        LDX
        LBR     KEPT
BADW:   SEP     R4
        DW      BADAT
        DB      'When is that? Press a key.',0
BADT:   SEP     R4
        DW      BADAT
        DB      'The time is typed as 15:00. Press a key.',0
BADX:   SEP     R4
        DW      BADAT
        DB      'What is it? Press a key.',0
BADR:   SEP     R4
        DW      INDEX
        SEP     R4
        DW      BADAT
        DB      'There is no room for it: AGENDA -c takes out the old ones. Press a key.',0
BADAT:  LOAD    RF, 17          ; what is wrong, then the form again
        LOAD    RD, 4
        SEP     R4
        DW      at
BA1:    LDA     R6
        LBZ     BA2
        SEP     R4
        DW      k_txb
        LBR     BA1
BA2:    SEP     R4
        DW      waitkey
        LDI     HIGH(ED1)       ; (back to there, not to the text)
        PHI     R6
        LDI     LOW(ED1)
        PLO     R6
        SEP     R5
EVT0:   SEP     R4              ; event(RF, today): D = its answer
        DW      GD
        DW      TODAY
        SEP     R4
        DW      event
        GLO     RD
        SEP     R5
OSP:    LDI     60              ; the text at RA and a space into OB
        SEP     R4
        DW      OS
        LDI     ' '
        LBR     OC
OBCPY:  PLO     RC              ; OB -> RD, D letters at most
        LOAD    R8, OB
        LBR     CP1
CPY:    PLO     RC              ; the text at R8 -> RD, D letters at most
CP1:    GLO     RC
        LBZ     CP2
        LDA     R8
        LBZ     CP2
        STR     RD
        INC     RD
        DEC     RC
        LBR     CP1
CP2:    LDI     0
        STR     RD
        SEP     R5
QWHEN:  DB      'When',0
QTIME:  DB      'Time',0
QWHAT:  DB      'What',0
AFILE:  DB      '/AGENDA.TXT',0
        INCL    "hold.inc"
        INCL    "rtcget.inc"
        INCL    "out/agenda_lib.inc"
PEND:
SEC:    DS      1               ; RTCGET's, in this order
MIN:    DS      1
HOUR:   DS      1
DAY:    DS      1
MON:    DS      1
YY:     DS      1
TODAY:  DS      2               ; the day it is; 65535: no clock
FROM:   DS      2               ; the first day shown
TILL:   DS      2
BEND:   DS      2               ; the file's end in BUF
LP:     DS      2
NP:     DS      2
FDAY:   DS      2
EDAY:   DS      2
NEV:    DS      1               ; the events
NROW:   DS      1               ; the rows of the week
TOPR:   DS      1               ; the row at the top of the list
CUR:    DS      1               ; the cursor's row
K:      DS      1
LI:     DS      1
CNT:    DS      1
FD:     DS      1
FS:     DS      1
FI:     DS      1
EE:     DS      1
OBP:    DS      1
FN11:   DS      11
FW:     DS      25              ; the form: when, time, what
FT:     DS      8
FX:     DS      61
VEND:
        END
