; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; xrays.asm - /LIB/XRAYS.OVL: XRAY's W, the program saved in /BIN/RAW (KSAVE in xray.asm), loaded where the steps back are
;   kept. The bytes from 0000 as far as the program was loaded or typed (VTOP), as memory is now.
; A file that is there is replaced only after a Y. After it the program is that file: L loads it again (a lesson stays one).
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/xraysyms.inc"
SPATH   EQU     HU              ; the path (38 at most: /BIN/RAW/, 25 typed, .BIN)
SN11    EQU     HU + 50         ;  its name as the directory has it
        ORG     HIST
        DW      INITE           ; (XRAY checks it)
        LDI     VRUN
        PLO     RA
        LDI     0
        STR     RA
        LOAD    RF, VTOP
        LDA     RF
        PHI     R7
        LDN     RF
        PLO     R7
        STR     R2
        GHI     R7
        OR
        LOAD    R8, M_NONE
        GLO     R7
        BNZ     SV0
        GHI     R7
        LBZ     KMSG
SV0:    DEC     R7
        GHI     R7              ; an empty one (N): 1 byte, 00
        BNZ     SV0A
        GLO     R7
        BNZ     SV0A
        LOAD    RF, SBOX
        LDN     RF
        LBZ     KMSG
SV0A:   SEP     R4
        DW      ASKA
        DB      ' is its last byte. Save it in /BIN/RAW as: ',0
        LBDF    LOOP
        LOAD    R8, INL
        LDN     R8
        LBZ     LOOP
        LOAD    R9, SPATH
SV1:    LDA     R8              ; a / in it: a path as it is
        BZ      SV2
        XRI     '/'
        BNZ     SV1
        BR      SV4
SV2:    LOAD    R8, SRAW
SV3:    LDA     R8
        BZ      SV4
        STR     R9
        INC     R9
        BR      SV3
SV4:    LOAD    R8, INL
        LDI     0
        PLO     RB              ; RB.0: a dot in its last part
SV5:    LDA     R8
        BZ      SV8
        STR     R2
        XRI     '/'
        BNZ     SV6
        PLO     RB
SV6:    LDN     R2
        XRI     '.'
        BNZ     SV7
        LDI     1
        PLO     RB
SV7:    LDN     R2              ; in capitals
        SMI     'a'
        BNF     SV7A
        SMI     26
        BDF     SV7A
        LDN     R2
        ANI     0DFH
        STR     R2
SV7A:   LDN     R2
        STR     R9
        INC     R9
        BR      SV5
SV8:    GLO     RB
        BNZ     SV10
        LOAD    R8, SBIN
SV9:    LDA     R8
        BZ      SV10
        STR     R9
        INC     R9
        BR      SV9
SV10:   LDI     0
        STR     R9
        LOAD    RD, 032DH       ; the kernel's own routines: this kernel only
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        BNZ     SVOLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        BZ      SV11
SVOLD:  LOAD    R8, M_OLD
        LBR     SVM
SV11:   LOAD    RF, SPATH
        LOAD    RD, SN11
        SEP     R4
        DW      K_PARSE         ; (it goes to the folder)
        LBDF    SVBAD
        LOAD    RD, SN11
        SEP     R4
        DW      KS_FINDN
        LBDF    SV12
        LOAD    RD, KS_DATTR    ; there: a folder, protected?
        LDN     RD
        ANI     11H
        BNZ     SVPRO
        LDI     HIGH(VARS)
        PHI     RA
        SEP     R4
        DW      ASK
        DB      'That file is there already. Y replaces it: ',0
        BDF     SVNOT
        LOAD    RF, INL
        LDN     RF
        ANI     0DFH
        XRI     'Y'
        BNZ     SVNOT
SV12:   LOAD    RF, VTOP
        LDA     RF
        PHI     RC
        LDN     RF
        PLO     RC
        LOAD    RD, SN11
        LOAD    RA, SBOX
        SEP     R4
        DW      K_SAVER
        BNF     SV13
        XRI     4
        BZ      SVPRO
        XRI     4 XOR 3
        BZ      SVCRD
        LOAD    R8, M_FULL
        BR      SVM
SVCRD:  LOAD    R8, M_CARD
        BR      SVM
SVPRO:  LOAD    R8, M_PROT
        BR      SVM
SVBAD:  LOAD    R8, M_BAD
        BR      SVM
SVNOT:  LOAD    R8, M_NOT
SVM:    LDI     HIGH(VARS)
        PHI     RA
        LBR     KMSG
; saved: a file, or one's own code, is this file now
SV13:   LDI     HIGH(VARS)
        PHI     RA
        LDI     VLES
        PLO     RA
        LDN     RA
        ANI     7FH
        BNZ     SV15
        STR     RA
        LOAD    R8, SPATH
        LOAD    RF, NAMEB
SV14:   LDA     R8
        STR     RF
        INC     RF
        BNZ     SV14
SV15:   LOAD    R8, M_SAVED
        SEP     R4
        DW      SETMS
        LBR     KDRAW
SRAW:   DB      '/BIN/RAW/',0
SBIN:   DB      '.BIN',0
M_SAVED: DB     'Saved.',0
M_NONE: DB      'Nothing to save yet: E types a program in.',0
M_NOT:  DB      'Not saved.',0
M_FULL: DB      'Not saved: the card or folder is full.',0
M_CARD: DB      'Not saved: the card failed.',0
M_PROT: DB      'Not saved: that name is a folder, or protected (PROTECT -U).',0
M_BAD:  DB      'Not saved: not a name (8 letters at most), or no such folder.',0
M_OLD:  DB      'Not saved: update LTOS first.',0
LPEND:
        END
