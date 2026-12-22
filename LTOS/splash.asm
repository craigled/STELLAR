; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; splash.asm - SPLASH.PRG: the Stellar LTOS intro screen, made to run at boot (from a hidden /AUTOEXEC.SH).
; The screen is cleared and "Welcome to the 1802 Stellar LTOS System!" put on line 3. After 2 s each group of
; programs comes in turn: its heading on line 5, then its names dropping in one a line, 0.3 s apart; 2 s after the
; last one the list is rubbed out and the next group comes. Then MORE ON THE WAY!, 3 s, a clear screen, and back
; to LTOS. 1.2 (Craig 2026-12-12): the group shows right of centre (its heading at column 34, names at 36); when its
; list is rubbed out the heading goes into a list down the left (column 3, from line 5), so at the end every group's
; heading is there, beside MORE ON THE WAY!. 1.3 (2026-12-22): ZORK, the debugger, IDE, MAKE, Logout, DOCUMENTATION. Esc, Ctrl-C or Ctrl-X skips the rest at once (the screen cleared all the same).
; SPLASH -l loops: after the 3 s it starts again from the welcome, until Esc, Ctrl-X or Ctrl-C (Craig 2026-12-11).
; The time comes from the DS12887, as SLEEP's does: register A's rate bits set to 64 Hz (the time itself
; untouched), its periodic flag (register C bit 6) counted, and A put back at the end. 2 s = 128 flags, 0.3 s =
; 20 (a wait starts part way into a tick), 3 s = 192. With no clock, or a flag that never comes, a counted loop
; stands in, worked out for Craig's Elf2K at 1.79 MHz (223,722 machine cycles a second): 3,496 cycles a 1/64 s.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"

