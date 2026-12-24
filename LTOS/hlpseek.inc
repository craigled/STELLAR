; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; hlpseek.inc - HSEEK, shared by HELP and MAN (INCL'd among a program's own routines): straight to a page's place
;   in a help part, the place HELP.IDX gives.
;
;   HELP.IDX (build.py's help_idx): for each command NAME[,OTHER...], 0, its part (1-7), its record's offset in
;   that part (2 bytes, high first); then a 0.
;
;   HSEEK   the file just opened (KS_FOPEN), RA = an offset: its sector read, RF -> the byte, RC = the bytes left of
;           that sector from it on (KS_FREAD goes on with the next). DF = 1: past the file's end, or the card failed.
;           Uses R7 R8 RA RB RD (and all the kernel's card routines use).
HSEEK:  LOAD    RD, KS_FREM+2   ; the sectors before it: off what is left of the file ...
        GHI     RA
        ANI     0FEH
        STR     R2
        LDN     RD
        SM
        STR     RD
        LBNF    HSK9            ; (a help part is under 64 KB)
        LOAD    RD, KS_SPC
        LDN     RD
        PLO     RB              ; RB.0 = sectors a cluster (a power of 2)
        SMI     1
        STR     R2
        GHI     RA
        SHR
        PLO     RC              ; RC.0 = the sector
        AND
        PLO     R7
        LOAD    RD, KS_FSEC     ; ... its sector in its cluster ...
        GLO     R7
        STR     RD
HSK1:   GLO     RB              ; ... RC.0 = the clusters before it
        SHR
        LBZ     HSK2
        PLO     RB
        GLO     RC
        SHR
        PLO     RC
        LBR     HSK1
HSK2:   GLO     RA              ; (kept: the offset in the sector, the clusters to pass)
        STXD
        GHI     RA
        ANI     1
        STXD
        GLO     RC
        STXD
        LOAD    RD, KS_FCLUS
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
HSK3:   IRX
        LDX
        LBZ     HSK4
        SMI     1
        STXD
        SEP     R4
        DW      KS_FATNEXT
        LBNF    HSK3
        IRX                     ; the card failed: the stack as it was
        IRX
        IRX
HSK9:   SMI     0
        SEP     R5
HSK4:   STXD                    ; (0 again: the stack below is the calls')
        LOAD    RD, KS_FCLUS
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R4
        DW      KS_FREAD        ; RC = its bytes in DATBUF
        IRX
        IRX
        LDXA
        PHI     RA
        LDX
        PLO     RA              ; RA = the offset in the sector
        LBDF    HSK9
        GLO     RA              ; RF = DATBUF + RA, RC = RC - RA
        ADI     LOW(KS_DATBUF)
        PLO     RF
        GHI     RA
        ADCI    HIGH(KS_DATBUF)
        PHI     RF
        GLO     RA
        STR     R2
        GLO     RC
        SM
        PLO     RC
        GHI     RA
        STR     R2
        GHI     RC
        SMB
        PHI     RC
        LBNF    HSK9
        ADI     0
        SEP     R5
