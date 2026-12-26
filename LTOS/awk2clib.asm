; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; awk2clib.asm - the source of AWK2C.LIB: the runtime of the C programs AWK2C makes from awk programs. awk2clib.py
;   turns it into out/AWK2C.LIB: AWK's own runtime (awk.asm's lines between >>LIB and <<LIB) is put in at ;#AWK,
;   tools.inc and flist.inc at their INCLs, the kernel's names it needs as EQUs, the comments left out. CC copies the
;   file into a program that says  extern "AWK2C.LIB";  - the C program calls these (values in RF, RD, RC; the
;   answer in RD - CC's extern):
;     awinit(fs, files)  the start: fs = -F's character (0: none); files = 1: there are files to read (the names
;                        typed after the program's name). 0 back: a mistake (said) - stop.
;     awline()           the next line of the files -> 1 (NR, FNR, $0, the fields made), 0: no more (or exit ran)
;     awo(op)            a step with nothing after it (AWK's steps: awk.asm's O... numbers); op 0: a part starts
;                        (the value stack empty). OJF / OJT: 1 back if the step would jump.
;     awv(op, n)         a step and a byte (a variable, how many values)
;     awn(hi, lo)        OPUSHN: the number hi x 65536 + lo
;     aws(op, text)      OPUSHS / OPUSHV: the 0-ended text at that address
;   AWK's registers while a step runs: R7 the step, R8 the value stack's top (kept in AWSP between steps).
;   Memory: the code and its variables in the program; the buffers below $6C00 (BUFS: the program must end
;   before them - awinit checks) and in $7700-$7BFF (VSTK, FLDS; TMPH as AWK's).
;#AWK
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        LBR     K_MAIN
NEAR:   LBR     RERR            ; (AWK's "near: " is the compiler's - not here)
USE:    SEP     R4
        DW      K_PIN
        DB      'give the names of the files to read',0DH,0AH,0
        LBR     K_MAIN
BIGP:   SEP     R4
        DW      K_PIN
        DB      'AWK2C: the program is too big for its buffers - make the awk program smaller.',0DH,0AH,0
        LBR     K_MAIN
; the buffers
VARS    EQU     6C00H - (VMAX * 8 + LMAX + 1 + FLMAX * 13 + VHN)
BUFS    EQU     VARS
LBUF    EQU     VARS + VMAX * 8
FLBUF   EQU     LBUF + LMAX + 1
VHEAP   EQU     FLBUF + FLMAX * 13
VHE     EQU     VHEAP + VHN
VSTK    EQU     7700H
VSTKE   EQU     VSTK + VSTKN * 5
FLDS    EQU     VSTKE

; awinit(fs, files): RF.0 = -F's character, RD.0 = 1: files to read
awinit: LOAD    RA, 032DH       ; built for this kernel?
        LDA     RA
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RA
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        LDI     HIGH(_BEND)     ; the program ends before the buffers?
        SMI     HIGH(BUFS)
        LBNF    WAI0
        LBNZ    BIGP
        LDI     LOW(_BEND)
        SMI     LOW(BUFS)
        LBZ     WAI0
        LBDF    BIGP
WAI0:    GLO     RF
        STXD
        GLO     RD
        STXD
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, ZBEG        ; AWK's variables: 0
        LOAD    RC, ZEND - ZBEG
WAI1:    LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    WAI1
        GHI     RC
        LBNZ    WAI1
        LOAD    RD, OPENF       ; no file open yet (not in ZBEG..ZEND: what was in RAM there, or the first file is not read)
        LDI     0
        STR     RD
        LOAD    RD, VARS        ; the program's variables: 0
        LOAD    RC, VMAX * 8
WAI2:    LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    WAI2
        GHI     RC
        LBNZ    WAI2
        LOAD    RD, VHP
        LDI     HIGH(VHEAP)
        STR     RD
        INC     RD
        LDI     LOW(VHEAP)
        STR     RD
        LOAD    RD, TOKP        ; (nothing to say "near")
        LDI     HIGH(KONE)
        STR     RD
        INC     RD
        LDI     LOW(KONE)
        STR     RD
        LOAD    RD, VARS + 4 * 8        ; FS, OFS: " "
        SEP     R4
        DW      SETSP
        LOAD    RD, VARS + 5 * 8
        SEP     R4
        DW      SETSP
        IRX
        LDXA
        PLO     RB              ; RB.0 = files?
        LDX
        PHI     RB              ; RB.1 = -F's
        BZ      WAI3
        LOAD    RD, FSB         ; -F c: FS = c
        GHI     RB
        STR     RD
        LOAD    RD, VARS + 4 * 8 + 2
        LDI     LOW(FSB)
        STR     RD
        DEC     RD
        LDI     HIGH(FSB)
        STR     RD
WAI3:    LOAD    RD, AWSP        ; the value stack empty
        LDI     HIGH(VSTK)
        STR     RD
        INC     RD
        LDI     LOW(VSTK)
        STR     RD
        LOAD    RD, TMPP
        LDI     HIGH(TMPH)
        STR     RD
        INC     RD
        LDI     LOW(TMPH)
        STR     RD
        GLO     RB
        BZ      WAI9
        LOAD    RD, NEEDF
        GLO     RB
        STR     RD
        LOAD    RD, KS_ARGP     ; the names: what was typed after the program's name
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        SEP     R4
        DW      FLIST
        LOAD    RD, FLN
        LDN     RD
        LBNZ    WAI9
        SEP     R4
        DW      K_PIN
        DB      'No file matches.',0DH,0AH,0
        LBR     K_MAIN
WAI9:    LOAD    RD, 1
        SEP     R5

; awline(): the next line -> RD = 1 (NR, FNR, the fields); 0: no more lines, or exit ran
awline: LOAD    RD, EXITF
        LDN     RD
        LBNZ    WAL0
        LOAD    RD, NEEDF
        LDN     RD
        LBNZ    WAL1
WAL0:    LOAD    RD, 0
        SEP     R5
WAL1:    LOAD    RD, OPENF       ; a file open?
        LDN     RD
        LBNZ    WAL5
WAL2:    LOAD    RD, FI          ; the next one (FI .. FLN)
        LDN     RD
        PLO     RC
        STR     R2
        LOAD    RD, FLN
        LDN     RD
        SM
        LBZ     WAL0
        SEP     R4
        DW      FLGET
        LOAD    RF, NAMEP
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        SEP     R4
        DW      KS_FINDN
        LBDF    WAL4             ; (gone: the next)
        SEP     R4
        DW      KS_FOPEN
        LOAD    RD, NAMEP       ; FILENAME: NAME.EXT
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RF, FNTXT
        SEP     R4
        DW      NM2TX
        GLO     RF
        SMI     LOW(FNTXT)
        STR     R2
        LOAD    RD, FNLEN
        LDN     R2
        STR     RD
        LOAD    RD, FNRV        ; FNR, SREM: 0
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, SREM
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, OPENF
        LDI     1
        STR     RD
WAL5:    SEP     R4              ; its next line
        DW      GLINE
        LBDF    WAL3
        LOAD    RD, NRV
        SEP     R4
        DW      INC32
        LOAD    RD, FNRV
        SEP     R4
        DW      INC32
        SEP     R4
        DW      SPLIT
        LOAD    RD, 1
        SEP     R5
WAL3:    LOAD    RD, OPENF       ; it has ended: the next file
        LDI     0
        STR     RD
WAL4:    LOAD    RD, FI
        LDN     RD
        ADI     1
        STR     RD
        LBR     WAL2

; awo(op), awv(op, n), awn(hi, lo), aws(op, text): a step into AWSTEP, run; RD = 1 if it jumped (OJF / OJT)
awo:    LDI     0
        PLO     RD
awv:    LOAD    RA, AWSTEP
        GLO     RF
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        INC     RA
        LDI     0
        STR     RA
        GLO     RF
        LBNZ    AWRUN
        LOAD    RD, AWSP        ; op 0: a part starts - the value stack empty, the made texts free
        LDI     HIGH(VSTK)
        STR     RD
        INC     RD
        LDI     LOW(VSTK)
        STR     RD
        LOAD    RD, TMPP
        LDI     HIGH(TMPH)
        STR     RD
        INC     RD
        LDI     LOW(TMPH)
        STR     RD
        SEP     R5
awn:    LOAD    RA, AWSTEP
        LDI     OPUSHN
        STR     RA
        INC     RA
        GHI     RF
        STR     RA
        INC     RA
        GLO     RF
        STR     RA
        INC     RA
        GHI     RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        LBR     AWRUN
aws:    LOAD    RA, AWSTEP
        GLO     RF
        STR     RA
        INC     RA
        GHI     RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        INC     RA
        LDI     0               ; its length
        PLO     RC
WAS1:    LDA     RD
        LBZ     WAS2
        INC     RC
        LBR     WAS1
WAS2:    GLO     RC
        STR     RA
AWRUN:  LOAD    R7, AWSTEP
        LOAD    RD, AWSP
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        LDA     R7              ; its routine (DTAB) into AWCALL
        SHL
        ADI     LOW(DTAB)
        PLO     RF
        LDI     HIGH(DTAB)
        ADCI    0
        PHI     RF
        LOAD    RD, AWCALL + 1
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
AWCALL: SEP     R4              ; (patched)
        DW      0
        LOAD    RD, AWSP
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        LOAD    RD, 0           ; jumped: R7 = the step's place given (0)
        GHI     R7
        LBNZ    WAR9
        GLO     R7
        LBNZ    WAR9
        INC     RD
WAR9:    SEP     R5

; OUTC: D on the screen (a line's end: counted, a screen at a time). Every register kept.
OUTC:   XRI     0AH
        LBZ     OUNL
        XRI     0AH
        LBR     K_OUT           ; (the kernel's: the screen, or a file with >)
OUNL:   GHI     RA
        STXD
        GLO     RA
        STXD
        GHI     RB
        STXD
        GLO     RB
        STXD
        GHI     RF
        STXD
        GLO     RF
        STXD
        GHI     RD
        STXD
        GLO     RD
        STXD
        SEP     R4
        DW      NEWLN
        IRX
        LDXA
        PLO     RD
        LDXA
        PHI     RD
        LDXA
        PLO     RF
        LDXA
        PHI     RF
        LDXA
        PLO     RB
        LDXA
        PHI     RB
        LDXA
        PLO     RA
        LDX
        PHI     RA
        SEP     R5
        INCL    "tools.inc"
        INCL    "flist.inc"
AWSP:   DS      2
AWSTEP: DS      6
OPENF:  DS      1
