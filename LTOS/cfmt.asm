; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; cfmt.asm - CFMT.PRG: CFMT [-w] name - a .C or .SC file laid out: each line indented 4 spaces for each { it is
;   inside (a line starting with } one less), no spaces or tabs at a line's end, CR LF as LF. Nothing inside
;   "...", '...' or a comment changes, and a line that starts inside a /* */ comment is left as it is (its end's
;   spaces apart), so the compiler sees the same program (verify_cfmt.py: every /SRC example through CFMT, then
;   tsn.py: the same .ASM).
;   CFMT name      the file laid out, to the output (the screen, or > file); the file not changed
;   CFMT -w name   the file itself laid out (written again): up to 11,264 bytes laid out
; The file is read a line at a time (up to 511 characters a line). IDE's ^F runs CFMT -w.
; Memory: the code from $3000; -w's text $4000-$6BFF; a line $7800 (512); the variables $7A00.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

WB      EQU     4000H           ; -w: the text laid out
WBTOP   EQU     6C00H
LB      EQU     7800H           ; a line (511 + 0)
LBMAX   EQU     511
VARS    EQU     7A00H           ; 0 at the start:
WFL     EQU     7A00H           ;  1: -w
DEPTH   EQU     7A01H           ;  the { } depth at the line's start
INCOM   EQU     7A02H           ;  1: inside a /* */ comment
SREM    EQU     7A03H           ;  (2) GETB: the bytes left in DATBUF
SPTR    EQU     7A05H           ;  (2) and where
WP      EQU     7A07H           ;  (2) -w: where the next byte goes
NL      EQU     7A09H           ;  (2) the lines
SDIR    EQU     7A0BH           ;  (2) the file's folder (WDIR), for -w's save
N11     EQU     7A10H           ;  its 11-byte name
NAMEB   EQU     7A20H           ;  the name typed (64)
VEND    EQU     7A60H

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
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, VARS
        LDI     VEND - VARS
        PLO     RC
ZV:     LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    ZV
        LOAD    RD, WP
        LDI     HIGH(WB)
        STR     RD
        INC     RD
        LDI     LOW(WB)
        STR     RD
; ---- [-w] name
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        XRI     '-'
        LBNZ    AR2
        INC     RF
        LDA     RF
        ANI     0DFH
        XRI     'W'
        LBNZ    USE
        LDN     RF
        XRI     ' '
        LBNZ    USE
        LOAD    RD, WFL
        LDI     1
        STR     RD
        SEP     R4
        DW      K_SKIPSP
AR2:    LDN     RF
        LBZ     USE
        LOAD    RD, NAMEB
        LDI     63
        PLO     RC
AR3:    LDN     RF
        LBZ     AR4
        XRI     ' '
        LBZ     AR4
        LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBZ     USE
        LBR     AR3
AR4:    LDI     0
        STR     RD
        LOAD    RF, NAMEB
        LOAD    RD, N11
        SEP     R4
        DW      K_PARSE
        LBDF    BADN
        LOAD    RD, KS_WDIR     ; its folder, kept
        LDA     RD
        PLO     RC
        LDN     RD
        PLO     RB
        LOAD    RD, SDIR
        GLO     RC
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        LOAD    RD, N11
        SEP     R4
        DW      KS_FINDN
        LBDF    NOF
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    NOF
        SEP     R4
        DW      KS_FOPEN
; ==== each line
LINE:   SEP     R4
        DW      RDLINE          ; RA = its end (past the spaces taken off), DF = 1: no more
        LBDF    DONE
        LOAD    RD, NL
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        INC     RC
        GLO     RC
        STR     RD
        DEC     RD
        GHI     RC
        STR     RD
        LOAD    RF, LB          ; RF = the text from here on
        LOAD    RD, INCOM       ; inside a comment: as it is
        LDN     RD
        LBNZ    LN5
LN1:    LDN     RF              ; its own indent: gone
        XRI     ' '
        LBZ     LN2
        LDN     RF
        XRI     09H
        LBNZ    LN3
LN2:    INC     RF
        LBR     LN1
