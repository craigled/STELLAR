; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; gamekey.inc - the UART and the key queue of COSMO KID and AT-MAN: PUTC, POLL, GETK, ESCALONE, KEYNX. The program has KQH and
;   KQT (one byte each, in that order), KQ (KQN bytes) and ES (0; 1 an Esc read; 2 its [ too; 3 the next key: see KEYNX).
KQN     EQU     64
; PUTC: D to the UART, keys caught meanwhile. Every register kept (D aside).
PUTC:   STXD                    ; (the byte kept on the stack: RE is the BIOS's on every call)
PU1:    LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        SHR
        LBDF    PU3             ; a key
        ANI     10H             ; room for it? (bit 5, shifted)
        LBZ     PU1
        LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        IRX                     ; the byte, from the stack, out
        OUT     DATPORT
        DEC     R2
        SEP     R5
PU3:    LDN     R2
        SEP     R4
        DW      RXGOT
        LBR     PU1
; POLL: a byte from the UART, if one has come, put in the queue, and those right behind it. Every register kept.
;   The UART holds ONE byte and an arrow key is three back to back (ESC [ A), 58 instructions each: once one is read the
;   next is waited for in a loop short enough to miss none. Bit 7 set: something before it was lost while the program
;   was busy (the UART's overrun bit; reading the status clears it, so a status read elsewhere is handed on: RXGOT).
;   The ring full: its newest is made 80H. An 8-bit character: dropped. (ttykey.inc says more)
POLL: LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        ANI     01H
        LBZ     PO9
        LDN     R2
RXGOT:  PLO     RE              ; (D = the status just read, a byte there)
        GLO     RD
        STXD
        GHI     RD
        STXD
        GLO     RF
        STXD
        GHI     RF
        STXD
RXG1:   LDI     10H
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
        GLO     RE
        OR
        ANI     02H
        PLO     RF
        GHI     RF
        SHL
        LBDF    RXG7
        GLO     RF
        LBZ     RXG2
        GHI     RF
        ORI     80H
        PHI     RF
RXG2:   LOAD    RD, KQT
        LDN     RD
        ADI     1
        ANI     KQN - 1
        STR     R2
        DEC     RD
        LDN     RD
        XOR
        LBZ     RXG5            ; full
        INC     RD
        LDN     R2
        STR     RD
        SMI     1
RXG6:   ANI     KQN - 1
        ADI     LOW(KQ)
        PLO     RD
        LDI     HIGH(KQ)
        ADCI    0
        PHI     RD
        GHI     RF
        STR     RD
RXG7:   LDI     10              ; the next one: about a character's time
        PLO     RD
RXG3:   LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        PLO     RE
        ANI     01H
        LBNZ    RXG1
        DEC     RD
        GLO     RD
        LBNZ    RXG3
        IRX
        LDXA
        PHI     RF
        LDXA
        PLO     RF
        LDXA
        PHI     RD
        LDX
        PLO     RD
        SEP     R5
RXG5:   LDI     80H             ; full: the newest one lost too
        PHI     RF
        LDN     R2
        SMI     2
        LBR     RXG6
PO9:    SEP     R5
; GETK: DF = 1 and RC.0 = the next key (POLL first); DF = 0 none
GETK:   SEP     R4
        DW      POLL
        LOAD    RD, KQH
        LDA     RD              ; head = tail: none
        STR     R2
        LDN     RD
        XOR
        LBZ     GK9
        DEC     RD
        LDN     RD
        ADI     LOW(KQ)
        PLO     RC
        LDI     HIGH(KQ)
        ADCI    0
        PHI     RC
        LDN     RC
        PLO     RC
        LDN     RD
        ADI     1
        ANI     KQN - 1
        STR     RD
        SMI     0
        SEP     R5
GK9:    ADI     0
        SEP     R5
; ESCALONE: after an Esc: DF = 1 if nothing follows it soon (a lone Esc); else the rest of the sequence read
ESCALONE: LDI   60
        PLO     R7
EA1:    SEP     R4
        DW      GETK
        LBDF    EA5
        LDI     40
        PLO     RB
EA2:    DEC     RB
        GLO     RB
        LBNZ    EA2
        DEC     R7
        GLO     R7
        LBNZ    EA1
        SMI     0
        SEP     R5
EA5:    SEP     R4              ; [ and its letter: read and dropped
        DW      GETK
        ADI     0
        SEP     R5
; KEYNX: the next key put with those before it: DF = 0 no key. DF = 1: RC.0 = it, D = 1: an arrow's letter; D = 0: any other key
;   (an Esc is noted in ES, not given). A character with something lost before it: [ is an arrow's, whose Esc is gone, and
;   A B C D an arrow's letter - not the keys A and D; 0: the queue was full, and the next is such a character too.
KEYNX:  SEP     R4
        DW      GETK
        LBNF    KX9
        LOAD    RD, ES
        LDN     RD
        PLO     R7              ; what came before
        LDI     0
        STR     RD
        GLO     R7
        XRI     3
        LBZ     KXL
        GLO     RC
        SHL
        LBDF    KXL
        GLO     R7
        XRI     2
        LBZ     KXA
        XRI     2 XOR 1
        LBNZ    KX1
        GLO     RC              ; after an Esc: [ or O ?
        XRI     '['
        LBZ     KX2
        XRI     '[' XOR 'O'
        LBZ     KX2
        LBR     KEYNX           ; (another sequence: dropped)
KX1:    GLO     RC
        XRI     ESC
        LBZ     KX3
        LDI     0
        LBR     KXE
KXA:    LDI     1
KXE:    PLO     R7
        SMI     0
        GLO     R7
KX9:    SEP     R5
KXL:    GLO     RC
        ANI     7FH
        PLO     RC
        LBZ     KX4
        XRI     '['
        LBZ     KX2
        GLO     RC
        SMI     'A'
        LBNF    KX1
        SMI     4
        LBNF    KXA
        LBR     KX1
KX4:    LDI     3
        LBR     KXS
KX3:    LDI     1
        LBR     KXS
KX2:    LDI     2
KXS:    STR     RD
        LBR     KEYNX
