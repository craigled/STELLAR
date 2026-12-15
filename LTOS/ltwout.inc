; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwout.inc - LTWRITER, in its part 2 where NANO has its help text: OVT (where the overlays are) and the outline
;   line reader the overlays share (LTWRITER.OV1: Enter, Tab, Shift-Tab; OV2: Alt-N).
;   An outline line: an indent (4 spaces a level), then a label - 1. 12) a. B) iv. XII. - and a space (or the line's
;   end); or a list line: - or * and a space. Its number is not read: the overlays count the lines before it.

; OPARSL: the cursor's line (OLSP) parsed; D = PKIND
OPARSL: SEP     R4
        DW      GVA
        DW      OLSP
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
; OPARSE: R8 = a line's start (the text at [GH, TEND): the cursor at the part's top) -> PIND PLEV PKIND (0: not
;   an outline line; 1 a list line; K_DEC K_LET K_ROM a label) PUP (not 0: upper case) PTERM PBUL OTOK PTLEN
;   PLEND (its text's start) PEOL (its LF, or TEND). (R7 R8 RA RB RC RD used)
OPARSE: LOAD    RD, PKIND
        LDI     0
        STR     RD
        PLO     RB              ; RB.0 the indent
OP1:    SEP     R4
        DW      ATEND
        LBDF    OP9
        LDN     R8
        XRI     ' '
        LBNZ     OP2
        INC     R8
        INC     RB
        LBR      OP1
OP2:    LOAD    RD, PIND
        GLO     RB
        STR     RD
        LOAD    RD, PLEV
        GLO     RB
        SHR
        SHR
        STR     RD
        GHI     R8              ; OTOK: the label's start
        PHI     R7
        GLO     R8
        PLO     R7
        SEP     R4
        DW      PVA
        DW      OTOK
        LDN     R8              ; - or * and a space: a list line
        XRI     '-'
        LBZ      OP3
        XRI     '-' XOR '*'
        LBNZ    OP4
OP3:    LDN     R8
        PHI     RB
        INC     R8
        LDN     R8
        XRI     ' '
        LBNZ    OP9
        INC     R8
        LOAD    RD, PBUL
        GHI     RB
        STR     RD
        LDI     1
        LBR     OP8
OP4:    LDI     0               ; the token: 1-4 letters or digits. RC.1: 1 a digit, 2 a letter, 4 one not i v x l c
        PLO     RC
        PHI     RC
OP5:    SEP     R4
        DW      ATEND
        LBDF     OP6
        LDN     R8
        SMI     '0'
        LBNF     OP6
        SMI     10
        LBNF     OP5D
        LDN     R8
        ORI     20H
        PLO     RB
        SMI     'a'
        LBNF     OP6
        SMI     26
        LBDF     OP6
        LOAD    RD, ROMS        ; Roman's letters?
OP5R:   LDA     RD
        LBZ      OP5N
        STR     R2
        GLO     RB
        XOR
        LBNZ     OP5R
        LDI     2
        LBR      OP5E
OP5N:   LDI     6
        LBR      OP5E
OP5D:   LDI     1
OP5E:   STR     R2
        GHI     RC
        OR
        PHI     RC
        INC     R8
        INC     RC
        GLO     RC
        SMI     5
        LBDF    OP9
        LBR      OP5
OP6:    GLO     RC              ; none, or digits and letters: not a label
        LBZ     OP9
        LOAD    RD, PTLEN
        GLO     RC
        STR     RD
        GHI     RC
        ANI     3
        XRI     3
        LBZ     OP9
        SEP     R4              ; the term: . or ), then a space or the line's end
        DW      ATEND
        LBDF    OP9
        LOAD    RD, PTERM
        LDN     R8
        STR     RD
        XRI     '.'
        LBZ      OP7
        XRI     '.' XOR ')'
        LBNZ    OP9
OP7:    INC     R8
        SEP     R4
        DW      ATEND
        LBDF     OP7B
        LDN     R8
        XRI     0AH
        LBZ      OP7B
        XRI     0AH XOR ' '
        LBNZ    OP9
        INC     R8
OP7B:   GHI     RC              ; digits
        XRI     1
        LBNZ     OP7C
        LDI     K_DEC
        LBR     OP8
OP7C:   SEP     R4              ; letters: PUP from the first
        DW      GVA
        DW      OTOK
        LOAD    RD, PUP
        LDN     R7
        ANI     20H
        XRI     20H
        STR     RD
        GHI     RC              ; one not Roman's: a letter (one alone)
        ANI     4
        LBNZ     OP7L
        LOAD    RD, PTLEN       ; Roman's letters only: more than one, Roman; i, Roman; another alone, the
        LDN     RD              ;  level's style says
        XRI     1
        LBNZ     OP7R
        LDN     R7
        ORI     20H
        XRI     'i'
        LBZ     OP7R
        LOAD    RD, PUP
        LDN     RD
        STXD
        LOAD    RD, PLEV
        LDN     RD
        SEP     R4
        DW      STYLE
        LOAD    RD, PUP
        IRX
        LDX
        STR     RD
        LOAD    RD, PKIND
        LDN     RD
        XRI     K_ROM
        LBNZ     OP7M
OP7R:   LDI     K_ROM
        LBR      OP8
OP7L:   LOAD    RD, PTLEN
        LDN     RD
        XRI     1
        LBNZ     OP9
OP7M:   LDI     K_LET
OP8:    PHI     RA
        LOAD    RD, PKIND
        GHI     RA
        STR     RD
        GHI     R8              ; PLEND: the text's start
        PHI     R7
        GLO     R8
        PLO     R7
        SEP     R4
        DW      PVA
        DW      PLEND
