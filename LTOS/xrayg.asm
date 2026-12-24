; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; xrayg.asm - /LIB/XRAYG.OVL: XRAY's guided lessons. The student reads some pages in the screen's centre, then types a small
;   program byte by byte at the addresses given; each byte is checked, and is seen in PROGRAM and MEMORY at once. Then the
;   program is XRAY's lesson (its record at LESB) and the centre is the chip again.
; XRAY loads it over the sandbox from $0100 on when a guided lesson is chosen (GUIDE in xray.asm); the bytes typed are in the
;   sandbox's first 256, so XRAY's own LIST and MEMW show them. The lesson's text (NAMEB: a .LSN file, 767 bytes at most) is
;   in HIST: nothing has run yet.
; The text: a line is a letter, a colon and the rest. An empty line ends a page.
;   N: the lesson's name (32)     T: a line of the page (28; 10 on a page)     A: the address of the next byte (hex)
;   C: bytes to type (hex)        H: after a C: what those bytes are (28)      R: under the chip, before the run (77)
;   any other: not shown
; out/xraysyms.inc: XRAY's own addresses (build.py xray_guide)
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/xraysyms.inc"
GTXT    EQU     HIST            ; the text
GTXN    EQU     300H
CMAX    EQU     58              ; the most bytes of a program (the record: 32 + 1 + 77 + 1 + 1 + 58 = LESBN)
R_ASK   EQU     13              ; the rows: "Address 0000: type 7B",
R_HINT  EQU     14              ;  what it is,
R_IN    EQU     15              ;  what is typed,
R_ERR   EQU     16              ;  right or wrong (2 rows)
R_GO    EQU     18              ;  "Space: go on"
        ORG     SBOX + 100H
        DW      INITE           ; (GUIDE checks it)
GSTART: LDI     HIGH(VARS)
        PHI     RA
        LDI     VSTK            ; (from the start again: from any depth)
        PLO     RA
        LDA     RA
        PHI     R2
        LDN     RA
        PLO     R2
        LOAD    RF, SBOX        ; the program's page, the chip and its count: 0
G1:     LDI     0
        STR     RF
        INC     RF
        GLO     RF
        BNZ     G1
        LDI     0
        PLO     RA
        LDI     30H
        PLO     RC
G2:     LDI     0
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     G2
        LDI     VCNT
        PLO     RA
        LDI     5
        PLO     RC
G3:     LDI     '0'
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     G3
        LDI     VWB
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        LOAD    RF, GVARS       ; (and this part's)
        LDI     GVEND - GVARS
        PLO     RC
G4:     LDI     0
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     G4
        LOAD    RF, LESB
        LDI     0
        STR     RF
        LOAD    RF, GTXT
        LOAD    RC, GTXN
G5:     LDI     0
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     G5
        GHI     RC
        BNZ     G5
        LOAD    RF, NAMEB       ; the text (none, or too big: the kernel says so and ends XRAY)
        LOAD    RA, GTXT
        LOAD    RC, GTXN - 1
        SEP     R4
        DW      K_LOADF
        LDI     HIGH(VARS)
        PHI     RA
        LOAD    R8, NAMEB       ; "Lesson Q": its file's first letter
G6:     GLO     R8
        PLO     R9
        GHI     R8
        PHI     R9
G7:     LDA     R8
        BZ      G8
        XRI     '/'
        BZ      G6
        BR      G7
G8:     LDI     VLES
        PLO     RA
        LDN     R9
        ANI     5FH
        SMI     '0'
        STR     RA
        SEP     R4
        DW      RESET
        SEP     R4
        DW      FRAME
        SEP     R4
        DW      TITLE
        SEP     R4
        DW      REGS
        SEP     R4
        DW      SHOW
        SEP     R4
        DW      SETN
        SEP     R4
        DW      TPIN
        DB      1BH,'[19;1H',1BH,'[K',1BH,'[2;22HTHE LESSON',1BH,'[24;1H',1BH,'[K',1BH,'[7m Space',1BH,'[0m go on '
        DB      1BH,'[7m R',1BH,'[0m start the lesson again ',1BH,'[7m Esc',1BH,'[0m quit',0
        LOAD    R9, GTXT
; ---- a page
PAGE:   LDI     3
PG1:    PLO     RB
        SEP     R4
        DW      BLANK
        GLO     RB
        ADI     1
        XRI     19
        BZ      PG2
        XRI     19
        BR      PG1
PG2:    LOAD    RF, GROW
        LDI     3
        STR     RF
; the next line: R9
LINE:   LDN     R9
        LBZ     DONE
        PLO     RB
        INC     R9
        XRI     0DH
        BZ      LINE
        XRI     0DH XOR 0AH
        BZ      EMPTY
        LDN     R9              ; no colon: not shown
        XRI     ':'
        BNZ     SKIPL
        INC     R9
        GLO     RB
        XRI     'T'
        BZ      L_T
        XRI     'T' XOR 'C'
        BZ      L_C
        XRI     'C' XOR 'N'
        BZ      L_N
        XRI     'N' XOR 'R'
        BZ      L_R
        XRI     'R' XOR 'A'
        BNZ     SKIPL
        SEP     R4              ; A: its low byte
        DW      GHEX
        PLO     RB
        LOAD    RF, GA
        GLO     RB
        STR     RF
SKIPL:  LDN     R9              ; to the line's end
        BZ      LINE
        LDA     R9
        XRI     0AH
        BNZ     SKIPL
        BR      LINE
EMPTY:  LDN     R9              ; an empty line: the page's end (not at the text's end, or before anything is on it)
        LBZ     DONE
        XRI     0DH
        BNZ     EM1
        INC     R9
        BR      EMPTY