LN3:    LDN     RF              ; empty: an empty line
        LBZ     LN9
        LOAD    RD, DEPTH       ; the indent: the depth, less the }s it starts with
        LDN     RD
        PLO     RC
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
LN4:    LDA     RD
        XRI     '}'
        LBNZ    LN4B
        GLO     RC
        LBZ     LN4
        DEC     RC
        LBR     LN4
LN4B:   GLO     RC              ; 4 spaces each
        LBZ     LN5
        LDI     ' '
        SEP     R4
        DW      OUTC
        LDI     ' '
        SEP     R4
        DW      OUTC
        LDI     ' '
        SEP     R4
        DW      OUTC
        LDI     ' '
        SEP     R4
        DW      OUTC
        DEC     RC
        LBR     LN4B
LN5:    GHI     RF              ; the text, then the depth after it
        STXD
        GLO     RF
        STXD
LN6:    LDA     RF
        LBZ     LN7
        SEP     R4
        DW      OUTC
        LBR     LN6
LN7:    IRX
        LDXA
        PLO     RF
        LDX
        PHI     RF
        SEP     R4
        DW      SCAN
LN9:    LDI     0AH
        SEP     R4
        DW      OUTC
        LBR     LINE

; SCAN: the text at RF -> DEPTH (the { } outside strings, characters and comments) and INCOM
SCAN:   LOAD    RD, INCOM
        LDN     RD
        LBNZ    SCC             ; still inside /* */
SC1:    LDA     RF
        LBZ     SC9
        PLO     RC
        XRI     '{'
        LBNZ    SC2
        LOAD    RD, DEPTH
        LDN     RD
        ADI     1
        LBZ     SC1             ; (255 at most)
        STR     RD
        LBR     SC1
SC2:    GLO     RC
        XRI     '}'
        LBNZ    SC3
        LOAD    RD, DEPTH
        LDN     RD
        LBZ     SC1
        SMI     1
        STR     RD
        LBR     SC1
SC3:    GLO     RC
        XRI     22H
        LBZ     SCQ
        GLO     RC
        XRI     27H
        LBZ     SCQ
        GLO     RC
        XRI     '/'
        LBNZ    SC1
        LDN     RF
        XRI     '/'
        LBZ     SC9             ; //: the rest of the line
        LDN     RF
        XRI     '*'
        LBNZ    SC1
        INC     RF              ; /*
        LOAD    RD, INCOM
        LDI     1
        STR     RD
SCC:    LDA     RF              ; inside a comment: to its */
        LBZ     SC9
        XRI     '*'
        LBNZ    SCC
        LDN     RF
        XRI     '/'
        LBNZ    SCC
        INC     RF
        LOAD    RD, INCOM
        LDI     0
        STR     RD
        LBR     SC1
SCQ:    LDA     RF              ; "..." or '...' (RC.0 the quote): \ takes the next one with it
        LBZ     SC9
        PLO     RB
        XRI     5CH
        LBNZ    SCQ2
        LDA     RF
        LBZ     SC9
        LBR     SCQ
SCQ2:   GLO     RB
        STR     R2
        GLO     RC
        XOR
        LBNZ    SCQ
        LBR     SC1
SC9:    SEP     R5

; ---- the end: -w: saved; said
DONE:   LOAD    RD, WFL
        LDN     RD
        LBZ     DN9
        LOAD    RD, WP          ; RC = the bytes
        LDA     RD
        SMI     HIGH(WB)
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, SDIR        ; into its folder again
        LDA     RD
        PLO     RB
        LDN     RD
        PHI     RB
        LOAD    RD, KS_WDIR
        GLO     RB
        STR     RD
        INC     RD
        GHI     RB
        STR     RD
        LOAD    RA, WB
        LOAD    RD, N11
        SEP     R4
        DW      K_SAVER
        LBDF    SVBAD
        LOAD    RF, NAMEB
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ' laid out: ',0
        LOAD    RD, NL
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RD
        GHI     RF
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' lines.',0DH,0AH,0
DN9:    SEP     R5
SVBAD:  SEP     R4
        DW      K_PIN
        DB      'CFMT: it could not be written (the card full?) - the file is as it was.',0DH,0AH,0
        LBR     FAIL

