; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; splash.asm - SPLASH.PRG: the Stellar LTOS intro screen, made to run at boot (from a hidden /AUTOEXEC.SH).
; What it shows is in /BIN/SPLASH.DEF, a text file (1.4, Craig 2026-12-23; until 1.3 it was in the program):
;       H:PROGRAMMING           a heading
;       L:Awk                   a name in its list
;       (an empty line)         the end of the group: a longer pause
; The screen is cleared and "Welcome to the 1802 Stellar LTOS System!" put on line 3. After 2 s each group comes in
; turn: its heading on line 5 (column 28), then its names dropping in one a line (column 30), 0.3 s apart; 2 s after
; the last one the list is rubbed out, the heading goes into the list down the left (column 3, from line 5) and the next
; group comes. The last group (MORE ON THE WAY!) stays 3 s, then a clear screen, and back to LTOS. Esc, Ctrl-C or
; Ctrl-X skips the rest at once (the screen cleared all the same).
; SPLASH -l loops: after the 3 s it starts again from the welcome, until Esc, Ctrl-X or Ctrl-C (Craig 2026-12-11).
; In the file: small h and l will do; a line that starts with anything else is left out (a remark); a heading also ends
; the group before it; more than 18 names go on, after a pause, on a clean list; 50 characters a line are shown. A
; Mac's "smart" ... ' " and - are made plain ones. Lines end CR LF, LF or CR. The file may be about 12 KB.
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
; Columns (written into the strings below): the heading 28, the names 30, the left list 3.
TXTMAX  EQU     50              ; the most characters of a line shown (30 + 50 = the screen's edge)
LEFTMAX EQU     24              ; ... of a heading in the left list (3 + 24 = just before the heading)
LOOPN   EQU     532             ; the stand-in loop: 6 x 532 + 12 + WAIT's and the calls' ~290 = 3,496 cycles (measured in
                                ; verify_splash.py's cycle-counting sim)

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:1.4',0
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
A9:     LOAD    RF, DEFN        ; the file (not there, too big: LTOS says so, and back to the prompt)
        LOAD    RA, BUF
        LOAD    RC, PTOP - BUF - 1
        SEP     R4
        DW      K_LOADF         ; RC = its bytes
        GLO     RC              ; a 0 after them
        ADI     LOW(BUF)
        PLO     RD
        GHI     RC
        ADCI    HIGH(BUF)
        PHI     RD
        LDI     0
        STR     RD
        SEP     R4
        DW      CONV
        LOAD    R8, BUF         ; no heading at all: said
        SEP     R4
        DW      TOHEAD
        LDN     R8
        LBZ     NOHEAD
        LOAD    RD, MODE        ; 0: the clock times it; 1: the loop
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
        LOAD    R8, BUF         ; R8: the next record (CONV's)
        SEP     R4
        DW      TOHEAD          ; (past anything before the first heading)
G1:     INC     R8              ; a heading: past its 'H'
        LOAD    RD, HPTR        ; (kept for the left list)
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        SEP     R4              ; the heading on line 5
        DW      K_PIN
        DB      1BH,'[5;28H',1BH,'[1m',0
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      1BH,'[0m',0
        LDI     6               ; R9.0: the line for the next name
        PLO     R9
G2:     LDN     R8              ; the names, one a line, 0.3 s apart
        XRI     'L'
        LBNZ    G3
        INC     R8
        GLO     R9
        XRI     24
        LBNZ    G2A
        LDI     T2S             ; the list is full: a pause, and it starts again under the same heading
        SEP     R4
        DW      WAIT
        LDI     6
        PHI     R9
        SEP     R4
        DW      RUBOUT
        LDI     6
        PLO     R9
G2A:    LDI     T03
        SEP     R4
        DW      WAIT
        GLO     R9
        SEP     R4              ; ESC [ row ; 30 H
        DW      ROW
        SEP     R4
        DW      K_PIN
        DB      ';30H',0
        SEP     R4
        DW      PSTR
        INC     R9
        LBR     G2
G3:     LDN     R8              ; past the empty line(s)
        XRI     'B'
        LBNZ    G4
        INC     R8
        LBR     G3
G4:     LDN     R8              ; nothing more: this group stays, the last one
        LBZ     G9
        LDI     T2S
        SEP     R4
        DW      WAIT
        LDN     R8              ; names after an empty line, with no heading: the same list goes on
        XRI     'L'
        LBZ     G2
        LDI     5               ; the list rubbed out, its heading too
        PHI     R9
        SEP     R4
        DW      RUBOUT
        LOAD    RD, LROW        ; the heading into the left list: ESC [ LROW ; 3 H (while there is room)
        LDN     RD
        XRI     24
        LBZ     G1
        LDN     RD
        SEP     R4
        DW      ROW
        SEP     R4
        DW      K_PIN
        DB      ';3H',1BH,'[1m',0
        LOAD    RD, HPTR
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LDI     LEFTMAX
        PLO     RB
LL1:    LDN     RC              ; (K_OUT's registers are not counted on: RC and RB kept on the stack)
        LBZ     LL2
        PLO     RA
        INC     RC
        GLO     RB
        STXD
        GLO     RC
        STXD
        GHI     RC
        STXD
        GLO     RA
        SEP     R4
        DW      K_OUT
        IRX
        LDXA
        PHI     RC
        LDXA
        PLO     RC
        LDX
        PLO     RB
        DEC     RB
        GLO     RB
        LBNZ    LL1
LL2:    SEP     R4
        DW      K_PIN
        DB      1BH,'[0m',0
        LOAD    RD, LROW
        LDN     RD
        ADI     1
        STR     RD
        LBR     G1
G9:                             ; the last group is up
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

NOHEAD: SEP     R4
        DW      K_PIN
        DB      '/BIN/SPLASH.DEF has no headings (lines like H:GAMES)',0DH,0AH,0
        LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5

; CONV: the file at BUF (a 0 after it) made, in place, into records: 'H' text 0, 'L' text 0, 'B' (an empty line); 0
; ends them. They never pass what is still to be read: a line's ':' and its end make room for the 0s.
; R8: read, R9: written, RB.0: the characters still wanted of this line
CONV:   LOAD    R8, BUF
        LOAD    R9, BUF
CV1:    LDN     R8              ; a line's start: past spaces, tabs and bytes over 7F (a UTF-8 file's mark)
        LBZ     CV9
        ANI     80H
        LBNZ    CV2
        LDN     R8
        XRI     ' '
        LBZ     CV2
        XRI     ' ' XOR 09H
        LBZ     CV2
        XRI     09H XOR 0DH
        LBZ     CVB
        XRI     0DH XOR 0AH
        LBZ     CVB
        LDN     R8              ; H: or L:
        ANI     0DFH
        PLO     RB
        XRI     'H'
        LBZ     CV3
        XRI     'H' XOR 'L'
        LBZ     CV3
CVX:    LDN     R8              ; anything else: past the line
        LBZ     CV9
        XRI     0DH
        LBZ     CVE
        XRI     0DH XOR 0AH
        LBZ     CVE
        INC     R8
        LBR     CVX
CV2:    INC     R8
        LBR     CV1
CVB:    LDI     'B'
        STR     R9
        INC     R9
CVE:    LDA     R8              ; past the line's end: CR LF, CR or LF
        XRI     0DH
        LBNZ    CV1
        LDN     R8
        XRI     0AH
        LBNZ    CV1
        LBR     CV2
CV3:    INC     R8
        LDN     R8
        XRI     ':'
        LBNZ    CVX
        GLO     RB
        STR     R9
        INC     R9
CV4:    INC     R8              ; past the ':' and spaces
        LDN     R8
        XRI     ' '
        LBZ     CV4
        LDI     TXTMAX
        PLO     RB
CV5:    LDN     R8              ; the text
        LBZ     CV8
        XRI     0DH
        LBZ     CV7
        XRI     0DH XOR 0AH
        LBZ     CV7
        LDA     R8
        XRI     09H             ; a tab: a space
        LBZ     CVS
        XRI     09H XOR 0E2H    ; E2 80 xx: a Mac's smart punctuation
        LBZ     CVU
        XRI     0E2H
        SMI     ' '             ; other control characters: left out
        LBNF    CV5
        ADI     ' '
CVP:    PLO     RE              ; D into the record, if there is room
        GLO     RB
        LBZ     CV5
        DEC     RB
        GLO     RE
        STR     R9
        INC     R9
        LBR     CV5
CVS:    LDI     ' '
        LBR     CVP
CVU:    LDN     R8
        XRI     80H
        LBNZ    CV5
        INC     R8
        LDN     R8
        LBZ     CV8
        INC     R8
        XRI     0A6H            ; ...
        LBZ     CVD
        XRI     0A6H XOR 98H    ; ' '
        LBZ     CVQ
        XRI     98H XOR 99H
        LBZ     CVQ
        XRI     99H XOR 9CH     ; " "
        LBZ     CVW
        XRI     9CH XOR 9DH
        LBZ     CVW
        LDI     '-'             ; (dashes, and anything else)
        LBR     CVP
CVQ:    LDI     27H
        LBR     CVP
CVW:    LDI     22H
        LBR     CVP
CVD:    GLO     RB              ; three dots, if all three fit
        SMI     3
        LBNF    CV5
        PLO     RB
        LDI     '.'
        STR     R9
        INC     R9
        STR     R9
        INC     R9
        STR     R9
        INC     R9
        LBR     CV5
CV7:    LDI     0               ; the line's end
        STR     R9
        INC     R9
        LBR     CVE
CV8:    LDI     0
        STR     R9
        INC     R9
CV9:    LDI     0
        STR     R9
        SEP     R5

; TOHEAD: R8 on to the next heading's 'H', or the 0 at the end
TOHEAD: LDN     R8
        LBZ     TH9
        XRI     'H'
        LBZ     TH9
        LDA     R8
        XRI     'B'
        LBZ     TOHEAD
TH1:    LDA     R8              ; (a name: past its 0)
        LBNZ    TH1
        LBR     TOHEAD
TH9:    SEP     R5

; ROW: ESC [ and D in decimal
ROW:    PLO     R7
        SEP     R4
        DW      K_PIN
        DB      1BH,'[',0
        GLO     R7
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R5

; RUBOUT: lines R9.1 .. R9.0-1 rubbed out from column 28
RUBOUT: GHI     R9
        SEP     R4
        DW      ROW
        SEP     R4
        DW      K_PIN
        DB      ';28H',1BH,'[K',0
        GHI     R9
        ADI     1
        PHI     R9
        GLO     R9
        STR     R2
        GHI     R9
        XOR
        LBNZ    RUBOUT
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

DEFN:   DB      '/BIN/SPLASH.DEF',0
MODE:   DS      1
LOOPF:  DS      1
LROW:   DS      1               ; the left list's next line
HPTR:   DS      2               ; this group's heading
OLDA:   DS      1
PEND:
BUF:    DS      1               ; the file, up to PTOP
        END
