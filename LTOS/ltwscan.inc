; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwscan.inc - LTWRITER's start (with CFGRD, before ATTACH): where its gap overlays are on the card. Each,
;   LTWRITE1.OVL .. LTWRITE7.OVL and LTWRITEH.OVL (^G's help), found as NANO.OVL is (FINDP): in one run of clusters (else it cannot be read
;   later), at most OVMAXS sectors -> OVT: its sector count, then its first sector (4 bytes, high first). Not there,
;   too big or in pieces: a count of 0 (the key then says so). While LTWRITER runs, the kernel's own file calls
;   would overwrite $6C00-$6FFF (the overlay, the cut buffer), so OVRUN reads the sectors itself (ltwc.inc).
OVSCAN: LOAD    RA, OVT
        LDI     0
        PLO     RC
OS1:    GLO     RC              ; its name's 8th letter: OVXT + RC.0 (LTWRITE1.OVL ..: .OVL, so they go in /LIB)
        ADI     LOW(OVXT)
        PLO     RD
        LDI     HIGH(OVXT)
        ADCI    0
        PHI     RD
        LOAD    R9, OVNM + 7
        LDN     RD
        STR     R9
        GLO     RA
        STXD
        GHI     RA
        STXD
        GLO     RC
        STXD
        LOAD    RD, OVNM
        SEP     R4
        DW      FINDP
        IRX
        LDXA
        PLO     RC
        LDXA
        PHI     RA
        LDX
        PLO     RA
        LBDF    OS8
        LOAD    RD, KS_DSIZE + 2 ; its size (< 64 KB: the low half) -> sectors
        LDA     RD
        PHI     R7
        LDN     RD
        ADI     0FFH
        GHI     R7
        ADCI    1
        SHR
        PLO     RB              ; RB.0 = (size + 511) / 512
        LBZ     OS8
        SMI     OVMAXS + 1
        LBDF    OS8
        LOAD    RD, KS_DSIZE    ; (its high half: 0)
        LDA     RD
        LBNZ    OS8
        LDN     RD
        LBNZ    OS8
        LOAD    RD, KS_DCLUS    ; RC: its first cluster; R9 the same, as it walks
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        GLO     RC              ; (the name's character, RA, the count: kept over the kernel's calls)
        STXD
        GLO     RA
        STXD
        GHI     RA
        STXD
        GLO     RB
        STXD
OS2:    GHI     R9              ; the next cluster: the one after it, or the end
        PHI     RC
        GLO     R9
        PLO     RC
        SEP     R4
        DW      KS_FATNEXT
        LBDF    OS7
        GHI     RC
        XRI     0FFH
        BNZ     OS3
        GLO     RC
        SMI     0F8H
        BDF     OS4             ; $FFF8 up: the end
OS3:    INC     R9
        GLO     R9
        STR     R2
        GLO     RC
        XOR
        LBNZ    OS7
        GHI     R9
        STR     R2
        GHI     RC
        XOR
        LBNZ    OS7
        BR      OS2
OS4:    LOAD    RD, KS_DCLUS    ; in one run: its first sector
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_CL2LBA       ; R8:R7
        IRX
        LDXA
        PLO     RB
        LDXA
        PHI     RA
        LDX
        PLO     RA
        GLO     RB
        STR     RA
        INC     RA
        GHI     R8
        STR     RA
        INC     RA
        GLO     R8
        STR     RA
        INC     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        INC     RA
        IRX
        LDX
        PLO     RC
        LBR     OS9
OS7:    IRX                     ; in pieces
        LDXA
        LDXA
        PHI     RA
        LDXA
        PLO     RA
        LDX
        PLO     RC
OS8:    LDI     0               ; none: a count of 0
        STR     RA
        INC     RA
        INC     RA
        INC     RA
        INC     RA
        INC     RA
OS9:    INC     RC
        GLO     RC
        XRI     OVN
        LBNZ    OS1
        SEP     R5
OVNM:   DB      'LTWRITE1OVL'
OVXT:   DB      '12H34567'       ; OVT's order (OVRUN: OVENT's high 4 bits): LTWRITE1.OVL, 2, H (its help), 3 ..