EM1:    XRI     0DH XOR 0AH
        BNZ     EM2
        INC     R9
        BR      EMPTY
EM2:    LOAD    RF, GROW
        LDN     RF
        XRI     3
        BZ      LINE
        SEP     R4
        DW      GO
        BR      PAGE
L_T:    LOAD    RF, GROW
        LDN     RF
        PHI     R8
        XRI     R_ASK
        BZ      SKIPL
        GHI     R8
        ADI     1
        STR     RF
        LDI     22
        PLO     R8
        SEP     R4
        DW      ATR8
        SEP     R4
        DW      T28
        BR      SKIPL
L_N:    LOAD    R8, LESB
        LDI     32
        BR      LCOPY
L_R:    LOAD    R8, GRTX
        LDI     77
LCOPY:  PLO     RB
LC1:    LDN     R9
        SMI     20H
        BNF     LC2
        GLO     RB
        BZ      LC2
        LDA     R9
        STR     R8
        INC     R8
        DEC     RB
        BR      LC1
LC2:    LDI     0
        STR     R8
        BR      SKIPL
; C: the bytes one after the other
L_C:    GLO     R9              ; what they are: an H: on the next line
        PLO     R8
        GHI     R9
        PHI     R8
CH1:    LDN     R8
        LBZ     CH2
        LDA     R8
        XRI     0AH
        BNZ     CH1
        LDA     R8
        XRI     'H'
        LBNZ    CH2
        LDA     R8
        XRI     ':'
        LBZ     CH3
CH2:    LOAD    R8, 0
CH3:    LOAD    RF, GH
        GHI     R8
        STR     RF
        INC     RF
        GLO     R8
        STR     RF
LCN:    SEP     R4
        DW      GHEX
        LBNF    SKIPL
        STR     R2
        LOAD    RF, GB
        LDN     R2
        STR     RF
        LOAD    RF, GP
        GHI     R9
        STR     RF
        INC     RF
        GLO     R9
        STR     RF
        SEP     R4
        DW      ASKB
        LOAD    RF, GP
        LDA     RF
        PHI     R9
        LDN     RF
        PLO     R9
        BR      LCN
; ---- all of it typed: XRAY's lesson, and the chip
DONE:   LOAD    RF, GROW
        LDN     RF
        XRI     3
        BZ      DN0
        SEP     R4
        DW      GO
DN0:    LOAD    R8, LESB        ; the record: name 0, words 0, bytes (1), the program
        SEP     R4
        DW      SKIPT
        LOAD    R9, GRTX
DN1:    LDA     R9
        STR     R8
        INC     R8
        BNZ     DN1
        LOAD    RF, GTOP
        LDN     RF
        BNZ     DN2
        LDI     1               ; (nothing to type in it: 1 byte, IDL)
DN2:    PLO     RC
        STR     R8
        INC     R8
        LOAD    R9, SBOX
DN3:    LDA     R9
        STR     R8
        INC     R8
        DEC     RC
        GLO     RC
        BNZ     DN3
        LBR     GOLES
