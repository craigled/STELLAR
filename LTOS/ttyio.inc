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
; RKEY: D = the next key: ESC [ A B C D: KUP KDN KRT KLT; [5~ [6~: KPGUP KPGDN; [H [1~ [7~: KHOME; [F [4~ [8~: KEND (ESC O x
;   as ESC [ x); a lone Esc 1BH; any other sequence 0. (R9 RB RC used)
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
        SMI     40H
        LBDF    RK6             ; a letter
        GLO     RB
        PHI     RB              ; RB.1: its first digit
RK3:    SEP     R4              ; to the sequence's end
        DW      ESCW
        LBNF    RK0
        PLO     RB
        SMI     40H
        LBNF    RK3
        GHI     RB
        PLO     RB
        LOAD    R9, DIGT
        LBR     RK7
RK6:    LOAD    R9, LETT
RK7:    LDA     R9
        LBZ     RK0
        STR     R2
        GLO     RB
        XOR
        LBZ     RK7A
        INC     R9
        LBR     RK7
RK7A:   LDN     R9
        PLO     RC
RK8:    GLO     RC
        SEP     R5
LETT:   DB      'A',KUP,'B',KDN,'C',KRT,'D',KLT,'H',KHOME,'F',KEND,0
DIGT:   DB      '5',KPGUP,'6',KPGDN,'1',KHOME,'7',KHOME,'4',KEND,'8',KEND,0