OP9:    SEP     R4              ; PEOL: its LF (or TEND)
        DW      ONEXTL
        DEC     RC
        LDN     RC
        XRI     0AH
        LBZ     OP9A
        INC     RC
OP9A:   GHI     RC
        PHI     R7
        GLO     RC
        PLO     R7
        SEP     R4
        DW      PVA
        DW      PEOL
        LOAD    RD, PKIND       ; D = PKIND
        LDN     RD
        SEP     R5
ROMS:   DB      'ivxlc',0
; OFHEAD: R8 = a line's start -> DF = 0: the item the line is part of, R8 = its line's start, P.. its parse (the
;   line itself if it has a label or a mark); DF = 1: none. A line with no label that is indented and not blank
;   goes with the labelled line above it (the item's other lines, after a wrap). (R7 R8 RA RB RC RD used)
OFHEAD: SEP     R4
        DW      OFPAR
        LBZ     OHD8
        XRI     1
        LBNZ    OHD9
OHD1:   SEP     R4
        DW      ATTOP
        LBDF    OHD9
        DEC     R8
        SEP     R4
        DW      OLSTRT
        SEP     R4
        DW      OFPAR
        LBZ     OHD8
        XRI     1
        LBZ     OHD1
OHD9:   SMI     0
        SEP     R5
OHD8:   ADI     0
        SEP     R5
; OFPAR: the line at R8 parsed (R8 kept) -> D = 0 a label or a mark; 1 indented, not blank, no label; 2 neither
OFPAR:  GHI     R8
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      OPARSE
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
        LOAD    RD, PKIND
        LDN     RD
        LBNZ    OPR0
        LOAD    RD, PIND
        LDN     RD
        LBZ     OPR2
        STR     R2              ; blank: its spaces reach its LF (PEOL)
        GLO     R8
        ADD
        PLO     RB
        GHI     R8
        ADCI    0
        PHI     RB
        SEP     R4
        DW      GVA
        DW      PEOL
        GLO     R7
        STR     R2
        GLO     RB
        XOR
        LBNZ    OPR1
        GHI     R7
        STR     R2
        GHI     RB
        XOR
        LBNZ    OPR1
OPR2:   LDI     2
        SEP     R5
OPR1:   LDI     1
        SEP     R5
OPR0:   LDI     0
        SEP     R5
; STYLE: D = a level -> PKIND, PUP: I. A. 1. a. i., then 1. a. i. again
STYLE:  SMI     5
        BNF     SY2
SY1:    SMI     3
        BDF     SY1
        ADI     3 + 2
        BR      SY3
SY2:    ADI     5
SY3:    ADI     LOW(STYT)
        PLO     RD
        LDI     HIGH(STYT)
        ADCI    0
        PHI     RD
        LDN     RD
        PLO     RB
        LOAD    RD, PKIND
        GLO     RB
        ANI     0FH
        STR     RD
        LOAD    RD, PUP
        GLO     RB
        ANI     10H
        STR     RD
        SEP     R5
STYT:   DB      10H + K_ROM, 10H + K_LET, K_DEC, K_LET, K_ROM
; ONEXTL: RC = the start of the line after R8's (past its LF), or TEND
ONEXTL: GHI     R8
        PHI     RC
        GLO     R8
        PLO     RC
ON1:    GHI     RC
        XRI     HIGH(TEND)
        BZ      ON9
        LDA     RC
        XRI     0AH
        LBNZ     ON1
ON9:    SEP     R5
; OLSTRT: R8 back to its line's start. ATTOP: R8 = OTXB (the text's start)? DF = 1. ATEND: R8 = TEND? DF = 1.
OLSTRT: SEP     R4
        DW      ATTOP
        BDF     OL9
        DEC     R8
        LDN     R8
        INC     R8
        XRI     0AH
        BZ      OL9
        DEC     R8
        BR      OLSTRT
OL9:    SEP     R5
ATTOP:  SEP     R4
        DW      GVA
        DW      OTXB
        GLO     R7
        STR     R2
        GLO     R8
        XOR
        BNZ     AT0
        GHI     R7
        STR     R2
        GHI     R8
        XOR
        BNZ     AT0
AT1:    SMI     0
        SEP     R5
AT0:    ADI     0
        SEP     R5
ATEND:  GHI     R8
        XRI     HIGH(TEND)
        BZ      AT1
        ADI     0
        SEP     R5
OVN     EQU     8               ; OVT: LTWRITE1.OVL, 2, H (help), 3 .. 7 (ltwscan.inc)
OVMAXS  EQU     6               ; sectors in one at most (the overlays: 2, build.py)
OVT:    DS      5 * OVN         ; each: its sectors (0: none), its first sector (4 bytes, high first)
VFLG:   DB      0               ; Alt-V: 1 - back from VERSE (LTWRITER -i), the next Alt-V puts VNAME in
VGO:    DB      0               ; Alt-V: 1 - OV4 has put LTWRITER -v ... in KS_LINE
VNAME:  DB      '/CFG/_VERSE.TXT',0
ASN:    DB      0               ; AUTOSAVE=n (minutes; 0 off) - set at the start (ltwscan.inc)
K_DEC   EQU     2
K_LET   EQU     3
K_ROM   EQU     4
OTXB:   DW      0               ; the text's start (GH: the cursor at the part's top)
OLSP:   DW      0               ; the cursor's line's start
PIND:   DB      0
PLEV:   DB      0
PKIND:  DB      0
PUP:    DB      0
PTERM:  DB      0
PBUL:   DB      0
PLEND:  DW      0               ; (PIND .. PLEND in this order: ltwov1.asm copies them)
PTLEN:  DB      0
OTOK:   DW      0
PEOL:   DW      0