; ---- one byte: GB is asked for until it is typed; then it is in memory
ASKB:   LOAD    RF, GN          ; the instruction's first byte, or a later one of it?
        LDN     RF
        BZ      AB1
        SMI     1
        STR     RF
        LDI     0
        BR      AB2
AB1:    LOAD    R8, GB
        LDN     R8
        SEP     R4
        DW      LENOF
        SMI     1
        STR     R2
        LOAD    RF, GN
        LDN     R2
        STR     RF
        LDI     1
AB2:    STR     R2
        LOAD    RF, GOP
        LDN     R2
        STR     RF
        LDI     R_ASK
        SEP     R4
        DW      BLANK
        SEP     R4
        DW      TPIN
        DB      'Address 00',0
        LOAD    RF, GA
        LDN     RF
        SEP     R4
        DW      HX2
        SEP     R4
        DW      TPIN
        DB      ': type ',0
        LDI     CBLD
        SEP     R4
        DW      SETA
        LOAD    RF, GB
        LDN     RF
        SEP     R4
        DW      HX2
        SEP     R4
        DW      SETN
        LDI     R_HINT
        SEP     R4
        DW      BLANK
        LOAD    RF, GH
        LDA     RF
        PHI     R9
        LDN     RF
        PLO     R9
        GHI     R9
        BZ      AB3
        SEP     R4
        DW      T28
AB3:    LDI     R_IN
        SEP     R4
        DW      BLANK
        SEP     R4
        DW      TPIN
        DB      '> ',0
AB4:    SEP     R4              ; the first digit
        DW      GKEY
        SEP     R4
        DW      HEXD
        BNF     AB4
        STR     R2
        LOAD    RF, GD
        LDN     R2
        STR     RF
        SEP     R4
        DW      HX1
AB5:    SEP     R4              ; the second, or a Backspace
        DW      GKEY
        XRI     08H
        LBZ     AB3
        XRI     08H XOR 7FH
        LBZ     AB3
        GLO     RC
        SEP     R4
        DW      HEXD
        BNF     AB5
        STR     R2
        LOAD    RF, GD
        LDN     RF
        SHL
        SHL
        SHL
        SHL
        OR
        STR     RF
        LDN     R2
        SEP     R4
        DW      HX1
        LDI     R_ERR + 1
        SEP     R4
        DW      BLANK
        LDI     R_ERR
        SEP     R4
        DW      BLANK
        LOAD    RF, GD
        LDA     RF              ; (GB)
        STR     R2
        LDN     RF
        XOR
        BZ      AB6
; wrong
        LDI     CRED
        SEP     R4
        DW      SETA
        SEP     R4
        DW      TPIN
        DB      'You typed ',0
        LOAD    RF, GD
        LDN     RF
        SEP     R4
        DW      BNAME
        DB      ', which is ',0
        SEP     R4
        DW      SETN
        SEP     R4
        DW      AT
        DB      R_ERR + 1,22
        SEP     R4
        DW      TPIN
        DB      'This step needs ',0
        LOAD    RF, GB
        LDN     RF
        SEP     R4
        DW      BNAME
        DB      ', ',0
        LBR     AB3
; right: into memory
AB6:    LOAD    RF, GA
        LDN     RF
        PLO     R9
        LDI     HIGH(SBOX)
        PHI     R9
        GLO     R9
        ADI     1
        STR     RF
        STR     R2
        LOAD    RF, GTOP        ; the program's length (CMAX at most: the record's room)
        LDN     R2
        SMI     CMAX + 1
        BDF     AB7
        LDN     RF
        SM
        BDF     AB7
        LDN     R2
        STR     RF
AB7:    LOAD    RF, GB
        LDN     RF
        STR     R9
        LDI     VWF             ; (shown as a byte written)
        PLO     RA
        LDI     1
        STR     RA
        INC     RA
        LDI     0
        STR     RA
        INC     RA
        GLO     R9
        STR     RA
        SEP     R4
        DW      TPIN
        DB      'Right.',0
SHOW:   SEP     R4
        DW      NOLIST
        SEP     R4
        DW      LIST
        SEP     R4
        DW      MEMW
        LBR     SETN
; BNAME: D in hex; an instruction's first byte: the text after the call and its name too. A full stop.
BNAME:  PHI     RB
        SEP     R4
        DW      HX2
