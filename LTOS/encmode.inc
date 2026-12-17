; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; encmode.inc - in NANO.OVL's first half (NANO only, not LTWRITER): C mode, for a .C, .SC, .ASM or .H file
;   (NANO.CFG CMODE=0: never). encfg.inc's CMSET puts LBR CIND at HENTER and CINS in HCHAR's call to INS1.
;   Enter: a new line indented as the cursor's line is (as INDENT=1), and 4 more after a line ending '{'.
;   '}' typed with only spaces before it on its line: up to 4 of them taken off first.

; CIND: Enter in C mode
CIND:   SEP     R4
        DW      GW8
        DB      V_GL            ; R8 = R7 = the cursor
        LDI     0
        PLO     RB              ; RB.0: 4 if the line ends '{' (spaces after it left out)
CD0:    GLO     R8
        XRI     LOW(TS)
        BNZ     CD1
        GHI     R8
        XRI     HIGH(TS)
        BZ      CD2
CD1:    DEC     R8
        LDN     R8
        XRI     ' '
        BZ      CD0
        XRI     ' ' XOR '{'
        BNZ     CD2
        LDI     4
        PLO     RB
CD2:    SEP     R4
        DW      GW8
        DB      V_GL            ; R8 = R7 = the cursor again
CD3:    GLO     R8              ; back to the line's start (or the part's)
        XRI     LOW(TS)
        BNZ     CD4
        GHI     R8
        XRI     HIGH(TS)
        BZ      CD5
CD4:    DEC     R8
        LDN     R8
        XRI     0AH
        BNZ     CD3
        INC     R8
CD5:    LDI     0
        PLO     RC
CD6:    GLO     R8              ; its spaces, to the cursor
        STR     R2
        GLO     R7
        XOR
        BNZ     CD7
        GHI     R8
        STR     R2
        GHI     R7
        XOR
        BZ      CD8
CD7:    LDA     R8
        XRI     ' '
        BNZ     CD8
        INC     RC
        BR      CD6
CD8:    GLO     RB              ; + 4 after a '{'
        STR     R2
        GLO     RC
        ADD
        SEP     R4
        DW      PB
        DB      V_PGC
        LDI     0AH             ; the new line, then the spaces (AIND's end)
        SEP     R4
        DW      INS1
        LBDF    LOOP
        LBR     AI7

; CINS: a key's character into the text (HCHAR's call); '}' after only spaces: up to 4 of them off first
CINS:   XRI     '}'
        BZ      CB0
        XRI     '}'
        LBR     INS1
CB0:    SEP     R4
        DW      GW8
        DB      V_GL            ; R8 = the cursor
        LDI     0
        PLO     RC              ; the spaces before it
CB1:    GLO     R8
        XRI     LOW(TS)
        BNZ     CB2
        GHI     R8
        XRI     HIGH(TS)
        BZ      CB3
CB2:    DEC     R8
        LDN     R8
        XRI     0AH
        BZ      CB3
        XRI     0AH XOR ' '
        BNZ     CB9             ; something else on the line first: as typed
        INC     RC
        BR      CB1
CB3:    GLO     RC
        BZ      CB9
        SMI     5               ; at most 4
        BNF     CB4
        LDI     4
        PLO     RC
CB4:    GLO     RC
        SEP     R4
        DW      PB
        DB      V_PGC
        SEP     R4
        DW      MARK
        SEP     R4              ; the gap's low end back over them (as Backspace)
        DW      GW
        DB      V_GL
        SEP     R4
        DW      GB
        DB      V_PGC
        STR     R2
        GLO     R7
        SM
        PLO     R7
        GHI     R7
        SMBI    0
        PHI     R7
        SEP     R4
        DW      PW
        DB      V_GL
        LDI     4
        SEP     R4
        DW      SETRD
CB9:    LDI     '}'
        LBR     INS1
