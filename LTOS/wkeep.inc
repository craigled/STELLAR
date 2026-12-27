; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; wkeep.inc - shared by COPY.PRG and SORT.PRG: the kernel has one writer (redir.asm's, for "> NAME"); a program that
; writes a file of its own through it puts the line's > aside first, and back after.
;   WKEEP   the writer as it is - K_RDIR, its variables, the part of a sector in OBUF - to $7700-$7933 (free RAM above
;           LTOS's buffers); K_RDIR = 0.   WBACK  all of it back.
;   WOPEN   RD -> an 11-byte name; WDIR = its folder: that file opened for writing, from nothing (one that is there is
;           as it was until KS_RCLOSE). DF = 1: it could not be (said why).
;   WSECT   OBUF (512 bytes) is the file's next sector. DF = 1: the card is full, or failed (KS_RERR says which)
;   FREADX  the file KS_FOPEN opened: its next sector to RF, RC = its bytes, DF = 1 the end (D = 2: not readable)
; WKEEP, WBACK use RB RD RF; the others every register but R2-R6.
FREADX  EQU     KS_FREAD + 6    ; (past FREAD's LOAD RF, DATBUF: build.py checks it)
WKB     EQU     7700H           ; OBUF's 512
WKV     EQU     7900H           ; RVARS' 50, K_RDIR
WKN     EQU     50
WKEEP:  LOAD    RD, KS_OBUF
        LOAD    RF, WKB
        SEP     R4
        DW      WK512
        LOAD    RD, KS_RVARS
        LOAD    RF, WKV
        SEP     R4
        DW      WK50
        LOAD    RD, K_RDIR
        LDN     RD
        STR     RF
        LDI     0
        STR     RD
        SEP     R5
WBACK:  LOAD    RD, WKB
        LOAD    RF, KS_OBUF
        SEP     R4
        DW      WK512
        LOAD    RD, WKV
        LOAD    RF, KS_RVARS
        SEP     R4
        DW      WK50
        LDN     RD
        PLO     RB
        LOAD    RD, K_RDIR
        GLO     RB
        STR     RD
        SEP     R5
WK512:  LDI     0               ; 256 x 2 bytes, RD -> RF
        PLO     RB
WK1:    LDA     RD
        STR     RF
        INC     RF
        LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    WK1
        SEP     R5
WK50:   LDI     WKN
        PLO     RB
WK2:    LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    WK2
        SEP     R5
WOPEN:  LOAD    RF, KS_RNAME
        LDI     11
        PLO     RB
WO1:    LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    WO1
        LOAD    RD, KS_RAPP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_ROPEN
        LBDF    WO9
        LOAD    RD, KS_RISF     ; ours: nothing may be printed until it is closed (but by K_TTY)
        LDI     1
        STR     RD
        LOAD    RD, K_RDIR
        LDI     1
        STR     RD
WO9:    SEP     R5
WSECT:  SEP     R4
        DW      KS_RFLUSH
        LOAD    RD, KS_RERR
        LDN     RD
        LBZ     WS1
        LDI     1
WS1:    SHR
        SEP     R5
