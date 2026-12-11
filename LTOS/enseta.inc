; enseta.inc - in NANO.OVL's second half: LINES=CRLF's length (encfg.inc puts CLEN where WB and XSAVE call GLEN).
; CLEN: R7 = the part's length on the card, a CR before each LF: GLEN + its LFs.
CLEN:   LOAD    RC, 0
        SEP     R4
        DW      GWB
        DB      V_GL            ; [TS, GL)
        LOAD    R8, TS
        SEP     R4
        DW      CNLF
        SEP     R4
        DW      GW8
        DB      V_GH            ; [GH, TEND)
        LOAD    RB, TEND
        SEP     R4
        DW      CNLF
        SEP     R4
        DW      GLEN
        GLO     RC
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     RC
        STR     R2
        GHI     R7
        ADC
        PHI     R7
        SEP     R5
