; ensetb.inc - in NANO.OVL's first half: INDENT=1's Enter (encfg.inc puts LBR AIND at HENTER).
; AIND: a new line, then as many spaces as the cursor's line starts with (up to the cursor)
AIND:   SEP     R4
        DW      GW8
        DB      V_GL            ; R8 = R7 = the cursor
AI1:    GLO     R8              ; back to the line's start (or the part's)
        XRI     LOW(TS)
        BNZ     AI2
        GHI     R8
        XRI     HIGH(TS)
        BZ      AI3
AI2:    DEC     R8
        LDN     R8
        XRI     0AH
        BNZ     AI1
        INC     R8
AI3:    LDI     0
        PLO     RC
AI4:    GLO     R8              ; its spaces, to the cursor
        STR     R2
        GLO     R7
        XOR
        BNZ     AI5
        GHI     R8
        STR     R2
        GHI     R7
        XOR
        BZ      AI6
AI5:    LDA     R8
        XRI     ' '
        BNZ     AI6
        INC     RC
        BR      AI4
AI6:    GLO     RC
        SEP     R4
        DW      PB
        DB      V_PGC
        LDI     0AH             ; the new line
        SEP     R4
        DW      INS1
        LBDF    LOOP
AI7:    SEP     R4              ; then the spaces
        DW      GB
        DB      V_PGC
        LBZ     LOOP
        SMI     1
        SEP     R4
        DW      PB
        DB      V_PGC
        LDI     ' '
        SEP     R4
        DW      INS1
        LBDF    LOOP
        BR      AI7
; CNLF: RC + the LFs from R8 to RB
CNLF:   GLO     R8
        STR     R2
        GLO     RB
        XOR
        BNZ     CN2
        GHI     R8
        STR     R2
        GHI     RB
        XOR
        BZ      CN9
CN2:    LDA     R8
        XRI     0AH
        BNZ     CNLF
        INC     RC
        BR      CNLF
CN9:    SEP     R5
