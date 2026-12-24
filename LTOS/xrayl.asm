; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; xrayl.asm - /LIB/XRAYL.OVL: XRAY's lessons (xray/*.ASM), loaded into its sandbox when one is chosen (PICK in xray.asm): the
;   lesson VLES's record (title 0, about 0, bytes (1), the code) goes to LESB, then the program into the sandbox.
; out/xraysyms.inc: XRAY's own addresses (build.py xray_part)
        CPU     1802
        INCL    "ltos.inc"
        INCL    "out/xraysyms.inc"
        ORG     SBOX
        DW      INITE           ; (PICK checks it)
        LDI     VLES
        PLO     RA
        LDN     RA
        SMI     1
        SHL
        ADI     LOW(LTAB)
        PLO     RF
        LDI     HIGH(LTAB)
        ADCI    0
        PHI     RF
        LDA     RF
        PHI     R8
        LDN     RF
        PLO     R8
        LOAD    RD, LESB
        LDI     LESBN
        PLO     RC
PK1:    LDA     R8
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     PK1
        LBR     GOLES
        INCL    "out/xlesson.inc"
LPEND:                          ; (build.py: at or below $6C00)
        END
