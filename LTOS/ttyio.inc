; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ttyio.inc - the whole-screen programs' terminal (MAN, HEXEDIT; as TODO's and NANO's): the UART directly, a key
;   that comes while the screen is written kept in a ring of 128. The program gives RING (page-aligned), RHEAD,
;   RTAIL (two bytes in that order, 0 at the start) and KUP KDN KRT KLT KPGUP KPGDN KHOME KEND (RKEY's codes).
; ==== the terminal (TODO's): the UART directly; a key that comes while sending goes into the ring
; TPIN: the text after the call. TSTR: the text at R8. (RD RF used)
TPIN:   LDA     R6
        LBZ     TP9
        SEP     R4
        DW      TXB
        LBR     TPIN
TP9:    SEP     R5
TSTR:   LDA     R8
        LBZ     TP9
        SEP     R4
        DW      TXB
        LBR     TSTR
; PNUM8: D in decimal. PNUM: R7 in decimal. (R7 RA RB RD RF used)
PNUM8:  PLO     R7
        LDI     0
        PHI     R7
PNUM:   LOAD    RA, TENS
        LDI     0
        PLO     RB              ; RB.0: a digit out yet
PN1:    LDA     RA
        PHI     RC
        LDA     RA
        PLO     RC
        GHI     RC
        LBNZ    PN2
        GLO     RC
        LBZ     PN9
PN2:    LDI     0
        PHI     RB              ; RB.1: this digit
PN3:    GLO     RC              ; R7 >= it: take it away
        STR     R2
        GLO     R7
        SM
        PLO     RE
        GHI     RC
        STR     R2
        GHI     R7
        SMB
        LBNF    PN4
        PHI     R7
        GLO     RE
        PLO     R7
        GHI     RB
        ADI     1
        PHI     RB
        LBR     PN3
PN4:    GHI     RB
        LBNZ    PN5
        GLO     RB
        LBNZ    PN5
        GLO     RC              ; (the ones: always)
        XRI     1
        LBNZ    PN1
        GHI     RC
        LBNZ    PN1
PN5:    LDI     1
        PLO     RB
        GHI     RB
        ADI     '0'
        SEP     R4
        DW      TXB
        LBR     PN1
PN9:    SEP     R5
TENS:   DW      10000, 1000, 100, 10, 1, 0
        INCL    "ttykey.inc"
; KWAIT: DF = 1 if a key is waiting
KWAIT:  SEP     R4
        DW      RXPOLL
        LOAD    RD, RHEAD
        LDA     RD
        STR     R2
        LDN     RD
        XOR
        LBZ     PP9
        SMI     0
        SEP     R5
LETT:   DB      'A',KUP,'B',KDN,'C',KRT,'D',KLT,'H',KHOME,'F',KEND,0
DIGT:   DB      '5',KPGUP,'6',KPGDN,'1',KHOME,'7',KHOME,'4',KEND,'8',KEND,0
