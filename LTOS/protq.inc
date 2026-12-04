; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; protq.inc - PROTQ: is the file KS_DNEXT or KS_FINDN just gave (RF -> its entry, KS_DATTR) read-only (PROTECT)?
; DF = 0: no. DF = 1: yes, and "NAME.EXT is protected (PROTECT -U to change it)." has been printed (the name copied
; to KS_FNAME for it). RF kept; RB.0, RC, RD used. (The kernel's DELENT refuses such a file anyway: this is the
; program saying so first, before it has done anything.)
PROTQ:  LOAD    RD, KS_DATTR
        LDN     RD
        SHR                     ; (bit 0, read-only, to DF)
        LBDF    PQ1
        SEP     R5
PQ1:    GLO     RF              ; (RF kept)
        STXD
        GHI     RF
        STXD
        GHI     RF              ; RC = the entry: its 11-byte name into KS_FNAME
        PHI     RC
        GLO     RF
        PLO     RC
        LOAD    RD, KS_FNAME
        LDI     11
        PLO     RB
PQ2:    LDA     RC
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    PQ2
        SEP     R4
        DW      KS_PFNAME
        SEP     R4
        DW      K_PIN
        DB      ' is protected (PROTECT -U to change it).',0DH,0AH,0
        IRX
        LDXA
        PHI     RF
        LDX
        PLO     RF
        SMI     0               ; DF = 1
        SEP     R5
; PROTF: RF -> a typed name (a path): is that file there and read-only? DF = 1: yes, and said (as PROTQ). RA, RC, RF
; kept (for K_SAVEF after it). KS_FNAME and KS_WDIR are left as KS_NAMEP makes them.
PROTF:  GHI     RA
        STXD
        GLO     RA
        STXD
        GHI     RC
        STXD
        GLO     RC
        STXD
        GHI     RF
        STXD
        GLO     RF
        STXD
        LOAD    RD, KS_FNAME
        SEP     R4
        DW      KS_NAMEP
        LOAD    RD, KS_FNAME
        SEP     R4
        DW      KS_FINDN
        LBDF    PF2             ; not there (DF = 1: made 0 below)
        SEP     R4
        DW      PROTQ
        LBR     PF3
PF2:    LDI     0
        SHR
PF3:    IRX                     ; (DF kept)
        LDXA
        PLO     RF
        LDXA
        PHI     RF
        LDXA
        PLO     RC
        LDXA
        PHI     RC
        LDXA
        PLO     RA
        LDX
        PHI     RA
        SEP     R5
