; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; xrayh.asm - /LIB/XRAYH.OVL: XRAY's ? screen (KHELP in xray.asm), loaded where the steps back are kept.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "out/xraysyms.inc"
        ORG     HIST
        DW      INITE           ; (XRAY checks it)
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[H',0
        LOAD    R8, KEYTX
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      RKEY
        LBR     KDRAW
KEYTX:
        INCL    "out/xkeys.inc" ; (xray/KEYS.TXT: xray_gen.py)
LPEND:
        END
