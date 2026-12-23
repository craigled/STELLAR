; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ttykey.inc - the whole-screen programs' UART and keys (MAN, IDE, HEXEDIT through ttyio.inc; TODO, LTPLAN): a key that
;   comes while the screen is written is kept in a ring of 128. The program gives RING (page-aligned), RHEAD, RTAIL
;   (two bytes in that order, 0 at the start) and the tables LETT and DIGT (RKEY's codes).
; The UART holds ONE character, and an arrow key is three back to back (ESC [ A), 58 instructions each: so once one is
;   read the next is waited for (about a character's time) in a loop short enough to miss none. One that came while the
;   program was busy may still have been lost under the next: the status then says so (bit 1, overrun; reading it clears
;   it), and the character goes into the ring with bit 7 set, "something before this was lost" (RKEY: RKL). The ring
;   full: its newest is made 80H, "something here was lost". An 8-bit character is no key: dropped. (As NANO's: enano.asm)
; TXB: D sent; a key that comes meanwhile kept. (RD RF used)
TXB:    PLO     RF
TX1:    LDI     15H             ; the status: a key in?
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        ANI     01H
        LBZ     TX2
        LDN     R2
        SEP     R4
        DW      RXGOT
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
; RXWAIT: a key that comes within ~20 ms -> the ring. RXPOLL: one that is there. RXGOT: one is, D = the status just
;   read. RD RF.1 used by all three.
RXWAIT: LDI     0
        LSKP
RXPOLL: LDI     1
RXG0:   PLO     RD
RXG1:   LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        ANI     01H
        LBNZ    RXG4
        DEC     RD
        GLO     RD
        LBNZ    RXG1
        SEP     R5
RXG4:   LDN     R2
RXGOT:  STXD
        LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        PHI     RF
        LDI     15H             ; the status again: the loss may have come between the two reads
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        INC     R2
        OR
        ANI     02H
        PLO     RD
        GHI     RF
        SHL
        LBDF    RXG7
        GLO     RD
        LBZ     RXG2
        GHI     RF
        ORI     80H
        PHI     RF
RXG2:   LOAD    RD, RTAIL
        LDN     RD
        ADI     1
        ANI     7FH
        STR     R2
        DEC     RD
        LDN     RD              ; = RHEAD: full
        XOR
        LBZ     RXG5
        INC     RD
        LDN     R2
        STR     RD
        SMI     1
RXG6:   ANI     7FH
        PLO     RD
        LDI     HIGH(RING)
        PHI     RD
        GHI     RF
        STR     RD
RXG7:   LDI     10
        LBR     RXG0
RXG5:   LDI     80H             ; full: the newest one lost too
        PHI     RF
        LDN     R2
        SMI     2
        LBR     RXG6
; POPK: DF = 1 and D = the oldest key in the ring; DF = 0: none
POPK:   LOAD    RD, RHEAD
        LDA     RD
        STR     R2
        LDN     RD
        XOR
        LBZ     PP9
        DEC     RD
        LDN     R2
        ADI     1
        ANI     7FH
        STR     RD
        LDN     R2
        PLO     RD
        LDI     HIGH(RING)
        PHI     RD
        LDN     RD
        SMI     0               ; DF = 1
        SEP     R5
PP9:    SHR                     ; DF = 0
        SEP     R5
; GETK: D = the next key (waits). GETKR: with its bit 7 (something lost before it).
GETK:   SEP     R4
        DW      GETKR
        ANI     7FH
        SEP     R5
GETKR:  SEP     R4
        DW      POPK
        LBDF    GK9
        SEP     R4
        DW      RXWAIT
        LBR     GETKR
GK9:    SEP     R5
; ESCW: the next key if it comes soon (a sequence's next byte): DF = 1, D. DF = 0: none (~90 ms). R9 used.
ESCW:   LDI     5
        PLO     R9
EW1:    SEP     R4
        DW      POPK
        LBDF    GK9
        SEP     R4
        DW      RXWAIT
        DEC     R9
        GLO     R9
        LBNZ    EW1
        SHR
        SEP     R5
; RKEY: D and RC.0 = the next key: ESC [ x (or ESC O x): LETT's code for x; ESC [ n ~: DIGT's for n's first digit; a lone
;   Esc 1BH; any other sequence 0. (R9 RB RC used)
RKEY:   SEP     R4
        DW      GETKR
        PLO     RC
        SHL
        LBDF    RKL
RKA:    GLO     RC
        XRI     1BH
        LBNZ    RK8
        SEP     R4
        DW      ESCW
        LBNF    RK8             ; alone: Esc
        PLO     RB
        SHL
        LBDF    RKLB
        GLO     RB
        XRI     '['
        LBZ     RK2
        XRI     '[' XOR 'O'
        LBZ     RK2
RK0:    LDI     0
        PLO     RC
        LBR     RK8
RK2:    SEP     R4
        DW      ESCW
        LBNF    RK0
        PLO     RB
        SHL
        LBDF    RKLB
        GLO     RB
        SMI     40H
        LBDF    RK6             ; a letter
RKD:    GLO     RB
        PHI     RB              ; RB.1: its first digit
RK3:    SEP     R4              ; to the sequence's end
        DW      ESCW
        LBNF    RK0
        PLO     RB
        SHL
        LBDF    RKLB
        GLO     RB
        SMI     40H
        LBNF    RK3
        GHI     RB
        PLO     RB
        LOAD    R9, DIGT
        LBR     RK7
RK6:    LOAD    R9, LETT
RK7:    SEP     R4
        DW      RKF
        PLO     RC
RK8:    GLO     RC
        SEP     R5
; RKF: RB.0 in the table at R9 -> D (0: not there)
RKF:    LDA     R9
        LBZ     GK9
        STR     R2
        GLO     RB
        XOR
        LBZ     RKF1
        INC     R9
        LBR     RKF
RKF1:   LDN     R9
        SEP     R5
; RKL: RC.0 = a character with something lost before it. [ - an ESC [ whose ESC is gone; one of LETT's - an arrow's (Home's,
;   End's) last; ~ - a longer key's last: nothing; a digit or ; with more right behind it - a longer key from there on;
;   0 - the ring was full: the next is such a character; any other is itself.
RKLB:   GLO     RB
        PLO     RC
RKL:    GLO     RC
        ANI     7FH
        PLO     RC
        PLO     RB
        LBNZ    RKL0
        SEP     R4
        DW      ESCW
        LBNF    RK0
        PLO     RB
        LBR     RKLB
RKL0:   XRI     '['
        LBZ     RK2
        XRI     '[' XOR '~'
        LBZ     RK0
        LOAD    R9, LETT
        SEP     R4
        DW      RKF
        LBZ     RKL1
        PLO     RC
        SEP     R5
RKL1:   GLO     RC
        SMI     '0'
        LBNF    RKA
        SMI     12
        LBDF    RKA
        LOAD    RD, RHEAD       ; (more in the ring?)
        LDA     RD
        STR     R2
        LDN     RD
        XOR
        LBZ     RKA
        LBR     RKD
