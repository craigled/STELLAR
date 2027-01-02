; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; logsec.asm - the run log's code: two sectors of the card, LBA 86 and 87 (after the kernel's 21), which LOG ON puts there.
;
; The kernel (LOGR in kernel.asm) reads LBA 86 to $6C00 and calls it each time LTOS starts and just before each program is
; loaded; it adds a line to /LOG/APPS.LOG - the date, the time, the name - and goes back. Nothing to log, the log off, a card
; that fails: it just goes back, and the program starts. LBA 87 (at $7700, free RAM) is read only when it is needed: LTOS
; starting, a script, a pipe, a STELLAR app, and when the log goes on to its next sector.
;
; The log file is made once, in one piece, LSSECS sectors from LSLBA. A line writes one sector of it: no folder, no FAT.
; Each sector: a line that says it is the log's (HDR), then 15 lines of 32 bytes (blank ones start with a space). LSCUR is the
; sector being filled; when it is full the next (after the last, the first) is emptied and used. ONLY a sector that starts
; with HDR is ever written, so a log file deleted, and its room used by another file, does that file no harm.
; A sector that cannot be read (the power went while it was written) is passed by: on with the next.
;
; It must work with later kernels too (U leaves these sectors alone): the kernel's addresses it needs are the three words
; after the call in LOGR - FNAME, IDERD, IDEWR (R6 points at them; it goes back past them). Else only fixed places
; (ltos.inc, kapi.inc, shstate.inc's).
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
SELF    EQU     86
BUF     EQU     7200H           ; (DATBUF: PROGHDR reads the program's first sector there next)
SARGT0  EQU     2EC1H           ; SH's $0 (shstate.inc's SARGT: build.py checks)
UKWOFF  EQU     22              ; UKW (where the typed word starts) is FNAME + 22 (build.py checks)
RECLEN  EQU     32

        ORG     6C00H           ; ==== part 1, LBA 86. RD.1 = $6C all along: everything RD reaches is in this page
        NOP                     ; (the kernel looks for this byte, C4)
        LBR     GO              ;L
LSSIG:  DB      'RLOG'          ; $6C04: LOG.PRG knows the sector by it
LSVER:  DB      1
LSON:   DB      0               ; $6C09: 1 = on (kept on the card: through any number of restarts)
LSALL:  DB      0               ; $6C0A: 1 = the commands in scripts too
LSLBA:  DB      0,0,0,0         ; $6C0B: the log's first sector, high byte first
LSSECS: DB      0               ; $6C0F
LSCUR:  DB      0               ; $6C10
RDJ:    LBR     0               ;L (GO puts the kernel's IDERD and IDEWR in these)
WRJ:    LBR     0               ;L
HDR:    DB      '*LTOS run log*',0
TSPEC:  DB      'PIPE LOGIN SH STELLAR LC ',0 ; the names part 2 looks at
CTAB:   DB      89H,'-',88H,'-',87H,' ',84H,':',82H,':',80H,' ',0

GO:     LDI     HIGH(LSSIG)
        PHI     RD
        LDA     R6              ; RB = FNAME
        PHI     RB
        LDA     R6
        PLO     RB
        LDI     LOW(RDJ+1)
        PLO     RD
        LDA     R6
        STR     RD
        INC     RD
        LDA     R6
        STR     RD
        INC     RD
        INC     RD
        LDA     R6
        STR     RD
        INC     RD
        LDA     R6
        STR     RD
        IRX                     ; RF = where the kernel called LOGR from: what comes next there?
        LDXA
        PLO     RF
        LDX
        PHI     RF
        DEC     R2
        DEC     R2
        LDN     RF
        XRI     0F8H            ; a LOAD: LTOS is starting. Else a program (RUNIT)
        BZ      SPEC1
        LDI     LOW(LSON)
        PLO     RD
        LDN     RD
        LBZ     OUT
        LOAD    RF, K_SHHOOK    ; a script running (MAIN goes to SH's stub, $2E00; its end empties the first byte only)?
        LDA     RF
        BZ      GO1
        LDN     RF
        XRI     HIGH(SHSTB)
        BZ      SPEC2
GO1:    LDI     LOW(TSPEC)
        PLO     RD
        SEP     R4
        DW      INTAB
        BNZ     ONQ
SPEC2:  LDI     1
SPEC1:  PLO     R9              ; (0: starting)
        SEP     R4              ; part 2 says what the name is (RB), or DF = 1: nothing to log
        DW      PART2
        LBDF    OUT
        SEP     R4
        DW      WHO
        LBDF    OUT

; ---- the sector being filled, and its first blank line (RA)
ONQ:    SEP     R4
        DW      SECT
        BDF     NEXT
        LOAD    RA, BUF+RECLEN
FS1:    LDN     RA
        XRI     ' '
        BZ      REC
        GLO     RA
        ADI     RECLEN
        PLO     RA
        BNF     FS1
        GHI     RA
        ADI     1
        PHI     RA
        XRI     HIGH(BUF+200H)
        BNZ     FS1
NEXT:   SEP     R4              ; full (or it cannot be used): the next, emptied
        DW      PART2
        LBDF    OUT
        SEP     R4
        DW      NXSEC
        LBDF    OUT

; ---- the line at RA: 2027-01-01 17:33:50 NAME
REC:    LDI     8BH             ; the clock's register B: $FF = no clock
        SEP     R4
        DW      CRD
        PLO     RF              ; RF.0 = B: bit 2 binary, bit 1 24-hour
        XRI     0FFH
        BNZ     CL1
        LDI     19              ; no clock: a line of dashes
        PLO     RC
CL0:    LDI     '-'
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     CL0
        LBR     CL9
CL1:    LDI     0               ; register A: wait while it updates (at most ~2 ms)
        PLO     RC
CL2:    LDI     8AH
        SEP     R4
        DW      CRD
        ANI     80H
        BZ      CL3
        DEC     RC
        GLO     RC
        BNZ     CL2
CL3:    LDI     '2'
        STR     RA
        INC     RA
        LDI     '0'
        STR     RA
        LDI     LOW(CTAB)
        PLO     RD
CL4:    LDN     RD
        SEP     R4
        DW      CRD
        PHI     R8              ; R8.1 = as read (the hour's PM bit)
        ANI     7FH
        PLO     R9
        LDI     0
        PHI     R9
        GLO     RF
        ANI     04H
        BZ      CL6             ; BCD already: two digits
        LDN     RD              ; binary: the year counts from 1972
        XRI     89H
        BNZ     CL5
        GLO     R9
        SMI     28
        PLO     R9
CL5:    GLO     R9              ; to BCD: R9.1 the tens x 16
        SMI     10
        BNF     CL6
        PLO     R9
        GHI     R9
        ADI     10H
        PHI     R9
        BR      CL5
CL6:    GHI     R9
        STR     R2
        GLO     R9
        OR
        PLO     R9
        LDA     RD              ; the hour on a 12-hour clock
        XRI     84H
        BNZ     CL8
        GLO     RF
        ANI     02H
        BNZ     CL8
        GLO     R9
        XRI     12H
        BNZ     CL7
        PLO     R9
CL7:    GHI     R8
        SHL
        BNF     CL8
        GLO     R9              ; PM: + 12 in BCD (8 and 9: + 18H)
        ANI     08H
        BZ      CL7A
        LDI     6
CL7A:   ADI     12H
        STR     R2
        GLO     R9
        ADD
        PLO     R9
CL8:    INC     RA
        GLO     R9
        SHR
        SHR
        SHR
        SHR
        ORI     '0'
        STR     RA
        INC     RA
        GLO     R9
        ANI     0FH
        ORI     '0'
        STR     RA
        INC     RA
        LDA     RD
        STR     RA
        LDN     RD
        LBNZ    CL4
CL9:    INC     RA
; the name at RB, in capitals (8 characters at most: a program's extension follows its name; LTOS START: 10)
        GHI     RB
        XRI     HIGH(STXT)
        BZ      NM0
        LDI     0FEH
NM0:    ADI     10
        PLO     RC
NM1:    LDN     RB
        SMI     21H
        BNF     NM9
        LDA     RB
        XRI     '.'             ; (BOUNCE.STL: BOUNCE)
        BZ      NM9
        XRI     '.'
        SMI     'a'
        BNF     NM2
        SMI     20H
NM2:    ADI     'a'
        ANI     7FH             ; (STXT's space: $C0)
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     NM1
NM9:    LDI     LOW(LSLBA)
        PLO     RD
        LDN     RD
        PHI     R8
        LOAD    RF, BUF
        SEP     R4
        DW      WRJ
OUT:    SEP     R5

PART2:  LDI     SELF+1          ; part 2 -> $7700. DF = 1: not read
        SEP     R4
        DW      MINE
        LDI     HIGH(OWN)
        PHI     RF
        LBR     RDJ
MINE:   PLO     R7              ; R8:R7 = D, RF.0 = 0
        LDI     0
        PHI     R7
        PLO     R8
        PHI     R8
        PLO     RF
        SEP     R5
; CRD: D = a clock register's select -> what is in it
CRD:    STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        SEP     R5
; INTAB: D = 0 if the 8-byte name at RB is one of the names at RD (each ends with its space, the last with 0 after it)
INTAB:  LDN     RD
        BZ      INT9
        GHI     RB
        PHI     RC
        GLO     RB
        PLO     RC
INT1:   LDA     RD
        STR     R2
        LDA     RC
        XOR
        BNZ     INT2
        LDN     R2
        XRI     ' '
        BNZ     INT1
        SEP     R5
INT2:   LDN     R2
        XRI     ' '
        BZ      INTAB
        LDA     RD
        STR     R2
        BR      INT2
INT9:   LDI     1
        SEP     R5
; SECT: the log's sector LSCUR -> BUF; R8:R7 its number. DF = 1: not readable, or not the log's (HDR)
SECT:   LDI     LOW(LSCUR)
        PLO     RD
        LDN     RD
        STR     R2
        LDI     LOW(LSLBA+3)
        PLO     RD
        LDN     RD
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
        LOAD    RF, BUF
        SEP     R4
        DW      RDJ
        BDF     SE9
        LDI     LOW(HDR)
        PLO     RD
SE1:    LDA     RD
        BZ      SE2
        STR     R2
        LDA     RF
        XOR
        BZ      SE1
        SMI     0               ; DF = 1
SE9:    SEP     R5
SE2:    SHR
        SEP     R5
P1END:                          ; (512 bytes at most; what RD reaches, RDJ too, in $6Cxx: build.py checks)

        ORG     7700H           ; ==== part 2, LBA 87
OWN:    DB      'LC IDE CRON '
OWNSH:  DB      'SH ',0
TPIPE:  DB      'PIPE LOGIN ',0  ; (LOGIN: LTOS runs it itself at a start, and has a log of its own)
TLC:    DB      'LC ',0
TWORD:  DB      'SH STELLAR ',0
STXT:   DB      'LTOS',0C0H,'START',0
SHSTB   EQU     2E00H
; WHO: R9.0 = 0: LTOS is starting, 1: the program FNAME (RB). RB = the name to log; DF = 1: nothing
WHO:    GLO     R9
        BNZ     PROG
; not a start when a STELLAR app has just ended (RETMK): that mark is used up (by LOGIN, when there is a password)
        LOAD    RB, STXT
        LOAD    RF, LGLINE
        LOAD    RC, RETMK
        LDN     RC
        XRI     0F0H
        PLO     R9
        LDN     RF
        BNZ     ST1
        STR     RC
ST1:    GLO     R9
        BZ      WNO
        LDI     LOW(LSON)
        PLO     RD
        LDN     RD
        BZ      WNO
WYES:   LDI     0
        SHR
        SEP     R5
WNO:    SMI     0
        SEP     R5
PROG:   LDI     HIGH(OWN)
        PHI     RD
        LOAD    RF, K_SHHOOK    ; a script's command: not logged ...
        LDA     RF
        BZ      PR2
        LDN     RF
        XRI     HIGH(SHSTB)
        BNZ     PR2
        LDI     LOW(OWNSH)      ; (SH itself, read again after a program used its RAM: never)
        PLO     RD
        SEP     R4
        DW      INTAB
        LBZ     PNO
        LOAD    RC, LSALL
        LDN     RC
        BNZ     PR2
        LOAD    RF, SARGT0      ; ... but for LC's, IDE's, CRON's own scripts (/_LC ...): what they run was asked for
        SEP     R4
        DW      UNDER
        LBNZ    PNO
        LDI     LOW(OWN)        ; (not LC, IDE, CRON coming back at their end)
        PLO     RD
        SEP     R4
        DW      INTAB
        LBZ     PNO
PR2:    LDI     LOW(TPIPE)
        PLO     RD
        SEP     R4
        DW      INTAB
        LBZ     PNO
        LDI     LOW(TLC)        ; LC -r: LTOS brings LC back after a STELLAR app
        PLO     RD
        SEP     R4
        DW      INTAB
        BNZ     PR3
        SEP     R4
        DW      TYPED
        INC     RF
        INC     RF
        INC     RF
        LDA     RF
        XRI     '-'
        LBNZ    PYES
        LDN     RF
        ANI     0DFH
        XRI     'R'
        LBZ     PNO
        LBR     PYES
PR3:    LDI     LOW(TWORD)      ; SH, STELLAR: the word typed
        PLO     RD
        SEP     R4
        DW      INTAB
        LBNZ    PYES
        SEP     R4
        DW      TYPED
        GHI     RF
        PHI     RB
        GLO     RF
        PLO     RB
        GHI     RB              ; SH NAME: that name ("SH" alone: SH)
        PHI     RF
        GLO     RB
        PLO     RF
        LDA     RF
        ANI     0DFH
        XRI     'S'
        LBNZ    BASE
        LDA     RF
        ANI     0DFH
        XRI     'H'
        LBNZ    BASE
        LDA     RF
        XRI     ' '
        LBNZ    BASE
SHS:    LDN     RF
        LBZ     PYES
        XRI     ' '
        BNZ     SHN
        INC     RF
        BR      SHS
SHN:    GHI     RF
        PHI     RB
        GLO     RF
        PLO     RB
        SEP     R4              ; (SH /_LC: LC's own, not a program of anyone's)
        DW      UNDER
        LBZ     PNO
BASE:   GHI     RB              ; a path: the name after its last /
        PHI     RF
        GLO     RB
        PLO     RF
BA1:    LDA     RF
        XRI     '/'
        BNZ     BA2
        GHI     RF
        PHI     RB
        GLO     RF
        PLO     RB
        LBR     BA1
BA2:    XRI     '/'
        SMI     21H
        LBDF    BA1
        GHI     RB              ; STELLAR NAME (typed, or by LC): that name
        PHI     RF
        GLO     RB
        PLO     RF
        LDI     LOW(TWORD+3)
        PLO     RD
BA3:    LDA     RD
        STR     R2
        LDA     RF
        XOR
        BZ      BA4
        XRI     20H             ; (a small letter: the same; but not the word's end for its space)
        LBNZ    PYES
        LDN     R2
        XRI     ' '
        LBZ     PYES
BA4:    GLO     RD
        XRI     LOW(TWORD+11)   ; all of it, with its space?
        BNZ     BA3
BA5:    LDN     RF              ; what follows
        LBZ     PYES
        XRI     ' '
        BNZ     BA6
        INC     RF
        BR      BA5
BA6:    GHI     RF
        PHI     RB
        GLO     RF
        PLO     RB
        LBR     BASE
PYES:   LDI     HIGH(LSSIG)
        PHI     RD
        LBR     WYES
PNO:    LBR     WNO
; TYPED: RF -> the word typed (RB = FNAME)
TYPED:  GLO     RB
        ADI     UKWOFF
        PLO     RC
        GHI     RB
        ADCI    0
        PHI     RC
        LDA     RC
        PHI     RF
        LDN     RC
        PLO     RF
        SEP     R5
; UNDER: D = 0 if the text at RF starts with _ or /_
UNDER:  LDN     RF
        XRI     '/'
        BNZ     UN1
        INC     RF
UN1:    LDN     RF
        XRI     '_'
        SEP     R5
; NXSEC: on to the log's next sector: emptied, and LSCUR kept (part 1 written back) - in that order, so if the power goes
;        in between it is done again. Then in BUF: RA its first line. DF = 1: not the log's, or the card failed
NXSEC:  LDI     LOW(LSSECS)
        PLO     RD
        LDA     RD
        STR     R2
        LDN     RD
        ADI     1
        STR     RD
        XOR
        BNZ     NX1
        STR     RD
NX1:    SEP     R4
        DW      SECT
        BDF     NX9
        LOAD    RA, BUF+RECLEN  ; its lines: spaces up to their CR LF (those stay)
NX2:    LDN     RA
        SMI     ' '
        BNF     NX3
        LDI     ' '
        STR     RA
NX3:    INC     RA
        GHI     RA
        XRI     HIGH(BUF+200H)
        BNZ     NX2
        LOAD    RF, BUF
        SEP     R4
        DW      WRJ
        BDF     NX9
        LDI     SELF
        SEP     R4
        DW      MINE
        LDI     HIGH(LSSIG)
        PHI     RF
        SEP     R4
        DW      WRJ
        BDF     NX9
        LOAD    RA, BUF+RECLEN
        LBR     SECT
NX9:    SEP     R5
P2END:
        END
