; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; enset1.inc - in NANO.PRG's first part: LINES=CRLF's writer (/CFG/NANO.CFG; encfg.inc puts FPUTC in WB's two
;   calls of FPUT). FPUTC: CNT bytes from R8 to the writer, each LF as CR LF. DF = 1: failed.
FPUTC:  SEP     R4
        DW      GWB
        DB      V_CNT           ; RB = how many
        SEP     R4
        DW      GW9
        DB      V_OPTR          ; R9 = where in OB
FQL:    GLO     RB
        BNZ     FQ1
        GHI     RB
        BZ      FQD
FQ1:    DEC     RB
        LDN     R8
        XRI     0AH
        BNZ     FQ2
        LDI     0DH             ; a CR before a LF
        SEP     R4
        DW      FCB
        LBDF    FP9
FQ2:    LDA     R8
        SEP     R4
        DW      FCB
        LBDF    FP9
        BR      FQL
FQD:    GHI     R9
        PHI     R7
        GLO     R9
        PLO     R7
        SEP     R4
        DW      PW
        DB      V_OPTR
        LBR     FPOK
; FCB: D into OB at R9; OB full: out (OUTB), R9 = OB. R8, RB kept. DF = 1: failed.
FCB:    STR     R9
        INC     R9
        GHI     R9
        XRI     HIGH(OB + 512)
        LBNZ    FPOK
        GLO     R8
        STXD
        GHI     R8
        STXD
        GLO     RB
        STXD
        GHI     RB
        STXD
        SEP     R4
        DW      OUTB
        LOAD    R9, OB
        IRX
        LDXA
        PHI     RB
        LDXA
        PLO     RB
        LDXA
        PHI     R8
        LDX
        PLO     R8
        SEP     R5