; LTWOPT: LTWRITER -t TEMPLATE NAME (a new file: /CFG/TEMPLATE/TEMPLATE.TXT's text - TPLCP) / (Alt-P: print) / -k NAME (back from printing); RF at the arguments, left at the name.
;   -p: /_LTW.SH (hidden) = EROFF path > path.PRN, PRINT path.PRN, LTWRITER -k path - the path as given (WHOLE: the
;   whole path), then SH /_LTW (never back here).  -k: the script ends with this (K_SHHOOK 0),
;   EROFF and PRINT's words left to read until a key, then the document as always.
LTWOPT: SEP     R4
        DW      K_SKIPSP
        LDN     RF
        XRI     '-'
        BNZ     LO9
        INC     RF
        LDA     RF
        ORI     20H
        XRI     'k'
        LBZ     LOK
        XRI     'k' XOR 'p'
        LBZ     LOP
        XRI     'p' XOR 't'
        BZ      LOT
        XRI     't' XOR 'v'
        LBZ     LOV
        XRI     'v' XOR 'i'
        LBZ     LOI
        XRI     'i' XOR 's'
        LBZ     LOS
        DEC     RF
        DEC     RF
LO9:    SEP     R5
LOT:    SEP     R4              ; -t: the template's name -> TPLN (12 characters at most)
        DW      K_SKIPSP
        LOAD    RD, TPLN
        LDI     12
        PLO     RC
LT1:    LDN     RF
        SMI     21H
        BNF      LT2
        LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ      LT1
LT2:    LDI     0
        STR     RD
        LBR     K_SKIPSP
LOK:    LOAD    RD, K_SHHOOK
        LDI     0
        STR     RD
        SEP     R4
        DW      DLTW
        SEP     R4
        DW      K_PIN
        DB      0DH,0AH,'Press a key to go back to LTWRITER.',0
        SEP     R4
        DW      K_YESNO
        LBR     K_SKIPSP
LOP:    SEP     R4
        DW      K_SKIPSP
QLP1:    LOAD    RA, SCRB
        LOAD    RD, SCER
        SEP     R4
        DW      CPZ
        SEP     R4
        DW      CPP
        LOAD    RD, SCGT
        SEP     R4
        DW      CPZ
        SEP     R4
        DW      CPRN
        LOAD    RD, SCPR
        SEP     R4
        DW      CPZ
        SEP     R4
        DW      CPRN
        LOAD    RD, SCLW
        SEP     R4
        DW      CPZ
        SEP     R4
        DW      CPP
        LOAD    RD, SCNL
        SEP     R4
        DW      CPZ
LPW:    GLO     RA              ; RC = its length (-v comes in here too)
        SMI     LOW(SCRB)
        PLO     RC
        GHI     RA
        SMBI    HIGH(SCRB)
        PHI     RC
        GLO     RC
        STXD
        GHI     RC
        STXD
        LOAD    RF, SCNM
        LOAD    RD, SCN11
        SEP     R4
        DW      K_PARSE
        IRX
        LDXA
        PHI     RC
        LDX
        PLO     RC
        LBDF    LPF
        LOAD    RA, SCRB
        LOAD    RD, SCN11
        SEP     R4
        DW      K_SAVER
        LBDF    LPF
        LOAD    RF, SCNM        ; found again, its hidden bit set
        LOAD    RD, SCN11
        SEP     R4
        DW      K_PARSE
        LOAD    RD, SCN11
        SEP     R4
        DW      KS_FINDN
        BDF     LP8
        GLO     RF
        ADI     11
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        LDN     RF
        ORI     02H
        STR     RF
        LOAD    RD, KS_DSEC
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_DIRWR
LP8:    LOAD    RF, SCRUN       ; LINE = SH /_LTW; run it
        LOAD    RD, KS_LINE
LP8A:   LDA     RF
        STR     RD
        INC     RD
        BNZ     LP8A
        LBR     K_EXEC
LPF:    SEP     R4
        DW      K_PIN
        DB      'LTWRITER: /_LTW.SH could not be written (the card full?)',0DH,0AH,0
        LBR     K_MAIN
; -i n NAME (Alt-V, back from VERSE: the script's last line): ^_ n Enter Alt-V queued as keys, VFLG = 1
LOI:    SEP     R4              ; (back from Alt-V: /_LTW.SH goes)
        DW      DLTW
LOI2:    LOAD    RD, K_SHHOOK
        LDI     0
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        GHI     RF
        PHI     R9
        GLO     RF
        PLO     R9
        LDI     1FH
        SEP     R4
        DW      PUSHK
LI1:    LDN     R9
        SMI     21H
        BNF     LI2
        LDA     R9
        SEP     R4
        DW      PUSHK
        BR      LI1
LI2:    LDI     0DH
        SEP     R4
        DW      PUSHK
        LDI     1BH
        SEP     R4
        DW      PUSHK
        LDI     'v'
        SEP     R4
        DW      PUSHK
        LOAD    RD, VFLG
        LDI     1
        STR     RD
        GHI     R9
        PHI     RF
        GLO     R9
        PLO     RF
        LBR     K_SKIPSP
; -v n NAME ref (Alt-V): /_LTW.SH = VERSE ref >
;   /CFG/_VERSE.TXT, LTWRITER -i n path (the whole path, as WHOLE gives it); then SH /_LTW
LOV:    SEP     R4
        DW      K_SKIPSP
        LOAD    RD, VPN
        SEP     R4
        DW      VPUT
        SEP     R4
        DW      VSKW
        LOAD    RD, VPP         ; the path (LTWRITER gives it whole: WHOLE)
        SEP     R4
        DW      VPUT
    SEP     R4
        DW      VSKW
        LOAD    RD, VPR
        SEP     R4
        DW      VPUT
        LOAD    RA, SCRB
        LOAD    RD, SCVE
        SEP     R4
        DW      CPZ
        LOAD    RD, VPR
        SEP     R4
        DW      VGET
        SEP     R4
        DW      CPZ
        LOAD    RD, SCVO
        SEP     R4
        DW      CPZ
        LOAD    RD, VPN
        SEP     R4
        DW      VGETF
        SEP     R4
        DW      CPP
        LOAD    RD, SCSP
        SEP     R4
        DW      CPZ
        LOAD    RD, VPP
        SEP     R4
        DW      VGETF
        SEP     R4
        DW      CPP
        LOAD    RD, SCNL
        SEP     R4
        DW      CPZ
        LBR     LPW
; -s NAME (Alt-S): /_LTW.SH = SPELL path, LTWRITER -k path (the whole path, as WHOLE gives it); then SH /_LTW
LOS:    SEP     R4
        DW      K_SKIPSP
LSP1:   LOAD    RA, SCRB
        LOAD    RD, SCSPL
        SEP     R4
        DW      CPZ
        SEP     R4
        DW      CPP
        LOAD    RD, SCLW
        SEP     R4
        DW      CPZ
        SEP     R4
        DW      CPP
        LOAD    RD, SCNL
        SEP     R4
        DW      CPZ
        LBR     LPW
SCSPL:  DB      'SPELL ',0
; DLTW: /_LTW.SH done with (-k, -i: back from the shell) - deleted: left on the card, it could sit in a document's
;   FAT sector, and ATTACH would then need a new free one each time. RF kept.
DLTW:
        GHI     RF              ; /_LTW.SH done with: deleted (left on the card, it could sit in a document's FAT
        STXD                    ;  sector - ATTACH then needs a new free one each time; the -k path is whole)
        GLO     RF
        STXD
        LOAD    RF, SCNM
        LOAD    RD, SCRB
        SEP     R4
        DW      K_PARSE
        BDF     LKD1
        LOAD    RD, SCRB
        SEP     R4
        DW      KS_FINDN
        BDF     LKD1
        SEP     R4
        DW      KS_DELENT
LKD1:   IRX
        LDXA
        PLO     RF
        LDX
        PHI     RF
        SEP     R5
; VPUT: RF -> the word at RD.  VGET: the word at RD -> RD.  VGETF: -> RF.  VSKW: RF past a word and its spaces
VPUT:   GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R5
VGET:   LDA     RD
        PHI     RF
        LDN     RD
        PLO     RD
        GHI     RF
        PHI     RD
        SEP     R5
VGETF:  LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R5
VSKW:   LDN     RF
        SMI     21H
        LBNF    K_SKIPSP
        INC     RF
        BR      VSKW
VPN:    DW      0
VPP:    DW      0
VPR:    DW      0
SCVE:   DB      'VERSE ',0
SCVO:   DB      ' > /CFG/_VERSE.TXT',0DH,0AH,'LTWRITER -i ',0
SCSP:   DB      ' ',0
; CPZ: the 0-ended text at RD -> RA (RA on)
CPZ:    LDA     RD
        BZ       CZ9
        STR     RA
        INC     RA
        BR       CPZ
CZ9:    SEP     R5
; CPP: the path at RF (to a space or its end) -> RA (RA on, RF kept); RB: where its last '.' went (after any '/';
;   0: none)
CPP:    GHI     RF
        PHI     RC
        GLO     RF
        PLO     RC
        LDI     0
        PHI     RB
        PLO     RB
CP1:    LDN     RC
        SMI     21H
        BNF      CZ9
        LDA     RC
        STR     RA
        XRI     '.'
        BNZ      CP2
        GHI     RA
        PHI     RB
        GLO     RA
        PLO     RB
        BR       CP3
CP2:    XRI     '.' XOR '/'
        BNZ      CP3
        PHI     RB
CP3:    INC     RA
        BR       CP1
; CPRN: the path with .PRN for its extension -> RA
CPRN:   SEP     R4
        DW      CPP
        GHI     RB
        BZ       QCR1
        PHI     RA
        GLO     RB
        PLO     RA
QCR1:    LOAD    RD, SCPRN
        LBR      CPZ
SCRB    EQU     6000H           ; the script, made here (free at the start)
SCER:   DB      'EROFF ',0
SCGT:   DB      ' > ',0
SCPR:   DB      0DH,0AH,'PRINT ',0
SCLW:   DB      0DH,0AH,'LTWRITER -k ',0
SCNL:   DB      0DH,0AH,0
SCPRN:  DB      '.PRN',0
SCNM:   DB      '/_LTW.SH',0
SCRUN:  DB      'SH /_LTW',0
SCN11:  DS      11

; ---- recent documents (/CFG/LTWRITER.CFG: LAST= the last one, then RECENT= lines, the newest first, 4 at most)
; RECW (CFGWR, RF the file being made): the last file (CFGLP) the first RECENT= line; RECC = 1 (0: none)
RECW:   LOAD    RD, RECC
        LDI     0
        STR     RD
        LOAD    RD, CFGLP
        LDN     RD
        BZ       RW9
        LOAD    RD, RECK
RW1:    LDA     RD
        BZ      RW2
        STR     RF
        INC     RF
        BR      RW1
RW2:    LOAD    RD, CFGLP
RW3:    LDA     RD
        BZ      RW4
        STR     RF
        INC     RF
        BR      RW3
RW4:    LDI     0AH
        STR     RF
        INC     RF
        LOAD    RD, RECC
        LDI     1
        STR     RD
RW9:    SEP     R5
; RECQ: R8 a line (not LAST=): DF = 1 leave it out - a RECENT= line for this file or the last one, or past the
;   4th; else DF = 0 (R8 kept)
RECQ:   GHI     R8
        PHI     R9
        GLO     R8
        PLO     R9
        LOAD    RC, RECK
        SEP     R4
        DW      KEYM
        LBDF    RQK             ; not RECENT=: kept
        GHI     R8              ; its path: this file's (CFGB + 5)?
        PHI     RA
        GLO     R8
        PLO     RA
        LOAD    RD, CFGB + 5
        SEP     R4
        DW      LEQ
        LBDF    RQX
        GHI     R8              ; the last file's?
        PHI     RA
        GLO     R8
        PLO     RA
        LOAD    RD, CFGLP
        SEP     R4
        DW      LEQ
        LBDF    RQX
        LOAD    RD, RECC        ; 4 already?
        LDN     RD
        XRI     4
        LBZ     RQX
        LDN     RD
        ADI     1
        STR     RD
RQK:    GHI     R9
        PHI     R8
        GLO     R9
        PLO     R8
        ADI     0               ; DF = 0
        SEP     R5
RQX:    GHI     R9
        PHI     R8
        GLO     R9
        PLO     R8
        SMI     0               ; DF = 1
        SEP     R5
; LEQ: the text at RA and at RD the same (each to a 0, LF or CR: below 21H)? DF = 1 (RB used)
LEQ:    LDA     RA
        PHI     RB
        SMI     21H
        BDF     LQ1
        LDI     0
        PHI     RB
LQ1:    LDA     RD
        PLO     RB
        SMI     21H
        BDF     LQ2
        LDI     0
        PLO     RB
LQ2:    GHI     RB
        STR     R2
        GLO     RB
        XOR
        BNZ     LQ8
        GHI     RB
        BNZ     LEQ
        SMI     0
        SEP     R5
LQ8:    ADI     0               ; (D not 0: DF = 0)
        SEP     R5
; RECL (ASKNM): the recent files listed, 1 the last one (none: nothing)
RECL:   LOAD    RD, CFGLP
        LDN     RD
        LBZ     K_PCRLF         ; (past "Starting up...")
        SEP     R4
        DW      K_PIN
        DB      'Recent:       ',0DH,0AH,'  1  ',0
        LOAD    R8, CFGLP
        SEP     R4
        DW      RLP
        LDI     '2'
        PLO     RA
        LOAD    R8, CFGP
RL1:    LDN     R8
        BZ      RL9
        LOAD    RC, RECK
        SEP     R4
        DW      KEYM
        BDF     RL3
        SEP     R4
        DW      K_PIN
        DB      '  ',0
        GLO     RA
        SEP     R4
        DW      TXB
        INC     RA
        SEP     R4
        DW      K_PIN
        DB      '  ',0
        SEP     R4
        DW      RLP
RL3:    LDA     R8              ; to the next line
        BZ      RL8
        XRI     0AH
        BNZ     RL3
        BR      RL1
RL8:    DEC     R8
        BR      RL1
RL9:    SEP     R4
        DW      K_PIN
        DB      'A number picks one.',0DH,0AH,0
        SEP     R5
; RLP: the path at R8 (to below 21H), a new line (R8 left at its end)
RLP:    LDN     R8
        SMI     21H
        BNF     RLP9
        LDA     R8
        SEP     R4
        DW      TXB
        BR      RLP
RLP9:   LBR     K_PCRLF
; RECN (ASKNM's end): RF the name typed - 1 to 5 alone: that recent file's path instead
RECN:   LDN     RF
        SMI     '1'
        LBNF    RN9
        SMI     5
        LBDF    RN9
        ADI     5
        PLO     RA              ; 0-4
        INC     RF
        LDN     RF
        DEC     RF
        SMI     21H
        LBDF    RN9
        GLO     RA
        BNZ     RN2
        LOAD    RF, CFGLP       ; 1: the last file
        SEP     R5
RN2:    LOAD    R8, CFGP        ; 2-5: the RECENT= lines, in their order
RN3:    LDN     R8
        LBZ     RN9
        LOAD    RC, RECK
        SEP     R4
        DW      KEYM
        LBDF    RN5
        DEC     RA
        GLO     RA
        LBNZ    RN5
        LOAD    RF, INB         ; its name (it ends at the line's end) -> INB, 0-ended (63 at most)
        LDI     63
        PLO     RC
RN4:    LDA     R8
        STR     RF
        SMI     21H
        BNF     RN4E
        INC     RF
        DEC     RC
        GLO     RC
        LBNZ    RN4
RN4E:   LDI     0
        STR     RF
        LOAD    RF, INB
        SEP     R5
RN5:    LDA     R8
        BZ      RN6
        XRI     0AH
        BNZ     RN5
        LBR     RN3
RN6:    DEC     R8
        LBR     RN3
RN9:    SEP     R5
RECK:   DB      'RECENT=',0
RECC:   DB      0

; TPLCP (START, the name known, before ATTACH): -t given? the file must be new: /CFG/TEMPLATE/TPLN(.TXT) is
;   copied to it (2,047 bytes at most). Not there, or the file there already: said, back to LTOS.
TPLCP:  LOAD    RD, TPLN
        LDN     RD
        LBZ     TC9
        LOAD    RD, NOTE + V_DOCNM ; the file there already?
        SEP     R4
        DW      KS_FINDN
        LBNF    TCX
        LOAD    RD, KS_WDIR     ; WDIR kept (the file's folder)
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        GHI     R9
        STXD
        GLO     R9
        STXD
        LOAD    RA, TPLP + 14   ; the path: /CFG/TEMPLATE/ then the name, .TXT unless it has a '.'
        LOAD    RD, TPLN
        LDI     0
        PLO     RB
TC1:    LDA     RD
        BZ      TC2
        STR     RA
        INC     RA
        XRI     '.'
        BNZ     TC1
        INC     RB
        BR      TC1
TC2:    GLO     RB
        BNZ     TC3
        LOAD    RD, TPLX
TC2A:   LDA     RD
        STR     RA
        INC     RA
        BNZ     TC2A
        BR      TC4
TC3:    LDI     0
        STR     RA
TC4:    LOAD    RF, TPLP
        LOAD    RD, TP11
        SEP     R4
        DW      K_PARSE
        LBDF    TCN
        LOAD    RD, TP11
        SEP     R4
        DW      KS_FINDN
        LBDF    TCN
        LOAD    RD, KS_DSIZE    ; 2,047 bytes at most
        LDA     RD
        LBNZ    TCN
        LDA     RD
        LBNZ    TCN
        LDN     RD
        SMI     8
        LBDF    TCN
        LOAD    RD, KS_LDDST
        LDI     HIGH(CFGP)
        STR     RD
        INC     RD
        LDI     LOW(CFGP)
        STR     RD
        LOAD    RD, KS_LDSKIP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_LOADF
        LBDF    TCN
        IRX                     ; WDIR back
        LDXA
        PLO     R9
        LDX
        PHI     R9
        LOAD    RD, KS_WDIR
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        LOAD    RD, KS_DSIZE + 2 ; RC = its bytes
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RA, CFGP
        LOAD    RD, NOTE + V_DOCNM
        SEP     R4
        DW      K_SAVER
        LBDF    TCF
TC9:    SEP     R5
TCN:    SEP     R4
        DW      K_PIN
        DB      'No template ',0
        LOAD    R8, TPLP
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      K_PIN
        DB      ' (2,047 bytes at most).',0DH,0AH,0
        LBR     K_MAIN
TCX:    SEP     R4
        DW      K_PIN
        DB      'That file is there already: -t starts a new one.',0DH,0AH,0
        LBR     K_MAIN
TCF:    SEP     R4
        DW      K_PIN
        DB      'The new file could not be written (the card full?).',0DH,0AH,0
        LBR     K_MAIN
TPLX:   DB      '.TXT',0
TPLN:   DB      0
        DS      12
TPLP:   DB      '/CFG/TEMPLATE/'
        DS      18
TP11:   DS      11

; CRA (CFGRD): AUTOSAVE=n, 1 to 60 minutes -> ASN
CRA:    LDI     0
        PLO     RB
CA1:    LDN     R8
        SMI     '0'
        LBNF    CA2
        SMI     10
        LBDF    CA2
        GLO     RB
        SHL
        STR     R2
        SHL
        SHL
        ADD
        STR     R2
        LDA     R8
        SMI     '0'
        ADD
        PLO     RB
        SMI     100
        LBDF    CRN
        LBR     CA1
CA2:    GLO     RB
        LBZ     CRN
        SMI     61
        LBDF    CRN
        LOAD    RD, ASN
        GLO     RB
        STR     RD
        LBR     CRN
ASK:    DB      'AUTOSAVE=',0
