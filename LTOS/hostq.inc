; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; hostq.inc - the asking half of PRINT, PUT, GET, BACKUP and SYNC: jobs done by the Mac's terminal (elf2k-term) -
; and of CPU, answered by an emulator (the web Elf2K, elf2k on the Mac). HEMU: 1 for CPU (its own 'no answer').
; HOST (RD -> the command's name, RF -> its words) sends the Mac a request the screen never shows - an APC,
; ESC _ LTOS;NAME;words ESC \ (a VT100 passes it by) - and waits ~2 s for the answer:
;   ACK ($06) then a command line, a character at a time (each echoed, so the Mac goes at the 1802's pace), to CR:
;      the line run as if typed (XFER -S name ...: XFER does the moving); an empty line: done here, the Mac
;      goes on at the prompt (BACKUP, SYNC drive LTOS as the card tool does)
;   NAK ($15): the Mac said no (and why, on the screen itself); the exit status 1
;   nothing: no elf2k-term on the line - said so; the exit status 1
; The UART is driven straight (as XFER does), the status register left selected.

HOST:   LOAD    RA, 032DH       ; built for this kernel? (KS_LINE is the kernel's)
        LDA     RA
        XRI     HIGH(KS_STAMPV)
        LBNZ    HOLD
        LDN     RA
        XRI     LOW(KS_STAMPV)
        LBNZ    HOLD
        SEP     R4
        DW      K_SKIPSP
        LDI     1BH             ; ---- the request
        SEP     R4
        DW      HTXB
        LDI     '_'
        SEP     R4
        DW      HTXB
        LOAD    RA, HLTOS
        SEP     R4
        DW      HTXS
        GHI     RD              ; the command's name
        PHI     RA
        GLO     RD
        PLO     RA
        SEP     R4
        DW      HTXS
        LDI     ';'
        SEP     R4
        DW      HTXB
        GHI     RF              ; its words, as typed (to the end of the line)
        PHI     RA
        GLO     RF
        PLO     RA
        SEP     R4
        DW      HTXS
        LDI     1BH
        SEP     R4
        DW      HTXB
        LDI     5CH             ; (\)
        SEP     R4
        DW      HTXB
HWAIT:  LDI     5               ; ---- the answer: ~2 s
        SEP     R4
        DW      HWRX
        LBNF    HNONE
        SEP     R4
        DW      HGRX
        XRI     06H
        LBZ     HLINE
        XRI     06H XOR 15H
        LBZ     HFAIL
        LBR     HWAIT           ; (a key typed meanwhile: passed by)
HLINE:  LOAD    RA, KS_LINE     ; ---- the line to run, to CR
        LDI     250
        PLO     RB
HL1:    LDI     8               ; (~3.5 s for each character: the Mac may be looking for a file)
        SEP     R4
        DW      HWRX
        LBNF    HLOST
        SEP     R4
        DW      HGRX
        PHI     RB
        XRI     0DH
        LBZ     HL9
        GHI     RB
        SEP     R4
        DW      HTXB            ; echoed: the Mac sends the next
        GHI     RB
        STR     RA
        INC     RA
        DEC     RB
        GLO     RB
        LBNZ    HL1
        LBR     HLOST           ; (too long)
HL9:    LDI     0
        STR     RA
        SEP     R4              ; (its CR too: the Mac knows the line is in)
        DW      HTXB
        LOAD    RA, KS_LINE
        LDN     RA
        LBNZ    K_EXEC          ; run it, as if typed
        SEP     R5              ; nothing: done (the Mac goes on at the prompt)
HNONE:  SEP     R4
        DW      K_PIN
        IF      HEMU            ; (CPU: an emulator's job, not the Mac's)
        DB      'No emulator answered: CPU sets the speed of the web Elf2K and of elf2k on the Mac.',0DH,0AH
        DB      'A real Elf2K runs at its own 3 MHz.',0DH,0AH,0
        ELSE
        DB      'No Mac terminal is listening: this needs elf2k-term on the Mac.',0DH,0AH,0
        ENDI
        LBR     HFAIL
HLOST:  SEP     R4
        DW      K_PIN
        DB      'The Mac stopped answering.',0DH,0AH,0
HFAIL:  LOAD    RA, K_STAT
        LDI     1
        STR     RA
        SEP     R5
HOLD:   SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
HLTOS:  DB      'LTOS;',0

; HTXS: the text at RA (to its 0) out of the UART. RA past it.
HTXS:   LDA     RA
        LBZ     HTX9
        SEP     R4
        DW      HTXB
        LBR     HTXS
HTX9:   SEP     R5
; HTXB: D out of the UART, straight. Keeps all but RE.0.
HTXB:   PLO     RE
        LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
HTXW:   INP     DATPORT         ; room for it?
        ANI     20H
        LBZ     HTXW
        LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        GLO     RE
        STR     R2
        OUT     DATPORT
        DEC     R2
        LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
        SEP     R5
; HWRX: up to D x ~0.45 s for a character (not taken): DF = 1 one is there.
HWRX:   PLO     RE
        LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
HWR1:   LDI     0
        PLO     R7
        LDI     20H
        PHI     R7
HWR2:   INP     DATPORT
        SHR
        LBDF    HWR9
        DEC     R7
        GHI     R7
        LBNZ    HWR2
        DEC     RE
        GLO     RE
        LBNZ    HWR1
        LDI     0
        SHR
HWR9:   SEP     R5
; HGRX: the character waiting -> D
HGRX:   LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        PLO     RE
        LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
        GLO     RE
        SEP     R5
