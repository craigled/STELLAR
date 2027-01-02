; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; log.asm - LOG.PRG: the run log - LTOS's starts and every program run, with the date and time, in /LOG/APPS.LOG.
;   LOG        is it on? and the last 20 lines      LOG 50   the last 50 (150 at most)
;   LOG -a     all of it                            LOG -c   how many times each program was run, most first
;   LOG ON     on (the file made the first time)    LOG ALL  on, and the commands in scripts too
;   LOG OFF    off                                  LOG CLEAR  emptied (asks first)
; The logging itself is logsec.asm: two sectors, LBA 86 and 87, that this program puts on the card (ON) and the kernel
; runs (LOGR). On or off is a byte in LBA 86: it stays as it is, whatever is switched off or reset, until LOG changes it.
; The file is made in one piece (RUNFIT), 64 KB - or 16 KB, if the card has no room for that - and read-only.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
SELF    EQU     86
O_ON    EQU     9               ; (logsec.asm's LSON ...: build.py checks)
O_ALL   EQU     10
O_LBA   EQU     11
O_SECS  EQU     15
O_CUR   EQU     16
SB      EQU     5000H           ; LBA 86
LB      EQU     5200H           ; a sector of the log
TAB     EQU     5400H           ; the last lines, or the names and how many (to $6BFF)
NMAX    EQU     500             ; names at most, 12 bytes each
ROWS    EQU     15

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, LINES
        LDI     0
        STR     RD
        LOAD    RD, NLAST
        LDI     20
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     SHOW
        XRI     '-'
        LBZ     OPT
        SEP     R4
        DW      NUMARG
        LBNF    SHOWN
        LOAD    RA, WORDS       ; ON OFF ALL CLEAR
W1:     LDN     RA
        LBZ     USE
        GHI     RF
        PHI     RC
        GLO     RF
        PLO     RC
W2:     LDA     RA
        LBZ     W4
        STR     R2
        LDA     RC
        ANI     0DFH
        XOR
        LBZ     W2
W3:     LDA     RA              ; not this one: past it
        LBNZ    W3
        INC     RA
        INC     RA
        LBR     W1
W4:     LDN     RC              ; the word ends here?
        LBZ     W5
        XRI     ' '
        LBZ     W5
        INC     RA
        INC     RA
        LBR     W1
W5:     LDA     RA
        PHI     RD
        LDN     RA
        STR     R2
        LOAD    RC, WJ+1
        GHI     RD
        STR     RC
        INC     RC
        LDN     R2
        STR     RC
WJ:     LBR     0
WORDS:  DB      'ON',0
        DW      DOON
        DB      'OFF',0
        DW      DOOFF
        DB      'ALL',0
        DW      DOALL
        DB      'CLEAR',0
        DW      DOCLR
        DB      0
OPT:    INC     RF
        LDN     RF
        ANI     0DFH
        XRI     'A'
        LBZ     SHOWA
        XRI     'A' XOR 'C'
        LBZ     SHOWC
USE:    SEP     R4
        DW      K_PIN
        DB      'LOG  is it on, and the last 20 programs run;  LOG n  the last n;  LOG -a  all',0DH,0AH
        DB      'LOG -c  how many times each was run;  LOG ON, LOG OFF;  LOG CLEAR',0DH,0AH
        DB      'LOG ALL  on, with the commands in scripts too',0DH,0AH,0
        LBR     KS_MAINE
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        LBR     KS_MAINE

; ==== LOG ON, LOG ALL
DOALL:  LDI     1
        LSKP
DOON:   LDI     0
        PLO     RB
        LOAD    RD, ALLV
        GLO     RB
        STR     RD
        SEP     R4
        DW      GETS            ; VALID
        SEP     R4
        DW      FINDF           ; the file: D = 0 there and good, 1 none, 2 there, but not one it can use
        LBZ     ON3
        XRI     1
        LBZ     ON1
        SEP     R4
        DW      K_PIN
        DB      '/LOG/APPS.LOG is not as LOG made it. Rename it or take it away (PROTECT -U, then RM),',0DH,0AH
        DB      'then LOG ON makes a new one.',0DH,0AH,0
        LBR     KS_MAINE
ON1:    SEP     R4
        DW      K_PIN
        DB      'Making /LOG/APPS.LOG ...',0
        SEP     R4
        DW      CREATE
        LBNF    ON2
        SEP     R4
        DW      K_PIN
        DB      0DH,0AH,'It could not be made: the card has no room for it in one piece.',0DH,0AH,0
        LBR     KS_MAINE
ON2:    SEP     R4
        DW      K_PCRLF
        LDI     0
        LBR     ON5
; the file is there. The one it was writing: on from there. Else (a card restored, a file moved): the first sector with room
ON3:    LOAD    RD, VALID
        LDN     RD
        LBZ     ON4
        LOAD    RD, SB+O_LBA    ; the same place and size (FLBA, FSECS: in this order, as there)
        LOAD    RF, FLBA
        LDI     5
        PLO     RB
ON3A:   LDA     RD
        STR     R2
        LDA     RF
        XOR
        LBNZ    ON4
        DEC     RB
        GLO     RB
        LBNZ    ON3A
        LDN     RD              ; its LSCUR
        LBR     ON5
ON4:    SEP     R4
        DW      FINDCUR
ON5:    PLO     RB
        LOAD    RD, CURV
        GLO     RB
        STR     RD
        LOAD    RD, CODE1       ; LBA 86 and 87 as they come with this LOG, these in them
        LOAD    RF, SB
        SEP     R4
        DW      CP512
        LOAD    RD, SB+O_ON
        LDI     1
        STR     RD
        LOAD    RD, ALLV
        LDN     RD
        PLO     RB
        LOAD    RD, SB+O_ALL
        GLO     RB
        STR     RD
        INC     RD
        LOAD    RF, FLBA        ; FLBA FSECS CURV
        LDI     6
        PLO     RB
ON6:    LDA     RF
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    ON6
        LOAD    RF, CODE2
        LDI     SELF+1
        SEP     R4
        DW      LOWLBA
        SEP     R4
        DW      KS_IDEWR
        LBDF    KS_CARDF
        SEP     R4
        DW      PUTS
        LOAD    RD, RETMK       ; (the next start is a start)
        LDI     0
        STR     RD
        LOAD    RD, ALLV
        LDN     RD
        LBNZ    ON7
        SEP     R4
        DW      K_PIN
        DB      'The run log is on, and stays on until LOG OFF.',0DH,0AH,0
        SEP     R5
ON7:    SEP     R4
        DW      K_PIN
        DB      'The run log is on, with the commands in scripts, and stays on until LOG OFF.',0DH,0AH,0
        SEP     R5

; ==== LOG OFF
DOOFF:  SEP     R4
        DW      GETS
        LOAD    RD, VALID
        LDN     RD
        LBZ     OFF2
        LOAD    RD, SB+O_ON
        LDN     RD
        LBZ     OFF2
        LDI     0
        STR     RD
        SEP     R4
        DW      PUTS
        SEP     R4
        DW      K_PIN
        DB      'The run log is off. What it has is kept: LOG shows it.',0DH,0AH,0
        SEP     R5
OFF2:   SEP     R4
        DW      K_PIN
        DB      'The run log is off already.',0DH,0AH,0
        SEP     R5

; ==== LOG CLEAR
DOCLR:  SEP     R4
        DW      READY
        LBDF    NOLOG
        SEP     R4
        DW      K_TTYON
        SEP     R4
        DW      K_PIN
        DB      'Empty the run log? (Y/N) ',0
        SEP     R4
        DW      K_YESNO
        LBNF    K_MAIN
        SEP     R4
        DW      K_PIN
        DB      'Emptying it ...',0
        LDI     0
        PLO     RA
CL1:    GLO     RA              ; RA.0 = the sector (kept in M: the card's routines use the rest)
        STXD
        SEP     R4
        DW      LDLOG
        LBDF    CL2             ; (not the log's: not touched)
        LOAD    RF, LB
        SEP     R4
        DW      BLANK
        IRX
        LDN     R2
        DEC     R2
        SEP     R4
        DW      LOGLBA
        LOAD    RF, LB
        SEP     R4
        DW      KS_IDEWR
        LBDF    KS_CARDF
CL2:    IRX
        LDX
        ADI     1
        PLO     RA
        STR     R2
        LOAD    RD, SB+O_SECS
        LDN     RD
        XOR
        LBNZ    CL1
        LOAD    RD, SB+O_CUR
        LDI     0
        STR     RD
        SEP     R4
        DW      PUTS
        SEP     R4
        DW      K_PIN
        DB      ' done.',0DH,0AH,0
        SEP     R5

; ==== showing it
SHOWN:  GHI     RD              ; LOG n: 1 - 150
        LBNZ    SN1
        GLO     RD
        LBZ     USE
        SMI     151
        LBNF    SN2
SN1:    LDI     150
        PLO     RD
SN2:    GLO     RD
        PLO     RB
        LOAD    RD, NLAST
        GLO     RB
        STR     RD
SHOW:   SEP     R4
        DW      READY
        LBDF    NOLOG
        LOAD    RD, SB+O_ON
        LDN     RD
        LBZ     SH1
        SEP     R4
        DW      K_PIN
        DB      'The run log is on',0
        LOAD    RD, SB+O_ALL
        LDN     RD
        LBZ     SH0
        SEP     R4
        DW      K_PIN
        DB      ', with the commands in scripts',0
SH0:    SEP     R4
        DW      K_PIN
        DB      '.',0
        LBR     SH2
SH1:    SEP     R4
        DW      K_PIN
        DB      'The run log is off: LOG ON turns it on.',0
SH2:    SEP     R4
        DW      NEWLN
        LOAD    RD, NLAST       ; enough sectors: NLAST / 15 + 2, LSSECS at most, the last of them LSCUR
        LDN     RD
        PLO     RC
        LDI     2
        PLO     RB
SH3:    GLO     RC
        SMI     ROWS
        PLO     RC
        LBNF    SH4
        INC     RB
        LBR     SH3
SH4:    LOAD    RD, SB+O_SECS
        LDN     RD
        STR     R2
        GLO     RB
        SM                      ; DF = 1: as many, or more
        LBNF    SH5
        LDN     R2
        PLO     RB
SH5:    LOAD    RD, LEFT
        GLO     RB
        STR     RD
        LOAD    RD, TPTR
        LDI     HIGH(TAB)
        STR     RD
        INC     RD
        LDI     LOW(TAB)
        STR     RD
        INC     RD              ; TCNT
        LDI     0
        STR     RD
        LOAD    RD, ROWJ+1
        LDI     HIGH(KEEP)
        STR     RD
        INC     RD
        LDI     LOW(KEEP)
        STR     RD
        SEP     R4
        DW      WALK
        LOAD    RD, TCNT        ; the last NLAST of them
        LDN     RD
        LBZ     EMPTYL
        STR     R2
        LOAD    RD, NLAST
        LDN     RD
        PLO     RB              ; RB.0 = lines to show
        SD                      ; TCNT - NLAST: to skip
        LBDF    SH6
        LDN     R2              ; fewer than that: all
        PLO     RB
        LDI     0
SH6:    PLO     RC
        LOAD    RA, TAB
SH7:    GLO     RC
        LBZ     SH8
        DEC     RC
        GLO     RA
        ADI     32
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        LBR     SH7
SH8:    GLO     RB
        STXD
        SEP     R4
        DW      PRLINE
        IRX
        LDX
        SMI     1
        PLO     RB
        LBNZ    SH8
        SEP     R5
EMPTYL: SEP     R4
        DW      K_PIN
        DB      'Nothing in it yet.',0DH,0AH,0
        SEP     R5
NOLOG:  LBZ     NL1
        SEP     R4
        DW      K_PIN
        DB      'The log file is gone, or not where it was: LOG ON puts that right.',0DH,0AH,0
        LBR     KS_MAINE
NL1:    SEP     R4
        DW      K_PIN
        DB      'The run log is off, and there is none yet: LOG ON starts one.',0DH,0AH,0
        SEP     R5

; ---- LOG -a
SHOWA:  SEP     R4
        DW      READY
        LBDF    NOLOG
        LOAD    RD, ANYL
        LDI     0
        STR     RD
        LOAD    RD, ROWJ+1
        LDI     HIGH(PRALL)
        STR     RD
        INC     RD
        LDI     LOW(PRALL)
        STR     RD
        SEP     R4
        DW      WALKALL
        LOAD    RD, ANYL
        LDN     RD
        LBZ     EMPTYL
        SEP     R5
PRALL:  LOAD    RD, ANYL
        LDI     1
        STR     RD
PRLINE: GHI     RA              ; the line at RA (30 characters), without the spaces at its end; RA 32 on
        PHI     RC
        GLO     RA
        ADI     30
        PLO     RC
        GHI     RA
        ADCI    0
        PHI     RC
        LDI     30
        PLO     RB
PL1:    DEC     RC
        LDN     RC
        XRI     ' '
        LBNZ    PL2
        DEC     RB
        GLO     RB
        LBNZ    PL1
PL2:    GLO     RB
        STR     R2
        LDI     32
        SM
        PLO     RC              ; RC.0 = what is left after them
PL3:    LDA     RA
        SEP     R4
        DW      F_TYPE
        DEC     RB
        GLO     RB
        LBNZ    PL3
        GLO     RC
        STR     R2
        GLO     RA
        ADD
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        GHI     RA              ; (NEWLN uses RD, RB; K_PIN and the rest keep RA)
        STXD
        GLO     RA
        STXD
        SEP     R4
        DW      NEWLN
        IRX
        LDXA
        PLO     RA
        LDX
        PHI     RA
        SEP     R5
; KEEP: the line at RA -> TAB's next
KEEP:   LOAD    RD, TPTR
        LDA     RD
        PHI     RF
        LDA     RD
        PLO     RF
        LDN     RD
        ADI     1
        STR     RD
        LDI     32
        PLO     RB
KE1:    LDA     RA
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    KE1
        DEC     RD
        GLO     RF
        STR     RD
        DEC     RD
        GHI     RF
        STR     RD
        SEP     R5

; ---- LOG -c: names and how many, in TAB: 10 characters and a count (high byte first) each
SHOWC:  SEP     R4
        DW      READY
        LBDF    NOLOG
        SEP     R4
        DW      STUP
        LOAD    RD, NNAMES
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, ROWJ+1
        LDI     HIGH(TALLY)
        STR     RD
        INC     RD
        LDI     LOW(TALLY)
        STR     RD
        SEP     R4
        DW      WALKALL
        SEP     R4
        DW      STUPE
        LOAD    RD, NNAMES
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBZ     EMPTYL
SC1:    LOAD    RD, NNAMES      ; the largest left: shown, its count then 0 (the first of equals: the one run first)
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LOAD    RA, TAB
        LOAD    RC, 0           ; RC = the largest so far, R7 = where it is
SC2:    GLO     RA
        ADI     10
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LDA     RD              ; RC - this: under 0?
        PHI     RB
        LDN     RD
        PLO     RB
        STR     R2
        GLO     RC
        SM
        GHI     RB
        STR     R2
        GHI     RC
        SMB
        LBDF    SC3
        GHI     RB
        PHI     RC
        GLO     RB
        PLO     RC
        GHI     RA
        PHI     R7
        GLO     RA
        PLO     R7
SC3:    GLO     RA
        ADI     12
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        DEC     R9
        GLO     R9
        LBNZ    SC2
        GHI     R9
        LBNZ    SC2
        GHI     RC
        LBNZ    SC4
        GLO     RC
        LBNZ    SC4
        SEP     R5              ; none left
SC4:    GHI     R7              ; TPTR = it
        PHI     RA
        GLO     R7
        PLO     RA
        LOAD    RD, TPTR
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, 1000        ; the count, 4 wide
SC5:    GLO     RD
        STR     R2
        GLO     RC
        SM
        GHI     RD
        STR     R2
        GHI     RC
        SMB
        LBDF    SC6
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        GLO     RD              ; 1000 100 10
        XRI     LOW(1000)
        LBNZ    SC5A
        LOAD    RD, 100
        LBR     SC5
SC5A:   GLO     RD
        XRI     100
        LBNZ    SC6
        LOAD    RD, 10
        LBR     SC5
SC6:    GHI     RC
        PHI     RD
        GLO     RC
        PLO     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      '  ',0
        LOAD    RD, TPTR
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        GLO     RA              ; without the spaces at its end
        ADI     10
        PLO     RC
        GHI     RA
        ADCI    0
        PHI     RC
        LDI     10
        PLO     RB
SC7:    DEC     RC
        LDN     RC
        XRI     ' '
        LBNZ    SC7A
        DEC     RB
        GLO     RB
        LBNZ    SC7
        LBR     SC8
SC7A:   LDA     RA
        SEP     R4
        DW      F_TYPE
        DEC     RB
        GLO     RB
        LBNZ    SC7A
SC8:    LOAD    RD, TPTR        ; done with this one
        LDA     RD
        PHI     RA
        LDN     RD
        ADI     10
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        SEP     R4
        DW      NEWLN
        LBR     SC1
; TALLY: one more for the name in the line at RA
TALLY:  GLO     RA
        ADI     20
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        LOAD    RD, NNAMES
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LOAD    RD, TAB
TA1:    GHI     R9
        LBNZ    TA2
        GLO     R9
        LBZ     TA6             ; a new one
TA2:    GHI     RA
        PHI     RC
        GLO     RA
        PLO     RC
        LDI     10
        PLO     RB
TA3:    LDA     RC
        STR     R2
        LDN     RD
        XOR
        LBNZ    TA4
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    TA3
        INC     RD              ; this one: + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        SEP     R5
TA4:    GLO     RB              ; the next: RB.0 + 2 on
        ADI     2
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RD
        ADCI    0
        PHI     RD
        DEC     R9
        LBR     TA1
TA6:    LOAD    RF, NNAMES      ; (no room for more names: left out)
        LDA     RF
        PHI     R9
        LDN     RF
        PLO     R9
        SMI     LOW(NMAX)
        GHI     R9
        SMBI    HIGH(NMAX)
        LBDF    TA9
        INC     R9
        GLO     R9
        STR     RF
        DEC     RF
        GHI     R9
        STR     RF
        LDI     10
        PLO     RB
TA7:    LDA     RA
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    TA7
        LDI     0
        STR     RD
        INC     RD
        LDI     1
        STR     RD
TA9:    SEP     R5

; ==== the log's sectors
; WALKALL: every line there is, oldest first -> the routine in ROWJ (RA = the line). WALK: those of the last LEFT sectors
WALKALL: LOAD   RD, SB+O_SECS
        LDN     RD
        PLO     RB
        LOAD    RD, LEFT
        GLO     RB
        STR     RD
WALK:   LOAD    RD, LEFT        ; the first: LSCUR - LEFT + 1, round
        LDN     RD
        STR     R2
        LOAD    RD, SB+O_CUR
        LDN     RD
        ADI     1
        SM
        LBDF    WA1
        PLO     RB
        LOAD    RD, SB+O_SECS
        GLO     RB
        SEX     RD
        ADD
        SEX     R2
WA1:    PLO     RB
        LOAD    RD, IDX
        GLO     RB
        STR     RD
WA2:    LOAD    RD, IDX
        LDN     RD
        SEP     R4
        DW      LDLOG
        LBDF    WA5             ; not readable, or not the log's: passed by
        LOAD    RD, ROWN
        LDI     1
        STR     RD
WA3:    LOAD    RD, ROWN        ; RA = LB + 32 x ROWN
        LDN     RD
        SHL
        SHL
        SHL
        SHL
        SHL
        PLO     RA
        LDI     0
        ADCI    HIGH(LB)
        PHI     RA
        LDN     RA
        XRI     ' '
        LBZ     WA5             ; (blank: so are those after it)
        SEP     R4
        DW      ROWJ
        LOAD    RD, ROWN
        LDN     RD
        ADI     1
        STR     RD
        XRI     ROWS+1
        LBNZ    WA3
WA5:    LOAD    RD, IDX         ; the next sector
        LDN     RD
        ADI     1
        STR     RD
        STR     R2
        LOAD    RF, SB+O_SECS
        LDN     RF
        XOR
        LBNZ    WA6
        STR     RD
WA6:    LOAD    RD, LEFT
        LDN     RD
        SMI     1
        STR     RD
        LBNZ    WA2
        SEP     R5
ROWJ:   LBR     0
; LDLOG: the log's sector D -> LB. DF = 1: not readable, or not the log's
LDLOG:  SEP     R4
        DW      LOGLBA
        LOAD    RF, LB
        SEP     R4
        DW      KS_IDERD
        LBDF    LL9
; ISLOG: DF = 0: LB starts as the log's sectors do
ISLOG:  LOAD    RF, LB
        LOAD    RD, HDR
IL1:    LDA     RD
        LBZ     IL2
        STR     R2
        LDA     RF
        XOR
        LBZ     IL1
        SMI     0
        SEP     R5
IL2:    SHR
LL9:    SEP     R5
; LOGLBA: R8:R7 = the log's sector D
LOGLBA: STR     R2
        LOAD    RD, SB+O_LBA+3
LG1:    LDN     RD              ; (LGF: the same, with FLBA)
        ADD
        PLO     R7
        DEC     RD
        LDN     RD
        ADCI    0
        PHI     R7
        DEC     RD
        LDN     RD
        ADCI    0
        PLO     R8
        DEC     RD
        LDN     RD
        ADCI    0
        PHI     R8
        SEP     R5
LGF:    STR     R2
        LOAD    RD, FLBA+3
        LBR     LG1
LOWLBA: PLO     R7              ; R8:R7 = D
        LDI     0
        PHI     R7
        PLO     R8
        PHI     R8
        SEP     R5
; BLANK: an empty sector of the log at RF: HDR, then blank lines
BLANK:  LOAD    RD, HDR
        LDI     16              ; 16 lines of 32
        PHI     RB
BL1:    LDI     30
        PLO     RB
BL2:    LDN     RD              ; (HDR's 0: spaces from there on)
        LBZ     BL3
        INC     RD
        LSKP
BL3:    LDI     ' '
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    BL2
        LDI     0DH
        STR     RF
        INC     RF
        LDI     0AH
        STR     RF
        INC     RF
        GHI     RB
        SMI     1
        PHI     RB
        LBNZ    BL1
        SEP     R5

; ==== LBA 86
; GETS: it -> SB; VALID = 1 if it is the logging code
GETS:   LOAD    RF, SB
        LDI     SELF
        SEP     R4
        DW      LOWLBA
        SEP     R4
        DW      KS_IDERD
        LBDF    KS_CARDF
        LOAD    RF, CODE1       ; its first 9 bytes: as ours (NOP, LBR GO is another LOG's own)
        LOAD    RD, SB
        LDA     RD
        XRI     0C4H
        LBNZ    GE9
        INC     RD
        INC     RD
        INC     RD
        INC     RF
        INC     RF
        INC     RF
        INC     RF
        LDI     5               ; RLOG, and the version of where things are
        PLO     RB
GE1:    LDA     RD
        STR     R2
        LDA     RF
        XOR
        LBNZ    GE9
        DEC     RB
        GLO     RB
        LBNZ    GE1
        LDI     1
        LSKP
GE9:    LDI     0
        PLO     RB
        LOAD    RD, VALID
        GLO     RB
        STR     RD
        SEP     R5
PUTS:   LOAD    RF, SB
        LDI     SELF
        SEP     R4
        DW      LOWLBA
        SEP     R4
        DW      KS_IDEWR
        LBDF    KS_CARDF
        SEP     R5
; READY: GETS, and the file where LBA 86 says. DF = 1: no - D = 0 there never was one, 1 the file is gone or moved
READY:  SEP     R4
        DW      GETS
        LOAD    RD, VALID
        LDN     RD
        LBZ     RE8
        SEP     R4
        DW      FINDF
        LBNZ    RE7
        LOAD    RD, SB+O_LBA
        LOAD    RF, FLBA
        LDI     5
        PLO     RB
RE1:    LDA     RD
        STR     R2
        LDA     RF
        XOR
        LBNZ    RE7
        DEC     RB
        GLO     RB
        LBNZ    RE1
        SHR                     ; (D = 0: DF = 0)
        SEP     R5
RE7:    LDI     1
RE8:    SMI     0               ; DF = 1, D kept
        SEP     R5

; ==== /LOG/APPS.LOG
; FPATH: N11 and WDIR for it. DF = 1: no folder /LOG (or a file by that name)
FPATH:  LOAD    RF, PATH
        LOAD    RD, N11
        SEP     R4
        DW      K_PARSE
        SEP     R5
; FINDF: D = 0: it is there, in one piece, and the log's: FLBA, FSECS. 1: not there. 2: there, but not that
FINDF:  SEP     R4
        DW      FPATH
        LBDF    FI1
        LOAD    RD, N11
        SEP     R4
        DW      KS_FINDN
        LBNF    FI2
FI1:    LDI     1
        SEP     R5
FI2:    LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    FI9
        LOAD    RD, KS_DSIZE    ; whole sectors, 2 to 255 of them
        LDA     RD
        LBNZ    FI9
        LDA     RD
        STR     R2              ; (bits 16-23: 1 at most)
        ANI     0FEH
        LBNZ    FI9
        LDN     R2
        SHR
        LDA     RD
        SHRC
        PLO     RB
        LBDF    FI9
        LDN     RD
        LBNZ    FI9
        GLO     RB
        SMI     2
        LBNF    FI9
        LOAD    RD, FSECS
        GLO     RB
        STR     RD
        LOAD    RD, KS_DCLUS    ; its clusters one after another?
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GHI     RC
        PHI     RA              ; RA = the one looked at
        GLO     RC
        PLO     RA
        LOAD    RD, LEFT        ; sectors to go
        GLO     RB
        STR     RD
FI3:    LOAD    RD, KS_SPC
        LDN     RD
        STR     R2
        LOAD    RD, LEFT
        LDN     RD
        SM
        STR     RD
        LBZ     FI4
        LBNF    FI4
        GHI     RA
        PHI     RC
        GLO     RA
        PLO     RC
        GHI     RA
        STXD
        GLO     RA
        STXD
        SEP     R4
        DW      KS_FATNEXT
        IRX
        LDXA
        PLO     RA
        LDX
        PHI     RA
        LBDF    FI9
        INC     RA
        GHI     RA
        STR     R2
        GHI     RC
        XOR
        LBNZ    FI9
        GLO     RA
        STR     R2
        GLO     RC
        XOR
        LBNZ    FI9
        LBR     FI3
FI4:    LOAD    RD, KS_DCLUS    ; FLBA
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_CL2LBA
        LOAD    RD, FLBA
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        INC     RD
        GHI     R7
        STR     RD
        INC     RD
        GLO     R7
        STR     RD
        LOAD    RF, LB          ; (R8:R7 is its first sector)
        SEP     R4
        DW      KS_IDERD
        LBDF    FI9
        SEP     R4
        DW      ISLOG
        LBDF    FI9
        LDI     0
        SEP     R5
FI9:    LDI     2
        SEP     R5
; FINDCUR: D = the first sector of the file with a blank line (none: 0)
FINDCUR: LOAD   RD, IDX
        LDI     0
        STR     RD
FC1:    LOAD    RD, IDX
        LDN     RD
        SEP     R4
        DW      LGF
        LOAD    RF, LB
        SEP     R4
        DW      KS_IDERD
        LBDF    FC2
        LOAD    RD, LB+480      ; its last line
        LDN     RD
        XRI     ' '
        LBZ     FC3
FC2:    LOAD    RD, IDX
        LDN     RD
        ADI     1
        STR     RD
        STR     R2
        LOAD    RD, FSECS
        LDN     RD
        XOR
        LBNZ    FC1
        SEP     R5
FC3:    LOAD    RD, IDX
        LDN     RD
        SEP     R5
; CREATE: /LOG and the file, in one piece, 128 sectors or else 32; read-only; FLBA, FSECS. DF = 1: it could not be
CREATE: LOAD    RF, FOLDER
        LOAD    RD, N11
        SEP     R4
        DW      K_PARSE
        LBDF    CR1             ; (D = 3: there already)
        LOAD    RD, N11
        SEP     R4
        DW      KS_FINDN
        LBNF    CR1
        LOAD    RD, N11
        LOAD    RF, KS_FNAME
        LDI     11
        PLO     RB
CR0:    LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    CR0
        SEP     R4
        DW      MK1
CR1:    LDI     128
        SEP     R4
        DW      MAKE
        LBNF    CR2
        LDI     32
        SEP     R4
        DW      MAKE
        LBDF    CR9
CR2:    SEP     R4              ; read-only (RF -> its entry, in DIRBUF)
        DW      FPATH
        LOAD    RD, N11
        SEP     R4
        DW      KS_FINDN
        LBDF    CR9
        GLO     RF
        ADI     11
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        LDN     RF
        ORI     01H
        STR     RF
        LOAD    RD, KS_DSEC
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_DIRWR
CR9:    SEP     R5
; MAKE: the file, D sectors. DF = 1: not made, or in pieces (taken away again)
MAKE:   PLO     RB
        LOAD    RD, LEFT
        GLO     RB
        STR     RD
        PLO     RC
        LDI     0
        PHI     RC
        SEP     R4
        DW      RUNFIT
        SEP     R4
        DW      FPATH
        LBDF    MA9
        SEP     R4              ; the line's own > put aside
        DW      WKEEP
        LOAD    RD, N11
        SEP     R4
        DW      WOPEN
        LBDF    MA8
MA1:    LOAD    RF, KS_OBUF
        SEP     R4
        DW      BLANK
        SEP     R4
        DW      WSECT
        LBDF    MA2
        LOAD    RD, LEFT
        LDN     RD
        SMI     1
        STR     RD
        LBNZ    MA1
MA2:    SEP     R4
        DW      KS_RCLOSE
        LOAD    RD, KS_RERR
        LDN     RD
        PLO     RB
        LOAD    RD, LEFT        ; 0: all written
        GLO     RB
        STR     RD
        SEP     R4
        DW      WBACK
        LOAD    RD, LEFT
        LDN     RD
        LBNZ    MA3
        SEP     R4
        DW      FINDF
        LBNZ    MA3
        SHR
        SEP     R5
MA3:    SEP     R4              ; away with it
        DW      FPATH
        LOAD    RD, N11
        SEP     R4
        DW      KS_FINDN
        LBDF    MA9
        SEP     R4
        DW      KS_DELENT
        LBR     MA9
MA8:    SEP     R4
        DW      WBACK
MA9:    SMI     0
        SEP     R5
CP512:  LDI     0               ; 512 bytes, RD -> RF
        PLO     RB
CP1:    LDA     RD
        STR     RF
        INC     RF
        LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    CP1
        SEP     R5

        INCL    "numarg.inc"
        INCL    "tools.inc"
        INCL    "startup.inc"
        INCL    "wkeep.inc"
        INCL    "runfit.inc"
        INCL    "mkfold.inc"
PATH:   DB      '/LOG/APPS.LOG',0
FOLDER: DB      '/LOG',0
HDR:    DB      '*LTOS run log*',0 ; (logsec.asm's: build.py checks)
LINES:  DB      0               ; (tools.inc's: lines since the last pause)
ALLV:   DB      0
VALID:  DB      0
NLAST:  DB      0
LEFT:   DB      0
IDX:    DB      0
ROWN:   DB      0
ANYL:   DB      0
TPTR:   DB      0,0             ; TPTR, TCNT: in this order
TCNT:   DB      0
NNAMES: DB      0,0
FLBA:   DB      0,0,0,0         ; FLBA, FSECS, CURV: in this order (as in LBA 86)
FSECS:  DB      0
CURV:   DB      0
N11:    DB      0,0,0,0,0,0,0,0,0,0,0
CODE1:  INCL    "out/logsec.inc" ; LBA 86, then 87: 1,024 bytes (build.py, from logsec.asm)
PEND:
        END
