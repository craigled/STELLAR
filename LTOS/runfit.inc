; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; runfit.inc - RUNFIT, in XFER and SYSRX: a file about to be written gets its clusters in one run, where the card has
;   one. The kernel takes free clusters one at a time from KS_FHINT on (FREECL), so on a card with gaps a file of 2
;   clusters can be split by a used one - and LTWRITER can't read a part of itself that is in pieces. RUNFIT moves
;   KS_FHINT to the first run of free clusters long enough for the file, from KS_FHINT on (round once; a run does not
;   go round the end). None: KS_FHINT is left as it was, and the file is written as before.
; RUNFIT: RC = the file's sectors (0: nothing done). Uses RA R9 RC RD RF (and what KS_FATNEXT uses).

RUNFIT: GHI     RC
        LBNZ    RU1
        GLO     RC
        LBZ     RUX
RU1:    LOAD    RD, KS_SPC      ; its clusters: the sectors / SPC (1 2 4 ... 64), rounded up
        LDN     RD
        PLO     RA
RU2:    GLO     RA
        SHR
        LBZ     RU3
        PLO     RA
        INC     RC              ; (RC + 1) / 2
        GHI     RC
        SHR
        PHI     RC
        GLO     RC
        SHRC
        PLO     RC
        LBR     RU2
RU3:    LOAD    RD, RFWANT      ; RFWANT; RFLEN 0
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R4
        DW      RFZERO
        LOAD    RD, KS_FHINT    ; RA: the cluster looked at, from KS_FHINT; R9: tries left (NCLUS)
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, KS_NCLUS
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
RU4:    GHI     RA
        PHI     RC
        GLO     RA
        PLO     RC
        SEP     R4
        DW      KS_CLVALID
        LBDF    RU5
        LOAD    RA, 2           ; past the end: on from 2, the run so far gone
        LOAD    RC, 2
        SEP     R4
        DW      RFZERO
RU5:    SEP     R4              ; RC = its FAT entry
        DW      KS_FATNEXT
        LBDF    RUX             ; (the card failed: left to the writer)
        GHI     RC
        LBNZ    RU8
        GLO     RC
        LBNZ    RU8
        LOAD    RD, RFLEN       ; free: the run's first? its start
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBNZ    RU6
        LOAD    RD, RFST
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
RU6:    LOAD    RD, RFLEN + 1   ; one more in the run
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LOAD    RD, RFWANT      ; long enough? (RFLEN = RFWANT)
        LDA     RD
        STR     R2
        LDA     RD              ; (RD at RFLEN)
        PLO     RF
        LDA     RD
        XOR
        LBNZ    RU9
        GLO     RF
        STR     R2
        LDN     RD
        XOR
        LBNZ    RU9
        LOAD    RD, RFST        ; yes: the writer starts there
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, KS_FHINT
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
RUX:    SEP     R5
RU8:    SEP     R4              ; used: the run so far gone
        DW      RFZERO
RU9:    INC     RA              ; the next, while there are tries left
        DEC     R9
        GLO     R9
        LBNZ    RU4
        GHI     R9
        LBNZ    RU4
        SEP     R5              ; none: KS_FHINT as it was
RFZERO: LOAD    RD, RFLEN
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        SEP     R5

RFWANT: DS      2               ; RFWANT, RFLEN: in this order
RFLEN:  DS      2
RFST:   DS      2