T2S     EQU     128             ; 2 s in 1/64 s
T03     EQU     20              ; 0.3 s (19 ticks, less the part tick a wait starts in, came out 0.27 s)
T3S     EQU     192             ; 3 s
; Columns (written into the strings below): the heading and MORE ON THE WAY! 34, the names 36, the left list 3.
LOOPN   EQU     532             ; the stand-in loop: 6 x 532 + 12 + WAIT's and the calls' ~290 = 3,496 cycles (measured in
                                ; verify_splash.py's cycle-counting sim)

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:1.3',0
START:  LOAD    RD, LOOPF       ; -l: loop until Esc / Ctrl-X / Ctrl-C
        LDI     0
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     A9
        XRI     '-'
        LBNZ    USE
        INC     RF
        LDA     RF
        ANI     0DFH            ; (l or L)
        XRI     'L'
        LBNZ    USE
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBNZ    USE
        LOAD    RD, LOOPF
        LDI     1
        STR     RD
A9:     LOAD    RD, MODE        ; 0: the clock times it; 1: the loop
        LDI     1
        STR     RD
        LDI     8BH             ; a clock there? (register B = $FF: none)
        SEP     R4
        DW      RTCR
        XRI     0FFH
        LBZ     S1
        LDI     8AH             ; A kept, then its rate = 64 Hz, C read (its flag cleared)
        SEP     R4
        DW      RTCR
        ANI     7FH             ; (UIP is read-only)
        STR     R2
        LOAD    RD, OLDA
        LDN     R2
        STR     RD
        ANI     0F0H
        ORI     0AH             ; RS = 1010: 15.625 ms
        SEP     R4
        DW      SETA
        LDI     8CH
        SEP     R4
        DW      RTCR
        LOAD    RD, MODE
        LDI     0
        STR     RD
        LDI     1               ; does the flag come? (no: the loop, at once)
        SEP     R4
        DW      WAIT
S1:     LOAD    RD, LROW        ; the left list starts on line 5
        LDI     5
        STR     RD
        SEP     R4              ; the screen cleared, the welcome on line 3
        DW      K_PIN
        DB      1BH,'[2J',1BH,'[H',1BH,'[3;21H',1BH,'[1m'
        DB      'Welcome to the 1802 Stellar LTOS System!',1BH,'[0m',0
        LDI     T2S
        SEP     R4
        DW      WAIT
        LOAD    R8, GROUPS      ; R8: the next group's heading (an empty one: the end)
G1:     LDN     R8
        LBZ     G9
        LOAD    RD, HPTR        ; (kept for the left list)
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        SEP     R4              ; the heading on line 5
        DW      K_PIN
        DB      1BH,'[5;34H',1BH,'[1m',0
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      1BH,'[0m',0
        LDI     6               ; R9.0: the line for the next name
        PLO     R9
G2:     LDN     R8              ; the names, one a line, 0.3 s apart
        LBZ     G3
        LDI     T03
        SEP     R4
        DW      WAIT
        SEP     R4              ; ESC [ row ; 23 H
        DW      K_PIN
        DB      1BH,'[',0
        GLO     R9
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ';36H',0
        SEP     R4
        DW      PSTR
        INC     R9
        LBR     G2
G3:     INC     R8              ; (past the group's end)
        LDI     T2S
        SEP     R4
        DW      WAIT
        LDI     5               ; the list rubbed out, its heading too: lines 5 .. R9.0-1, from column 16
        PHI     R9
E1:     SEP     R4
        DW      K_PIN
        DB      1BH,'[',0
        GHI     R9
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ';16H',1BH,'[K',0
        GHI     R9
        ADI     1
        PHI     R9
        GLO     R9
        STR     R2
        GHI     R9
        XOR
        LBNZ    E1
        LOAD    RD, NPTR        ; the heading into the left list: ESC [ LROW ; 3 H
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        SEP     R4
        DW      K_PIN
        DB      1BH,'[',0
        LOAD    RD, LROW
        LDN     RD
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ';3H',1BH,'[1m',0
        LOAD    RD, HPTR
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      1BH,'[0m',0
        LOAD    RD, LROW
        LDN     RD
        ADI     1
        STR     RD
        LOAD    RD, NPTR
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        LBR     G1
G9:     SEP     R4              ; the last line
        DW      K_PIN
        DB      1BH,'[5;34H',1BH,'[1m','MORE ON THE WAY!',1BH,'[0m',0
        LDI     T3S
        SEP     R4
        DW      WAIT
        LOAD    RD, LOOPF       ; -l: round again
        LDN     RD
        LBNZ    S1
QUIT:   SEP     R4              ; the screen cleared, A put back, LTOS's prompt
        DW      K_PIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[H',0
        LOAD    RD, MODE
        LDN     RD
        LBNZ    Q1
        SEP     R4
        DW      PUTA
Q1:     LOAD    RD, K_STAT
        LDI     0
        STR     RD
        LBR     K_MAIN          ; (from any depth: Esc comes from inside WAIT)

USE:    SEP     R4
        DW      K_PIN
        DB      'Usage: SPLASH [-l]   (-l: round and round until Esc or Ctrl-X)',0DH,0AH,0
        LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5

; PSTR: the zero-ended text at R8 printed; R8 past its zero
PSTR:   LDA     R8
        LBZ     PS9
        SEP     R4
        DW      K_OUT
        LBR     PSTR
PS9:    SEP     R5

; WAIT: D x 1/64 s (1-255). Esc, Ctrl-C or Ctrl-X: QUIT. A clock whose flag stops coming: the loop from then on.
WAIT:   PLO     RA              ; RA.0: the count
W1:     LOAD    RD, MODE
        LDN     RD
        LBNZ    W3
        SEP     R4
        DW      TICK
        LBNF    W4
        GLO     R7              ; R7.0 = 0: a key
        LBZ     W8
        LOAD    RD, MODE        ; no flag in 1,024 looks: the loop from now on (A put back)
        LDI     1
        STR     RD
        SEP     R4
        DW      PUTA
        LBR     W4              ; (that tick counted: it took longer than one)
W3:     SEP     R4
        DW      LOOPT
        LBDF    W8
W4:     DEC     RA
        GLO     RA
        LBNZ    W1
        SEP     R5
W8:     LBR     QUIT

; TICK: wait for the next periodic flag (register C bit 6). DF = 1: stopped - R7.0 = 0 a key (Esc, Ctrl-C, Ctrl-X),
;       1 no flag in 1,024 looks (about 60,000 machine cycles: 15.625 ms is under 3,500 at 1.79 MHz, under
;       31,000 at 16 MHz)
TICK:   LOAD    R7, 1024
TK1:    LDI     8CH
        SEP     R4
        DW      RTCR
        ANI     40H
        LBNZ    TK9
        SEP     R4
        DW      KEYQ
        LBDF    TKKEY
        DEC     R7
        GHI     R7
        LBNZ    TK1
        GLO     R7
        LBNZ    TK1
        LDI     1
        PLO     R7
        SHR
        SEP     R5
TKKEY:  LDI     0
        PLO     R7
        LDI     1
        SHR
        SEP     R5
TK9:    LDI     0
        SHR
        SEP     R5

; LOOPT: 1/64 s by counting, at 1.79 MHz. DF = 1: Esc, Ctrl-C or Ctrl-X. Machine cycles (2 an instruction, 3 for $Cx):
; the loop 6 a round x LOOPN, 4 more each 256; the rest (WAIT's round, LTOS's SCRT for two calls, KEYQ) ~290.
; The text takes its own time on top (the clock's flags take that in; the loop cannot).
LOOPT:  SEP     R4
        DW      KEYQ
        LBDF    LT9
        LOAD    R7, LOOPN
LT1:    DEC     R7
        GLO     R7
        BNZ     LT1
        GHI     R7
        BNZ     LT1
        ADI     0               ; DF = 0
LT9:    SEP     R5

; KEYQ: DF = 1 if a key is waiting and it is Esc, Ctrl-C or Ctrl-X (any other key is taken and left alone)
KEYQ:   LDI     15H             ; the UART's line status: bit 0
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        SHR
        LBNF    KQ0
        LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        ANI     7FH
        XRI     03H
        LBZ     KQ1
        XRI     18H             ; (03H XOR 1BH: Esc)
        LBZ     KQ1
        XRI     03H             ; (1BH XOR 18H: Ctrl-X)
        LBZ     KQ1
KQ0:    ADI     0               ; DF = 0 (adding 0 never carries)
        SEP     R5
KQ1:    SMI     0               ; DF = 1
        SEP     R5

; RTCR: D = $80 + a register -> D = its value.  SETA: D -> register A.  PUTA: register A back as it was.
RTCR:   STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        SEP     R5
PUTA:   LOAD    RD, OLDA
        LDN     RD
SETA:   PLO     RE
        LDI     8AH
        STR     R2
        OUT     SELPORT
        DEC     R2
        GLO     RE
        STR     R2
        OUT     DATPORT
        DEC     R2
        SEP     R5

; The groups, in Craig's words: a heading, its names, an empty name (the group's end); an empty heading ends them.
GROUPS: DB      'PROGRAMMING',0
        DB      'Tiny C',0,'Stellar C',0,'Stellar Programming Layer',0,'Awk',0,'Raw 1802 Programming',0
        DB      'Shell Programming',0,'RCBASIC',0,'Debugger',0
        DB      'Integrated Development Environment (IDE)',0,'MAKE',0,'Many Source Code Examples',0,0
        DB      'OFFICE',0
        DB      'Calendar',0,'Calculators',0,'Contact Management',0,'Eroff/Deroff',0
        DB      'LTWriter Word Processor',0,'LtCalc Spreadsheet',0,'LTPlan Project Planner',0
        DB      'Nano Quick Editor',0,'TODO List Management',0,0
        DB      'GAMES',0
        DB      'At-Man',0,'Breakout',0,'CanonBall',0,'Cosmo',0,'Descend',0,'Eliza',0,'Freefall',0
        DB      'Invaders',0,'Mazerace',0,'Moonbase',0,'Orbit',0,'Racer',0,'SeaBattle',0,'Snake',0
        DB      'ZORK and other Z3 Adventures',0,'and more...',0,0
        DB      'MUSIC',0
        DB      '(Using the ABC notes)',0,'Birthday',0,'Chimes',0,'Amazing Grace',0,'Ode to Joy',0,'Twinkle',0
        DB      'and more...',0,0
        DB      'SYSTEM',0
        DB      'Cron',0,'LTOS File Commander',0,'Login',0,'Password',0,'Logout',0,'Fsck',0,'Diskinfo',0
        DB      'Linux-like Apps',0,0
        DB      'DOCUMENTATION',0
        DB      'User Manuals for Programming',0,'How to use LTOS Apps',0,0
        DB      'HOBBY',0
        DB      'Morse Code Send/Recv',0,'Bible Search',0,0
        DB      0

MODE:   DS      1
LOOPF:  DS      1
LROW:   DS      1               ; the left list's next line
HPTR:   DS      2               ; this group's heading
NPTR:   DS      2               ; the next group
OLDA:   DS      1
PEND:
        END
