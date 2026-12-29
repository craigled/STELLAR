; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; Its output: see COPYING.EXCEPTION.
; ccend.asm - CC1.OVL, the end of CC: read by CC.PRG (MAIN2) into ENDWIN once the program is compiled, over the
;   code that compiles. It copies CC.LIB's parts and the extern file, writes the strings, first values and
;   variables, and saves the .ASM. CC.PRG's routines and variables by their names (out/ccsyms.inc, build.py).
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "cc.inc"
        INCL    "out/ccsyms.inc"

        ORG     ENDWIN
        DB      'CE'
        DW      CORE_END        ; (this CC.PRG's: MAIN2 checks it)
        LOAD    RD, USED        ; the runtime's parts used (/ and % need DM)
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        ANI     LOW(U_DIV + U_MOD)
        LBZ      ST2
        GHI     RC
        ORI     HIGH(U_DM)
        PHI     RC
ST2:    LOAD    RD, WANT
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R4
        DW      COPYLIB
        SEP     R4
        DW      COPYX
        LOAD    RD, OVSN        ; parts: OVL.LIB, their files' name
        LDN     RD
        BZ      ST3
        SEP     R4
        DW      OVLOUT
ST3:    SEP     R4
        DW      DATAOUT
        SEP     R4              ; -g: the program's names
        DW      GTAB
ST4:    LOAD    RD, OVF         ; the parts' own strings
        LDN     RD
        ADI     1
        STR     RD
        SMI     10
        BZ      ST5
        SEP     R4
        DW      DATAOUT
        LOAD    RD, OVO
        LDN     RD
        BZ      ST4
        LDI     0
        STR     RD
        SEP     R4
        DW      POUTI
        DB      '        ENDP',0AH,0
        BR      ST4
ST5:    SEP     R4
        DW      BSSOUT
        LBR     WFIN
; OVLOUT: OVL.LIB copied in; "_OVN:" the first part's file as 11 bytes, "_OVNL" where the digit is in it
OVLOUT: LOAD    RD, EXTN
        LOAD    RA, SOVLL
OO1:    LDA     RA
        STR     RD
        INC     RD
        BNZ     OO1
        SEP     R4
        DW      COPYX
        SEP     R4
        DW      POUTI
        DB      "_OVN:   DB      '",0
        LOAD    RA, ON11        ; NAME, 1, spaces to 8
        LDI     0
        PLO     R7              ; (R7.0 the characters done, R8.0 the name's length, 0FFH: not there yet)
        LDI     0FFH
        PLO     R8
OO2:    LDA     RA
        PHI     R8
        XRI     ' '
        BNZ     OO3
        GLO     R8
        XRI     0FFH
        BNZ     OO3
        GLO     R7
        PLO     R8
        LDI     '1'
        PHI     R8
OO3:    GHI     R8
        SEP     R4
        DW      OUTC
        INC     R7
        GLO     R7
        XRI     8
        BNZ     OO2
        GLO     R8
        XRI     0FFH
        BNZ     OO4
        LDI     8
        PLO     R8
OO4:    SEP     R4
        DW      POUTI
        DB      "OVL'",0AH,'_OVNL   EQU     ',0
        LDI     0
        PHI     RC
        GLO     R8
        PLO     RC
        SEP     R4
        DW      PDEC
        LDI     0AH
        LBR     OUTC
SOVLL:  DB      'OVL.LIB',0

; RECHD: RA -> a record: ARG = its label (kind, n, the name at RA), RA past the name; out "label:" padded to 7
RECHD:  LOAD    RD, ARGK
        LDA     RA
        ANI     0FH             ; (a string's part left out)
        STR     RD
        LOAD    RD, ARGN
        LDA     RA
        STR     RD
        INC     RD
        LDA     RA
        STR     RD
        LOAD    RD, ARGP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
RH1:    LDA     RA
        LBNZ     RH1
        SEP     R4
        DW      PDESC
        LDI     ':'
        SEP     R4
        DW      OUTC
        LDI     7
        LBR     PADTO
; DATAOUT: the strings (DB, 16 to a line) and first values (DW) - those of part OVF (0: the main part)
DATAOUT: LOAD   RA, DATS
DO1:    LOAD    RD, DATP        ; RA < DATP?
        LDA     RD
        STR     R2
        GHI     RA
        XOR
        BNZ     DO2
        LDN     RD
        STR     R2
        GLO     RA
        XOR
        LBZ     DO9
DO2:    LOAD    RD, OVF         ; this part's?
        LDN     RD
        SHL
        SHL
        SHL
        SHL
        STR     R2
        LDN     RA
        PLO     R7              ; (its kind)
        ANI     0F0H
        XOR
        BZ      DO2C
        INC     RA              ; no: past it
        INC     RA
        INC     RA
DO2A:   LDA     RA
        BNZ     DO2A
        GLO     R7
        ANI     0FH
        XRI     4
        BZ      DO2B
        INC     RA
        INC     RA
        LBR     DO1
DO2B:   LDA     RA
        PLO     RC
DO2D:   GLO     RC
        LBZ     DO1
        INC     RA
        DEC     RC
        BR      DO2D
DO2C:   LOAD    RD, OVF         ; the first of a part: PART n
        LDN     RD
        LBZ     DO2E
        STR     R2
        LOAD    RD, OVO
        LDN     RD
        LBNZ    DO2E
        LDI     1
        STR     RD
        LDN     R2
        PHI     R7
        SEP     R4
        DW      POUTI
        DB      '        PART    ',0
        GHI     R7
        ADI     '0'
        SEP     R4
        DW      OUTC
        LDI     0AH
        SEP     R4
        DW      OUTC
DO2E:   SEP     R4
        DW      RECHD
        GLO     R7
        ANI     0FH
        XRI     4
        BZ      DO3
        SEP     R4
        DW      POUTI
        DB      ' DW      ',0
        LDA     RA
        PHI     RC
        LDA     RA
        PLO     RC
        SEP     R4
        DW      PDEC
        LBR     DO8
DO3:    SEP     R4
        DW      POUTI
        DB      ' DB      ',0
        LDA     RA              ; R7.0 the length, R8.0 the byte's number
        PLO     R7
        LDI     0
        PLO     R8
DO4:    GLO     R8
        BZ     DO6
        ANI     0FH
        BNZ    DO5
        SEP     R4
        DW      POUTI
        DB      0AH,'        DB      ',0
        BR      DO6
DO5:    LDI     ','
        SEP     R4
        DW      OUTC
DO6:    GLO     R8              ; the byte, or the 0 after them
        STR     R2
        GLO     R7
        SM
        BZ      DO7
        LDA     RA
        LSKP
DO7:    LDI     0
        PLO     RC
        LDI     0
        PHI     RC
        SEP     R4
        DW      PDEC
        GLO     R8
        STR     R2
        GLO     R7
        XOR
        LBZ      DO8
        INC     R8
        LBR     DO4
DO8:    LDI     0AH
        SEP     R4
        DW      OUTC
        LBR     DO1
DO9:    SEP     R5
; BSSOUT: "_BSS:", the variables (DS), FILE's, "_BEND:", "END"
BSSOUT: SEP     R4
        DW      POUTI
        DB      '_BSS:',0AH,0
        LOAD    RA, BSSS
BO1:    LOAD    RD, BSSP
        LDA     RD
        STR     R2
        GHI     RA
        XOR
        BNZ     BO2
        LDN     RD
        STR     R2
        GLO     RA
        XOR
        LBZ      BO9
BO2:    SEP     R4
        DW      RECHD
        SEP     R4
        DW      POUTI
        DB      ' DS      ',0
        LDA     RA
        PHI     RC
        LDA     RA
        PLO     RC
        SEP     R4
        DW      PDEC
        LDI     0AH
        SEP     R4
        DW      OUTC
        LBR      BO1
BO9:    LOAD    RD, USED
        LDN     RD
        ANI     HIGH(U_FILE)
        LBZ     BO10
        SEP     R4
        DW      POUTI
        DB      '_FCNT:  DS      2',0AH,'_FPTR:  DS      2',0AH,'_FEOF:  DS      1',0AH,'_FN11:  DS      11',0AH,0
BO10:   LOAD    RD, OVSN
        LDN     RD
        LBZ      BO11
        SEP     R4
        DW      POUTI
        DB      '_OVV:   DS      36',0AH,0
BO11:   SEP     R4
        DW      POUTI
        DB      '_BEND:',0AH,0
        LOAD    RD, GFLAG       ; -g: "_DBGE   EQU     _BEND", +8000H if in parts
        LDN     RD
        LBZ      BO11B
        SEP     R4
        DW      POUTI
        DB      '_DBGE   EQU     _BEND',0
        LOAD    RD, OVSN
        LDN     RD
        LBZ      BO11A
        SEP     R4
        DW      POUTI
        DB      '+8000H',0
BO11A:  LDI     0AH
        SEP     R4
        DW      OUTC
BO11B:  LOAD    RD, OVSN
        LDN     RD
        BZ      BO12
        SEP     R4
        DW      POUTI
        DB      '_OVID   EQU     ',0
        LOAD    RD, SUM
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      PDEC
        SEP     R4
        DW      POUTI
        DB      '+_BSS',0AH,0
BO12:   SEP     R4
        DW      POUTI
        DB      '        END',0AH,0
        SEP     R5

; WFIN: the last sector, the FAT, the entry (the switch), the old file's clusters; "Saved ..."
WFIN:   LOAD    RD, OUTN        ; the size: NSEC x 512 + the part sector (little-endian, 4 bytes)
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, SIZE4
        GLO     RF
        STR     RD
        INC     RD
        GHI     RF
        SMI     HIGH(OUTB)
        PLO     RE
        LOAD    RB, NSEC
        LDA     RB
        PHI     R9
        LDN     RB
        PLO     R9
        GLO     R9
        SHL
        STR     R2
        GLO     RE
        OR
        STR     RD
        INC     RD
        GLO     R9
        SHL
        GHI     R9
        SHLC
        STR     RD
        INC     RD
        LDI     0
        SHLC
        STR     RD
        GLO     RF              ; the last part of a sector: 0s after it, out
        BNZ     WFI2
        GHI     RF
        XRI     HIGH(OUTB)
        BZ      WFI3
WFI2:   LDI     0
        STR     RF
        INC     RF
        GHI     RF
        XRI     HIGH(OUTB + 512)
        BNZ     WFI2
        SEP     R4
        DW      WRBLK
        LBDF    WFULL
WFI3:   SEP     R4
        DW      KS_FATFLUSH
        LBDF    WFULL
        LOAD    RF, OUTT        ; WDIR = the .ASM's folder again (reading the source and CC.LIB moved it)
        LOAD    RD, ON11
        SEP     R4
        DW      K_PARSE
        LOAD    RD, ESEC
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_DIRRD
        LBDF    WFULL
        SEP     R4
        DW      KS_STAMP
        LOAD    RD, EPTR
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, ON11        ; 0-10 the name
        LDI     11
        PLO     RB
WF3:    LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        BNZ     WF3
        LDI     20H             ; 11 archive; 12, 13
        STR     RF
        INC     RF
        LDI     0
        STR     RF
        INC     RF
        STR     RF
        INC     RF
        SEP     R4              ; 14-17 created
        DW      KS_PUTST
        LOAD    RD, KS_STD      ; 18-19 used
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        INC     RF
        LDI     0               ; 20-21
        STR     RF
        INC     RF
        STR     RF
        INC     RF
        SEP     R4              ; 22-25 written
        DW      KS_PUTST
        LOAD    RD, WFIRST      ; 26-27 the first cluster, 28-31 the size
        LDA     RD
        PHI     RC
        LDN     RD
        STR     RF
        INC     RF
        GHI     RC
        STR     RF
        INC     RF
        LOAD    RD, SIZE4
        LDI     4
        PLO     RB
WF4A:   LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        BNZ     WF4A
        LOAD    RD, ESEC
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_DIRWR
        LBDF    WFULL
        LOAD    RD, REPL        ; the old file's clusters
        LDN     RD
        LBZ      WF4
        LOAD    RD, OLDCL
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_FREECH
        SEP     R4
        DW      KS_FATFLUSH
WF4:    SEP     R4              ; ("Starting up..." rubbed out)
        DW      STUPE
        SEP     R4
        DW      K_PIN
        DB      'Saved ',0
        LOAD    RF, OUTT
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ': ',0
        LOAD    RD, NLINES
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RD
        GHI     RF
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' lines.',0DH,0AH,0
        LOAD    RD, K_STAT
        LDI     0
        STR     RD
        LBR     K_MAIN

        INCL    "cclib.inc"
OVEND:
        END