BM1:    LDA     R6
        PLO     RB
        LBZ     BM2
        LOAD    RF, GOP
        LDN     RF
        LBZ     BM1
        GLO     RB
        SEP     R4
        DW      TXB
        LBR     BM1
BM2:    LOAD    RF, GOP
        LDN     RF
        BZ      BM9
        SEP     R4
        DW      MNEM
        LDI     4
        PLO     RB
BM3:    LDA     R8
        XRI     ' '
        BZ      BM9
        XRI     ' '
        SEP     R4
        DW      TXB
        DEC     RB
        GLO     RB
        BNZ     BM3
BM9:    LDI     '.'
        LBR     TXB
; GO: "Space: go on" (R9 kept)
GO:     LOAD    RF, GP
        GHI     R9
        STR     RF
        INC     RF
        GLO     R9
        STR     RF
        SEP     R4
        DW      AT
        DB      R_GO,22
        LDI     CREV
        SEP     R4
        DW      SETA
        SEP     R4
        DW      TPIN
        DB      ' Space: go on ',0
        SEP     R4
        DW      SETN
GO1:    SEP     R4
        DW      GKEY
        XRI     ' '
        BZ      GO2
        XRI     ' ' XOR 0DH
        BZ      GO2
        XRI     0DH XOR KRT
        BNZ     GO1
GO2:    LOAD    RF, GP
        LDA     RF
        PHI     R9
        LDN     RF
        PLO     R9
        SEP     R5
; GKEY: a key -> D, RC.0. Esc: quit. R: the lesson from its start.
GKEY:   SEP     R4
        DW      RKEY
        XRI     1BH
        LBZ     QUIT
        GLO     RC
        ORI     20H
        XRI     'r'
        LBZ     GSTART
        GLO     RC
        SEP     R5
; HEXD: the character D -> its value, DF = 1; not a hex digit: DF = 0
HEXD:   SMI     '0'
        BNF     HD0
        SMI     10
        BNF     HD9
        ADI     10 + '0'
        ANI     5FH
        SMI     'A'
        BNF     HD0
        SMI     6
        BDF     HD8
        ADI     16
        SMI     0               ; (DF = 1; D as it is)
        SEP     R5
HD9:    ADI     10
        SMI     0
        SEP     R5
HD8:    ADI     0
HD0:    SEP     R5
; GHEX: the next hex number on the line at R9 -> D (its last two digits), DF = 1; none left: DF = 0
GHEX:   LDN     R9
        SMI     20H
        BNF     HD0             ; (DF = 0)
        LDN     R9
        SEP     R4
        DW      HEXD
        BDF     GX1
        INC     R9
        BR      GHEX
GX1:    LDI     0
        PLO     R8
GX2:    LDN     R9
        SEP     R4
        DW      HEXD
        BNF     GX3
        STR     R2
        INC     R9
        GLO     R8
        SHL
        SHL
        SHL
        SHL
        OR
        PLO     R8
        BR      GX2
GX3:    SMI     0
        GLO     R8
        SEP     R5
; BLANK: the centre's row D empty, the cursor at its start (RB R9 kept)
BLANK:  PHI     R8
        LDI     21
        PLO     R8
        SEP     R4
        DW      ATR8
        LDI     29
        SEP     R4
        DW      SPC
        LDI     22
        PLO     R8
        LBR     ATR8
; T28: the line at R9, 28 characters at most
T28:    LDI     28
        PLO     RB
T21:    LDN     R9
        SMI     20H
        BNF     T29
        GLO     RB
        BZ      T29
        LDA     R9
        SEP     R4
        DW      TXB
        DEC     RB
        BR      T21
T29:    SEP     R5
GVARS:
GD:     DB      0               ; what was typed
GB:     DB      0               ;  the byte wanted (right after it)
GA:     DB      0               ; the address
GTOP:   DB      0               ; the program's length
GN:     DB      0               ; the bytes this instruction still has
GOP:    DB      0               ; 1: an instruction's first byte
GROW:   DB      0               ; the next row
GP:     DW      0               ; where the text is read
GH:     DW      0               ; what the bytes are (0: not said)
GRTX:   DB      0               ; under the chip (77, 0)
GVEND:
GEND    EQU     GRTX + 78       ; (build.py: at or below $6C00)
        END