; OUTC: D out - -w: to WB (full: said, nothing saved); else K_OUT. RA RB RC RF kept.
OUTC:   PLO     RE
        LOAD    RD, WFL
        LDN     RD
        LBNZ    OC2
        GHI     RF              ; K_OUT (to a file, it writes sectors): RF RC RB RA kept round it
        STXD
        GLO     RF
        STXD
        GHI     RC
        STXD
        GLO     RC
        STXD
        GHI     RB
        STXD
        GLO     RB
        STXD
        GHI     RA
        STXD
        GLO     RA
        STXD
        GLO     RE
        SEP     R4
        DW      K_OUT
        IRX
        LDXA
        PLO     RA
        LDXA
        PHI     RA
        LDXA
        PLO     RB
        LDXA
        PHI     RB
        LDXA
        PLO     RC
        LDXA
        PHI     RC
        LDXA
        PLO     RF
        LDX
        PHI     RF
        SEP     R5
OC2:    LOAD    RD, WP
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        GHI     R9
        XRI     HIGH(WBTOP)
        LBZ     BIG
        GLO     RE
        STR     R9
        INC     R9
        GLO     R9
        STR     RD
        DEC     RD
        GHI     R9
        STR     RD
        SEP     R5
BIG:    SEP     R4
        DW      K_PIN
        DB      'CFMT -w: more than 11,264 bytes - not changed (CFMT name > file does any size).',0DH,0AH,0
        LBR     FAIL

; RDLINE: the open file's next line -> LB, 0-ended, its end's spaces, tabs and CR taken off. DF = 1: no more.
;   Over 511 characters: said, and stopped (nothing written).
RDLINE: LOAD    RA, LB
        LDI     0
        PHI     RB              ; RB.1: 1 when a byte came
RL1:    SEP     R4
        DW      GETBS
        LBDF    RL8
        PLO     RC
        LDI     1
        PHI     RB
        GLO     RC
        XRI     0AH
        LBZ     RL9
        GLO     RA              ; full?
        XRI     LOW(LB + LBMAX)
        LBNZ    RL2
        GHI     RA
        XRI     HIGH(LB + LBMAX)
        LBZ     LONG
RL2:    GLO     RC
        STR     RA
        INC     RA
        LBR     RL1
RL8:    GHI     RB              ; the end: a last line without LF counts
        LBZ     RLEND
RL9:    GLO     RA              ; its end's spaces, tabs, CR: off
        XRI     LOW(LB)
        LBNZ    RL9A
        GHI     RA
        XRI     HIGH(LB)
        LBZ     RL9C
RL9A:   DEC     RA
        LDN     RA
        XRI     ' '
        LBZ     RL9
        LDN     RA
        XRI     09H
        LBZ     RL9
        LDN     RA
        XRI     0DH
        LBZ     RL9
        INC     RA
RL9C:   LDI     0
        STR     RA
        ADI     0
        SEP     R5
RLEND:  LDI     1
        SHR
        SEP     R5
LONG:   SEP     R4
        DW      K_PIN
        DB      'CFMT: a line over 511 characters - nothing changed.',0DH,0AH,0
        LBR     FAIL
; GETBS: GETB, RA and RB kept (FREAD uses them)
GETBS:  GHI     RA
        STXD
        GLO     RA
        STXD
        GHI     RB
        STXD
        GLO     RB
        STXD
        SEP     R4
        DW      GETB
        PLO     RE
        IRX
        LDXA
        PLO     RB
        LDXA
        PHI     RB
        LDXA
        PLO     RA
        LDX
        PHI     RA
        GLO     RE
        SEP     R5
; PSTR: the text at RF
PSTR:   LDA     RF
        LBZ     PS9
        SEP     R4
        DW      K_OUT
        LBR     PSTR
PS9:    SEP     R5

USE:    SEP     R4
        DW      K_PIN
        DB      'Usage: CFMT [-w] name   (a .C or .SC file laid out; -w: the file itself)',0DH,0AH,0
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     K_MAIN
BADN:   SEP     R4
        DW      K_PIN
        DB      'CFMT: not a file name.',0DH,0AH,0
        LBR     FAIL
NOF:    SEP     R4
        DW      K_PIN
        DB      'CFMT: there is no file ',0
        LOAD    RF, NAMEB
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PCRLF
        LBR     FAIL
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5

        INCL    "getb.inc"
PEND:
        END
