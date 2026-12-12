; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwc.inc - LTWRITER's own code, at $6100-$68FF (the text's room ends at $6100 in LTWRITER). It is the start of
;   LTWRITER.OVL: loaded with the overlay's first half ($6900-$6DFF) in one copy, once ATTACH.PRG has run. The
;   first word: PEND (LTWRITER.PRG checks it). Built from enano.asm with LTW = 1 (build.py prg('ltwriter')).
;   WCHAR: a character typed, then word wrap at WIDTH (V_WID). HREFL: Alt-J, the paragraph filled again to WIDTH.
;   Undo (^Z) and redo (Alt-Z), LTWRITER's keys (KTABW, ALTTW): ltwundo.inc.
;   RE.1 is never touched; a call clobbers RE.0 and M(R2).
        ORG     TEND
OVLHD:  DW      PEND

; ---- WCHAR: the character typed (LP5J is patched to come here: encfg.inc) into the text; then, past the margin, the
;   line broken at its last space before the cursor (that space becomes the line's end). A space typed: no break.
;   No space in the line (but leading ones): no break - a word longer than the line stays whole.
WCHAR:  SEP     R4
        DW      INS1
        LBDF    LOOP
        SEP     R4              ; the undo log: 'I', the character
        DW      CUROFF
        DEC     R7
        SEP     R4
        DW      PVA
        DW      UPOS
        SEP     R4
        DW      GW
        DB      V_GL
        DEC     R7
        SEP     R4
        DW      PVA
        DW      USRC
        LDI     'I'
        SEP     R4
        DW      LOGN1
        SEP     R4
        DW      GB
        DB      V_ICH
        XRI     ' '
        LBZ     LOOP
        SEP     R4
        DW      GW8             ; R8 = the cursor (just past the character)
        DB      V_GL
        LDI     0
        PLO     RC              ; RC.0 the line's characters before the cursor (255 at most)
        PHI     RC
        PLO     RB              ; RB.0 1: a character that is not a space before the space found
        PHI     R9              ; R9 the last space (0: none yet)
WW1:    GLO     R8
        XRI     LOW(TS)
        LBNZ    WW2
        GHI     R8
        XRI     HIGH(TS)
        BZ      WW5
WW2:    DEC     R8
        LDN     R8
        XRI     0AH
        BZ      WW5
        GLO     RC
        XRI     0FFH
        BZ      WW3
        INC     RC
WW3:    LDN     R8
        XRI     ' '
        BNZ     WW4
        GHI     R9
        BNZ     WW1
        GHI     R8
        PHI     R9
        GLO     R8
        PLO     R9
        BR      WW1
WW4:    GHI     R9
        BZ      WW1
        LDI     1
        PLO     RB
        BR      WW1
WW5:    GHI     R9
        LBZ     LOOP
        GLO     RB
        LBZ     LOOP
        SEP     R4
        DW      GB
        DB      V_WID
        STR     R2
        GLO     RC
        SD                      ; WIDTH - the count: no borrow, within the margin
        LBDF    LOOP
        LDI     0AH             ; the space: the line's end
        STR     R9
        GLO     R9              ; (the undo log: 'R', part of the character's step)
        SMI     LOW(TS)
        PLO     R7
        GHI     R9
        SMBI    HIGH(TS)
        PHI     R7
        SEP     R4
        DW      PVA
        DW      UPOS
        LOAD    R7, LFC
        SEP     R4
        DW      PVA
        DW      USRC
        SEP     R4
        DW      GW
        DB      V_CLN
        INC     R7
        SEP     R4
        DW      PW
        DB      V_CLN
        LDI     2
        SEP     R4
        DW      SETRD
        LDI     'R' + 80H
        SEP     R4
        DW      LOGN1
        LBR     LOOP

; ---- HREFL: Alt-J - the paragraph filled again (LTWRITER.OV4: ltwov4.asm)
HREFL:  LOAD    RF, LOOP
        LDI     40H
        LBR     OVRUN

; ITEMQ: does the line at R8 start an item - a space, -, *, . (an EROFF line), or 1 to 4 letters or digits then
;   . or ) then a space (1. a) iv. B.)? DF = 1: yes. R8 kept (RA RD used).
ITEMQ:  GHI     R8
        PHI     RA
        GLO     R8
        PLO     RA
        LDN     RA
        XRI     ' '
        LBZ     IQY
        XRI     ' ' XOR '-'
        LBZ     IQY
        XRI     '-' XOR '*'
        LBZ     IQY
        XRI     '*' XOR '.'
        LBZ     IQY
        LDI     0
        PLO     RD
IQ1:    LDN     RA
        SMI     '0'
        BNF     IQ2
        SMI     10
        BNF     IQA             ; a digit
        LDN     RA
        ANI     0DFH
        SMI     'A'
        BNF     IQ2
        SMI     26
        BDF     IQ2
IQA:    INC     RA
        INC     RD
        GLO     RD
        SMI     5
        LBDF    IQN
        BR      IQ1
IQ2:    GLO     RD
        LBZ     IQN
        LDA     RA
        XRI     '.'
        LBZ     IQ3
        XRI     '.' XOR ')'
        LBNZ    IQN
IQ3:    LDN     RA
        XRI     ' '
        LBNZ    IQN
IQY:    SMI     0
        SEP     R5
IQN:    ADI     0
        SEP     R5
        INCL    "ltwundo.inc"
        INCL    "ltwrepl.inc"
        INCL    "ltwovl.inc"
LTWCE:                          ; (to $68FF at most)
