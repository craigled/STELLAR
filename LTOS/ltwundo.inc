; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwundo.inc - LTWRITER's undo (^Z) and redo (Alt-Z), in ltwc.inc ($6100-$68FF).
;   The log: LOGB-LOGE (256 bytes at $7000, after the cut buffer: 512 bytes in LTWRITER), records one after another from LOGB to LTOP:
;     type, the place (2 bytes, high first: an offset in the part's text), n (1-250), n bytes, n again (to go back)
;   type 'I': n bytes put in at the place (typed, Enter, Tab, ^U); 'B' / 'D': deleted by Backspace / Delete;
;   'X': cut (^K); 'R': one byte made this one (a space <-> a line end: word wrap, Alt-J).
;   +80H: part of the step before it (undo and redo take the whole step). LTOP..UEND: steps undone (redo).
;   For one part only: the part's place (WOFF) when the log began - another part, a new log. A full log loses its
;   oldest steps. Typing goes in one 'I' a word at a time.
;   How each key is logged: KTABW sends the editing keys through UBS UDEL UCUT UPST UENT UTAB (UPRE: what to log,
;   the text's length before); LOOP's first call is UPOST (encfg.inc puts LBR UPOST there): the length after tells
;   what the key did. Typing (WCHAR) and Alt-J (HREFL) log their own.
LOGB    EQU     CLIP + CLIPMX
LOGE    EQU     7100H           ; (RING)

KTABW:  DB      7FH             ; LTWRITER's keys first (the first that matches is used), then NANO's
        DW      UBS
        DB      08H
        DW      UBS
        DB      K_DEL
        DW      UDEL
        DB      04H
        DW      UDEL
        DB      18H
        DW      UCUT
        DB      16H
        DW      UPST
        DB      15H
        DW      UPST
        DB      0AH
        DW      UENT
        DB      0DH
        DW      UENT
        DB      09H
        DW      UTAB
        DB      1AH
        DW      UNDO
        DB      12H
        DW      HREPL
        DB      K_REDO
        DW      REDO
        DB      K_REFL
        DW      HREFL
        DB      K_STAB
        DW      USTAB
        DB      K_RENUM
        DW      HRENUM
        DB      K_PRNT
        DW      HPRNT
        DB      K_LAYT
        DW      HLAYT
        DB      K_DATE
        DW      HDATE
        DB      K_VERS
        DW      HVERS
        DB      K_SPEL
        DW      HSPEL
        DB      K_BMS
        DW      HBMS
        DB      K_INS
        DW      HINS
        DB      K_WOUT
        DW      HWOUT
        DB      K_DELL
        DW      HDELL
        DB      K_BM1
        DW      HBM1
        DB      K_BM1 + 1
        DW      HBM2
        DB      K_BM1 + 2
        DW      HBM3
        DB      K_BM1 + 3
        DW      HBM4
        INCL    "enkeys.inc"
        DB      0
ALTTW:  DB      1BH,1BH,'j',K_REFL,'z',K_REDO,'Z',K_STAB,09H,K_STAB,'n',K_RENUM,'p',K_PRNT,'l',K_LAYT,'d',K_DATE,'v',K_VERS,'s',K_SPEL,'m',K_BMS,'i',K_INS,'o',K_WOUT,'k',K_DELL,'1',K_BM1,'2',K_BM1+1,'3',K_BM1+2,'4',K_BM1+3
        DB      5CH,K_TOP,'/',K_BOT,'a',K_MARK,'A',K_UP,'B',K_DN,'C',K_RT,'D',K_LT,'6',K_COPY,'c',K_POS,0     ; (as ALTT)

ESCTW:  DB      'Z',K_STAB,'A',K_UP,'B',K_DN,'C',K_RT,'D',K_LT,'H',K_HOME,'F',K_END,0     ; (as ESCT)

; the log's variables (their first values come with LTWRITER.OVL)
LTOP:   DW      LOGB            ; the end of the steps done
UEND:   DW      LOGB            ; the end of the steps undone (redo)
LWOFF:  DW      0FFFFH          ; the part the log is for
UPLEN:  DW      0               ; before a key: the text's length, the part
UPWOFF: DW      0
UPOS:   DW      0               ; a record: its place, its bytes (where they are), its type, n
USRC:   DW      0
LTYP:   DB      0
UN:     DB      0
UT:     DB      0
UOP:    DB      0               ; the key to log (its type; 0: none)
UCH:    DB      0               ; the character Backspace / Delete takes
UB:     DB      0
LGRP:   DB      0               ; Alt-J: 0 for its first change, then 80H
LFC:    DB      0AH


; ---- the keys that edit: what to log, then the key's own handler
UBS:    SEP     R4              ; Backspace: the character before the cursor (none at the part's top)
        DW      CUROFF
        GLO     R7
        BNZ     UB1
        GHI     R7
        LBZ     HBS
UB1:    SEP     R4
        DW      GW
        DB      V_GL
        DEC     R7
        LDN     R7
        PHI     RA
        LOAD    RD, UCH
        GHI     RA
        STR     RD
        LDI     'B'
        SEP     R4
        DW      UPRE
        LBR     HBS
UDEL:   SEP     R4              ; Delete: the character at the cursor
        DW      GW
        DB      V_GH
        GHI     R7
        XRI     HIGH(TEND)
        LBZ     HDEL
        LDN     R7
        PHI     RA
        LOAD    RD, UCH
        GHI     RA
        STR     RD
        LDI     'D'
        SEP     R4
        DW      UPRE
        LBR     HDEL
UCUT:   LDI     'X'
        SEP     R4
        DW      UPRE
        LBR     HCUTX
UPST:   LDI     'I'
        SEP     R4
        DW      UPRE
        LBR     HPASTE
UENT:   LOAD    RF, UENT1       ; an outline line: LTWRITER.OV1 (else, or if it says so: Enter)
        LDI     0
        LBR     OUTQ
UENT1:  LDI     'I'
        SEP     R4
        DW      UPRE
        LBR     HENTER
UTAB:   LOAD    RF, UTAB1       ; the same for Tab
        LDI     1
        LBR     OUTQ
UTAB1:  LDI     'I'
        SEP     R4
        DW      UPRE
        LBR     HTAB
USTAB:  LDI     2              ; Shift-Tab (Esc [ Z, Alt-Tab): LTWRITER.OV1
        LBR     OVRUNL
HRENUM: LDI     10H            ; Alt-N: the outline numbered again
        LBR     OVRUNL
; Bookmarks: Alt-M then 1-4 marks the cursor's line; Alt-1 .. Alt-4 goes back to it (NANO's go to a line: GO4,
;   across parts). Kept while LTWRITER runs.
HBMS:   SEP     R4
        DW      MSGI
        DB      'Bookmark: 1 2 3 4?',0
        SEP     R4
        DW      RKEY
        SMI     '1'
        BNF     BMX
        SMI     4
        BDF     BMX
        ADI     4
        SHL
        ADI     LOW(BMT)
        PLO     R9
        LDI     HIGH(BMT)
        ADCI    0
        PHI     R9
        SEP     R4              ; its line + 1 (0: none) = the lines before the part + the cursor's line + 1
        DW      GWB
        DB      V_LOFF
        SEP     R4
        DW      GW
        DB      V_CLN
        INC     R7
        GLO     RB
        STR     R2
        GLO     R7
        ADD
        STR     R9
        INC     R9
        GHI     RB
        STR     R2
        GHI     R7
        ADC
        STR     R9
        SEP     R4
        DW      MSGI
        DB      'Bookmark set',0
        LBR     LOOP
BMX:    SEP     R4
        DW      CLRMSG
        LBR     LOOP
HBM1:   LDI     0
        BR      HBM
HBM2:   LDI     2
        BR      HBM
HBM3:   LDI     4
        BR      HBM
HBM4:   LDI     6
HBM:    ADI     LOW(BMT)
        PLO     R9
        LDI     HIGH(BMT)
        ADCI    0
        PHI     R9
        LDA     R9
        PLO     RB
        LDN     R9
        PHI     RB
        GLO     RB
        BNZ     HBM5
        GHI     RB
        BNZ     HBM5
        SEP     R4
        DW      MSGI
        DB      'No bookmark there (Alt-M sets one)',0
        LBR     LOOP
HBM5:   DEC     RB
        LBR     GO4
BMT:    DW      0, 0, 0, 0      ; (low byte first) the lines + 1
; HVERS: Alt-V. Back from VERSE (LTWRITER -i queued ^_ n Enter Alt-V: VFLG): /CFG/_VERSE.TXT put in (OV6). Else
;   OV4 asks for the verse and puts LTWRITER -v n path ref in KS_LINE (VGO): written, then left for it (ltwscan.inc)
HVERS:  LOAD    RD, VFLG
        LDN     RD
        BZ      HV1
        LDI     0
        STR     RD
        LOAD    RF, VNAME
        LOAD    RD, INB
HV0:    LDA     RF
        STR     RD
        INC     RD
        BNZ     HV0
        LDI     62H     
        LBR     OVRUNL
HV1:    LOAD    RF, HVGO
        LDI     42H
        LBR     OVRUN
HVGO:   LOAD    RD, VGO
        LDN     RD
        LBZ     LOOP
        LDI     0
        STR     RD
        SEP     R4
        DW      GB
        DB      V_MOD
        LBZ     HP4
        SEP     R4
        DW      SAVE
        LBDF    LOOP
        LBR     HP4
HINS:   LDI     60H             ; Alt-I, Alt-O: LTWRITER.OV6
        BR      HIO
HDELL:  LDI     52H             ; Alt-K: lines deleted by number (LTWRITER.OV5)
        BR      HIO
HWOUT:  LDI     61H
HIO:    PHI     RA
        LOAD    RF, LOOP
        GHI     RA
        LBR     OVRUN
HDATE:  LDI     41H            ; Alt-D: the date (LTWRITER.OV4)
        LBR     OVRUNL
HLAYT:  LDI     30H            ; Alt-L: the layout menu (LTWRITER.OV3: OVT's fourth)
        LBR     OVRUNL
; ^O: leave for another file: its name asked for, then as ^Q; QUIT runs this editor again with it
HOPEN:  LOAD    R8, OPENT
        SEP     R4
        DW      PROMPT
        LBDF    LOOP
        LOAD    RD, INB
        LDN     RD
        LBZ     LOOP
        LDI     1
        LBR     HX0
; ^K: LTWRITEH.OVL (packed as NANO's help: 80H + n is n spaces), a sector at a time
HHELP:  LOAD    RA, OVT + 10    ; (the third in OVT)
        LDA     RA
        LBZ     HH8
        PLO     RC
        LDA     RA
        PHI     R8
        LDA     RA
        PLO     R8
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[H',0
HH1:    GLO     R7
        STXD
        GHI     R7
        STXD
        GLO     R8
        STXD
        GHI     R8
        STXD
        GLO     RC
        STXD
        LOAD    RF, IB
        SEP     R4
        DW      KS_IDERD
        LOAD    RD, IB + 512    ; (a 0 after the sector: OB's first byte)
        LDI     0
        STR     RD
        LOAD    R8, IB
        SEP     R4
        DW      TSTR
        IRX
        LDXA
        PLO     RC
        LDXA
        PHI     R8
        LDXA
        PLO     R8
        LDXA
        PHI     R7
        LDX
        PLO     R7
        INC     R7
        GLO     R7
        BNZ     HH2
        GHI     R7
        BNZ     HH2
        INC     R8
HH2:    DEC     RC
        GLO     RC
        LBNZ    HH1
        SEP     R4
        DW      RKEY
        LBR     HREFR
HH8:    SEP     R4
        DW      MSGI
        DB      'No LTWRITEH.OVL',0
        LBR     LOOP

PRTL:   DB      'LTWRITER -p ',0 ; Alt-P's command (HPRNT)
; HPRNT: Alt-P - written first if changed, then LTWRITER -p NAME.EXT (its start: the script that prints)
HPRNT:  LDI     'p'             ; Alt-P: LTWRITER -p; Alt-S: LTWRITER -s (the letter in PRTL)
        BR      HPR0
HSPEL:  LDI     's'
HPR0:   PLO     RB
        LOAD    RD, PRTL + 10
        GLO     RB
        STR     RD
        SEP     R4
        DW      GB
        DB      V_MOD
        BZ     HP1
        SEP     R4
        DW      SAVE
        LBDF    LOOP
HP1:    LOAD    RF, PRTL
        LOAD    RD, KS_LINE
HP2:    LDA     RF
        STR     RD
        INC     RD
        BNZ     HP2
        DEC     RD
        SEP     R4              ; the file's whole path (the shell may be in another folder; no /CFG: no LAST=)
        DW      WHOLE
HP4:    LOAD    RD, QUITJ + 1   ; QUIT, then K_EXEC (not K_MAIN)
        LDI     HIGH(K_EXEC)
        STR     RD
        INC     RD
        LDI     LOW(K_EXEC)
        STR     RD
        LBR     QUIT
; RKW (RKEY): an Esc with nothing soon after it - the next key, however long it takes: Esc again is a lone Esc
;   (a prompt's cancel; in the text it only takes the mark away), any other its Alt key (Craig 2026-12-12)
RKW:    SEP     R4
        DW      GETK
        XRI     1BH
        LBZ     RKESC
        XRI     1BH
        LBR     RKCAP           ; (enovla.inc)
; WHOLE: the file's whole path -> RD ("/DOCS/LETTER.TXT", 0-ended; RD at the 0): its folder (V_MYDIR) named by the
;   kernel's WHERE (CWD set to it a moment; then WDIR = it, CWD back), "/", NAMEZ. WHERE's text is at $7180-$71C7 (the key ring, INB).
WHOLE:  GHI     RD
        STXD
        GLO     RD
        STXD
        LOAD    RD, NOTE + V_MYDIR ; RA = the document's folder (WDIR moves: the overlays' /LIB ..), RB = CWD;
        LDA     RD              ;  CWD = it
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, KS_CWD
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        DEC     RD
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        GHI     RB
        STXD
        GLO     RB
        STXD
        GHI     RA
        STXD
        GLO     RA
        STXD
        SEP     R4
        DW      KS_WHERE        ; RF -> the folder's path ("" for the root)
        IRX
        LDXA
        PLO     RA
        LDXA
        PHI     RA
        LDXA
        PLO     RB
        LDXA
        PHI     RB
        LDXA
        PLO     RD
        LDX
        PHI     RD
        LOAD    RC, KS_WDIR     ; WDIR, CWD back
        GHI     RA
        STR     RC
        INC     RC
        GLO     RA
        STR     RC
        INC     RC
        GHI     RB
        STR     RC
        INC     RC
        GLO     RB
        STR     RC
WH1:    LDA     RF
        BZ      WH2
        STR     RD
        INC     RD
        BR      WH1
WH2:    LDI     '/'
        STR     RD
        INC     RD
        LOAD    RF, NAMEZ
WH3:    LDA     RF
        STR     RD
        BZ      WH9
        INC     RD
        BR      WH3
WH9:    SEP     R5
; OUTQ: D = what OV1 is to do: the cursor's line an item (ITEMQ)? OVRUN; else the key's own (RF)
OUTQ:   STXD
        SEP     R4
        DW      LSTART
        GLO     R7
        ADI     LOW(TS)
        PLO     R8
        GHI     R7
        ADCI    HIGH(TS)
        PHI     R8
        SEP     R4
        DW      ITEMQ
        IRX
        LDX
        LBDF    OVRUN
        BR      OVJF
OVJF:   GHI     RF              ; (an LBR to RF)
        PHI     R7
        GLO     RF
        PLO     R7
        LOAD    RF, OVJ + 1
        GHI     R7
        STR     RF
        INC     RF
        GLO     R7
        STR     RF
        LBR     OVJ
; UPRE: D the type to log after the key: kept, with the text's length and the part
UPRE:   PHI     RA
        LOAD    RD, UOP
        GHI     RA
        STR     RD
        SEP     R4
        DW      GLEN
        SEP     R4
        DW      PVA
        DW      UPLEN
        SEP     R4
        DW      GW
        DB      V_WOFF
        SEP     R4
        DW      PVA
        DW      UPWOFF
        SEP     R5

; ---- UPOST: at LOOP (in place of its first call, FIXUP): a key to log? Its change, from the length now.
UPOST:  LOAD    RA, UOP
        LDN     RA
        LBZ     UP9
        PHI     RB
        LOAD    RD, LTYP
        GHI     RB
        STR     RD
        LDI     0
        STR     RA
        SEP     R4              ; another part: the log no longer fits it
        DW      GW
        DB      V_WOFF
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      UPWOFF
        GLO     R7
        STR     R2
        GLO     RB
        XOR
        LBNZ    UP8
        GHI     R7
        STR     R2
        GHI     RB
        XOR
        LBNZ    UP8
        SEP     R4              ; RC = the length now - before
        DW      GLEN
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      UPLEN
        GLO     R7
        STR     R2
        GLO     RB
        SM
        PLO     RC
        GHI     R7
        STR     R2
        GHI     RB
        SMB
        PHI     RC
        LOAD    RD, LTYP
        LDN     RD
        XRI     'I'
        BZ      UPI
        XRI     'I' XOR 'X'
        BZ      UPX
        GHI     RC              ; 'B' / 'D': one character less, else nothing to log
        XRI     0FFH
        LBNZ    UP9
        GLO     RC
        XRI     0FFH
        LBNZ    UP9
        SEP     R4
        DW      CUROFF
        SEP     R4
        DW      PVA
        DW      UPOS
        LOAD    R7, UCH
        LDI     1               ; (one byte: RC was -1)
        PLO     RC
        LBR     UPL1
UPI:    GHI     RC              ; 'I': RC bytes more, just before the cursor
        LBNZ    UP8             ; (more than 255, or fewer: no undo for it)
        GLO     RC
        LBZ     UP9
        SEP     R4
        DW      CUROFF
        SEP     R4
        DW      SUBRC
        SEP     R4
        DW      PVA
        DW      UPOS
        SEP     R4
        DW      GW
        DB      V_GL
        SEP     R4
        DW      SUBRC
        LBR     UPL1
UPX:    GLO     RC              ; 'X': RC bytes fewer - the cut buffer's last RC
        SDI     0
        PLO     RC
        GHI     RC
        SDBI    0
        PHI     RC
        LBNZ    UP8
        GLO     RC
        LBZ     UP9
        SEP     R4              ; (the cut buffer has fewer: it was full - no undo for it)
        DW      GW
        DB      V_CLIPN
        GLO     RC
        STR     R2
        GLO     R7
        SM
        GHI     R7
        SMBI    0
        LBNF    UP8
        GLO     R7              ; R7 = CLIP + CLIPN - RC
        ADI     LOW(CLIP)
        PLO     R7
        GHI     R7
        ADCI    HIGH(CLIP)
        PHI     R7
        SEP     R4
        DW      SUBRC
        SEP     R4
        DW      PVA
        DW      USRC
        SEP     R4
        DW      CUROFF
        SEP     R4
        DW      PVA
        DW      UPOS
        BR      UPL2
UPL1:   SEP     R4
        DW      PVA
        DW      USRC
UPL2:   LOAD    RD, UN
        GLO     RC
        STR     RD
        SEP     R4
        DW      LOGADD
        BR       UP9
UP8:    SEP     R4
        DW      LOGCLR
UP9:    LOAD    RD, RSTAT       ; replacing (^R)? ltwrepl.inc
        LDN     RD
        LBNZ    RCHK
UP9B:   SEP     R4              ; AUTOSAVE=
        DW      ASAVE
        SEP     R4
        DW      FIXUP
        LBR     LOOP + 3
; ASAVE: AUTOSAVE=n (ASN; 0 off): the clock's minute seen to change n times since the last write: written, if
;   changed. (The minute register as it is: only its changes count. No clock: it never changes.)
ASAVE:  LOAD    RD, ASN
        LDN     RD
        BZ       AS9
        LDI     82H
        SEP     R4
        DW      KS_RTCRD
        STR     R2
        LOAD    RD, ASLM
        LDN     RD
        XOR
        BZ       AS9
        LDN     R2
        STR     RD
        INC     RD              ; ASCN + 1
        LDN     RD
        ADI     1
        STR     RD
        STR     R2
        LOAD    RD, ASN         ; ASN reached?
        LDN     RD
        SD
        BNF      AS9
        LOAD    RD, ASCN
        LDI     0
        STR     RD
        SEP     R4
        DW      GB
        DB      V_MOD
        BZ       AS9
        SEP     R4
        DW      SAVE
AS9:    SEP     R5
ASLM:   DB      0FFH            ; the minute last seen
ASCN:   DB      0               ; its changes since the last write

; SUBRC: R7 -= RC
SUBRC:  GLO     RC
        STR     R2
        GLO     R7
        SM
        PLO     R7
        GHI     RC
        STR     R2
        GHI     R7
        SMB
        PHI     R7
        SEP     R5
; LOGN1: a record of one byte (USRC, UPOS set): D the type
LOGN1:  PHI     RA
        LOAD    RD, LTYP
        GHI     RA
        STR     RD
        INC     RD              ; (UN)
        LDI     1
        STR     RD
        LBR     LOGADD
; LOGRF: Alt-J changed the byte at R7 (after the cursor) to D: an 'R' record. R8 R9 RB RC kept.
LOGRF:  PHI     RA
        GLO     R8
        STXD
        GHI     R8
        STXD
        GLO     R9
        STXD
        GHI     R9
        STXD
        GLO     RB
        STXD
        GHI     RB
        STXD
        GLO     RC
        STXD
        GHI     RC
        STXD
        LOAD    RD, UB          ; the new byte
        GHI     RA
        STR     RD
        GHI     R7              ; the place: (R7 - GH) + the cursor's
        PHI     R9
        GLO     R7
        PLO     R9
        SEP     R4
        DW      GW
        DB      V_GH
        GLO     R7
        STR     R2
        GLO     R9
        SM
        PLO     RC
        GHI     R7
        STR     R2
        GHI     R9
        SMB
        PHI     RC
        SEP     R4
        DW      CUROFF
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
        SEP     R4
        DW      PVA
        DW      UPOS
        LOAD    R7, UB
        SEP     R4
        DW      PVA
        DW      USRC
        LOAD    RD, LGRP
        LDN     RD
        ORI     'R'
        PHI     RA
        LDI     80H
        STR     RD
        GHI     RA
        SEP     R4
        DW      LOGN1
        IRX
        LDXA
        PHI     RC
        LDXA
        PLO     RC
        LDXA
        PHI     RB
        LDXA
        PLO     RB
        LDXA
        PHI     R9
        LDXA
        PLO     R9
        LDXA
        PHI     R8
        LDX
        PLO     R8
        SEP     R5

; LOGCLR: the log empty
LOGCLR: LOAD    R7, LOGB
        SEP     R4
        DW      PVA
        DW      LTOP
        SEP     R4
        DW      PVA
        DW      UEND
        SEP     R5

; LOGADD: a record: LTYP, UPOS, UN bytes at USRC. Over 250 bytes: the log emptied instead (no undo past it).
LOGADD: LOAD    RD, UN
        LDN     RD
        LBZ     QA9
        SMI     251
        LBDF    LOGCLR
        SEP     R4              ; another part than the log's: a new log
        DW      GW
        DB      V_WOFF
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      LWOFF
        GLO     R7
        STR     R2
        GLO     RB
        XOR
        BNZ     QA1
        GHI     R7
        STR     R2
        GHI     RB
        XOR
        BZ      QA2
QA1:    GHI     RB
        PHI     R7
        GLO     RB
        PLO     R7
        SEP     R4
        DW      PVA
        DW      LWOFF
        SEP     R4
        DW      LOGCLR
QA2:    SEP     R4              ; a new step: no redo past it
        DW      GVA
        DW      LTOP
        SEP     R4
        DW      PVA
        DW      UEND
        LOAD    RD, LTYP        ; typing on: into the last 'I' (a step of its own), right after it?
        LDN     RD
        XRI     'I'
        LBNZ    QA5
        GLO     R7
        XRI     LOW(LOGB)
        BNZ      QA3
        GHI     R7
        XRI     HIGH(LOGB)
        LBZ     QA5
QA3:    DEC     R7              ; R7 at its last n
        LDN     R7
        PLO     RC              ; RC.0 = its n
        ADI     4               ; RA = its start
        STR     R2
        GLO     R7
        SM
        PLO     RA
        GHI     R7
        SMBI    0
        PHI     RA
        LDN     RA
        XRI     'I'
        LBNZ    QA5
        INC     RA              ; RB = its place + n: the place now?
        LDA     RA
        PHI     RB
        LDN     RA
        PLO     RB
        GLO     RC
        STR     R2
        GLO     RB
        ADD
        PLO     RB
        GHI     RB
        ADCI    0
        PHI     RB
        LOAD    RD, UPOS
        LDA     RD
        STR     R2
        GHI     RB
        XOR
        LBNZ    QA5
        LDN     RD
        STR     R2
        GLO     RB
        XOR
        LBNZ    QA5
        LOAD    RD, UN          ; n + this, 250 at most
        LDN     RD
        STR     R2
        GLO     RC
        ADD
        LBDF    QA5
        SMI     251
        LBDF    QA5
        DEC     R7              ; a word at a time: its last a space or line end, this not - a new record
        LDN     R7
        INC     R7
        XRI     ' '
        BZ      QA3S
        XRI     ' ' XOR 0AH
        BNZ     QA4
QA3S:   LOAD    RD, USRC
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LDN     R9
        XRI     ' '
        BZ       QA4
        XRI     ' ' XOR 0AH
        LBNZ    QA5
QA4:    LOAD    RD, UN          ; room: R8 = the new end (R7 + n + 1), at most LOGE
        LDN     RD
        STR     R2
        GLO     R7
        ADD
        PLO     R8
        GHI     R7
        ADCI    0
        PHI     R8
        INC     R8
        GHI     R8
        SMI     HIGH(LOGE)
        BNF     QA4A
        LBNZ    QA5
        GLO     R8
        LBNZ    QA5
QA4A:   LOAD    RD, USRC        ; the bytes over its last n
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LOAD    RD, UN
        LDN     RD
        PLO     RB
QA4B:   LDA     R9
        STR     R7
        INC     R7
        DEC     RB
        GLO     RB
        BNZ     QA4B
        LOAD    RD, UN          ; its n, at both ends
        LDN     RD
        STR     R2
        GLO     RC
        ADD
        STR     R7
        INC     RA
        STR     RA
        INC     R7
        SEP     R4
        DW      PVA
        DW      LTOP
        SEP     R4
        DW      PVA
        DW      UEND
        SEP     R5
QA5:    SEP     R4              ; a new record: room for n + 5 (the oldest go)
        DW      GVA
        DW      LTOP
        LOAD    RD, UN
        LDN     RD
        ADI     5
        STR     R2
        GLO     R7
        ADD
        PLO     R8
        GHI     R7
        ADCI    0
        PHI     R8
        GHI     R8
        SMI     HIGH(LOGE)
        BNF     QA7
        BNZ     QA6
        GLO     R8
        BZ      QA7
QA6:    SEP     R4
        DW      LDROP
        BR      QA5
QA7:    LOAD    RD, LTYP
        LDN     RD
        STR     R7
        INC     R7
        LOAD    RD, UPOS
        LDA     RD
        STR     R7
        INC     R7
        LDN     RD
        STR     R7
        INC     R7
        LOAD    RD, UN
        LDN     RD
        STR     R7
        INC     R7
        PLO     RB
        LOAD    RD, USRC
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
QA7B:   LDA     R9
        STR     R7
        INC     R7
        DEC     RB
        GLO     RB
        BNZ     QA7B
        LOAD    RD, UN
        LDN     RD
        STR     R7
        INC     R7
        SEP     R4
        DW      PVA
        DW      LTOP
        SEP     R4
        DW      PVA
        DW      UEND
QA9:    SEP     R5
; LDROP: the oldest record out (the rest moved down)
LDROP:  LOAD    RA, LOGB + 3
        LDN     RA
        ADI     5 + LOW(LOGB)
        PLO     RA
        LDI     HIGH(LOGB)
        ADCI    0
        PHI     RA
        LOAD    R8, LOGB
        SEP     R4
        DW      GVA
        DW      LTOP
QD1:    GLO     RA
        STR     R2
        GLO     R7
        XOR
        BNZ     QD2
        GHI     RA
        STR     R2
        GHI     R7
        XOR
        BZ       QD3
QD2:    LDA     RA
        STR     R8
        INC     R8
        BR      QD1
QD3:    GHI     R8
        PHI     R7
        GLO     R8
        PLO     R7
        SEP     R4
        DW      PVA
        DW      LTOP
        SEP     R4
        DW      PVA
        DW      UEND
        SEP     R5

; ---- ^Z / Alt-Z: undo, redo (LTWRITER.OV5: ltwov5.asm)
UNDO:   LDI     50H     
        LBR     OVRUNL
REDO:   LDI     51H     
        LBR     OVRUNL

; DELN: UN bytes deleted at UPOS (the cursor taken there)
DELN:   SEP     R4
        DW      GVA
        DW      UPOS
        SEP     R4
        DW      MOVETO
        SEP     R4
        DW      GW
        DB      V_GH
        LOAD    RD, UN
        LDN     RD
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        SMI     HIGH(TEND)      ; (never past the part's end)
        BNF     QL1
        LOAD    R7, TEND
QL1:    SEP     R4
        DW      PW
        DB      V_GH
        SEP     R5
; INSN: UN bytes from USRC put in at UPOS (the cursor after them). No room: a message, nothing put in.
INSN:   SEP     R4
        DW      GVA
        DW      UPOS
        SEP     R4
        DW      MOVETO
        SEP     R4
        DW      GW8
        DB      V_GL
        SEP     R4
        DW      GW
        DB      V_GH
        GLO     R8              ; R7 = GH - GL: room for UN?
        STR     R2
        GLO     R7
        SM
        PLO     R7
        GHI     R8
        STR     R2
        GHI     R7
        SMB
        LBNZ    IN1
        LOAD    RD, UN
        LDN     RD
        STR     R2
        GLO     R7
        SM
        BNF     INF
IN1:    SEP     R4
        DW      GWB
        DB      V_CLN
        LOAD    RD, USRC
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LOAD    RD, UN
        LDN     RD
        PLO     RC
IN2:    LDA     R9
        STR     R8
        INC     R8
        XRI     0AH
        BNZ     IN3
        INC     RB
IN3:    DEC     RC
        GLO     RC
        BNZ      IN2
        SEP     R4
        DW      PW8
        DB      V_GL
        SEP     R4
        DW      PWB
        DB      V_CLN
        SEP     R5
INF:    SEP     R4
        DW      MSGI
        DB      'No room to undo',0
        SEP     R5
