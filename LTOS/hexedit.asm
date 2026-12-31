; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; hexedit.asm - HEXEDIT.PRG: HEXEDIT name - a file's bytes on the whole screen, to look at and change one by one.
;   Each row: the offset (hex), 16 bytes in hex, the same as characters (. for one that does not print).
;     Arrows     a byte left / right, a row up / down       PgUp PgDn  20 rows       ^T  the top; again: the end (Home End)
;     0-9 A-F    the byte at the cursor typed in hex (its high digit, then its low one)
;     Tab        to the characters' side and back: there a key typed is the byte
;     ^G         go to an offset (hex)      ^S  save      ^K  all the keys      ^Q  quit (asks first if it was changed)
;   The status line: the byte's offset and its value in hex, decimal and binary. Bytes are changed, never put in
;   or taken out, so the file keeps its size. Up to 12,288 bytes ($3C00-$6BFF); the key ring $7A00, the variables
;   $7B00. verify_hexedit.py runs it on the simulated Elf2K.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

BUF     EQU     3C00H           ; the file
BUFMAX  EQU     3000H           ; 12,288 bytes at most
NROW    EQU     20              ; data rows on the screen (rows 3-22)
KUP     EQU     80H             ; RKEY's codes
KDN     EQU     81H
KRT     EQU     82H
KLT     EQU     83H
KPGUP   EQU     84H
KPGDN   EQU     85H
KHOME   EQU     86H
KEND    EQU     87H
RING    EQU     7A00H
VARS    EQU     7B00H           ; 0 at the start:
NAMEB   EQU     7B00H           ;  the name as typed (64)
FN11    EQU     7B40H           ;  K_PARSE's 11 bytes
RHEAD   EQU     7B50H           ;  (RHEAD, RTAIL in this order)
RTAIL   EQU     7B51H
SIZE    EQU     7B52H           ;  the file's bytes (2)
CUR     EQU     7B54H           ;  the cursor's offset (2)
TOP     EQU     7B56H           ;  the top row's offset (2)
NIB     EQU     7B58H           ;  0: the high digit next, 1: the low one
SIDE    EQU     7B59H           ;  0: the hex side, 1: the characters
CHG     EQU     7B5AH           ;  1: changed since loaded or saved
DIRTY   EQU     7B5BH           ;  1: the rows drawn again
MSG     EQU     7B5CH           ;  (2) a message for the status line, 0: none
INL     EQU     7B60H           ;  ^G's offset typed (8)
VEND    EQU     7B70H

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, VARS
        LDI     VEND - VARS
        PLO     RC
ZV:     LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     ZV
        SEP     R4              ; the name, kept (^S parses it again)
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        LOAD    RD, NAMEB
        LDI     63
        PLO     RC
NM1:    LDN     RF
        BZ      NM2
        XRI     ' '
        BZ      NM2
        LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBZ     USE
        BR      NM1
NM2:    SEP     R4              ; found?
        DW      PARSEN
        BDF     NOF
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        BDF     NOF
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        BNZ     NOF
        LOAD    RD, KS_DSIZE    ; (high first) 12,288 bytes at most
        LDA     RD
        BNZ     BIG
        LDA     RD
        BNZ     BIG
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
        GHI     R7
        SMI     HIGH(BUFMAX)
        BNF     LD1
        BNZ     BIG
        GLO     R7
        BNZ     BIG
LD1:    GHI     R7              ; empty: nothing to change
        BNZ     LD2
        GLO     R7
        BZ      EMP
LD2:    LOAD    RD, SIZE
        GHI     R7
        STR     RD
        INC     RD
        GLO     R7
        STR     RD
        LOAD    RD, KS_LDDST
        LDI     HIGH(BUF)
        STR     RD
        INC     RD
        LDI     LOW(BUF)
        STR     RD
        LOAD    RD, KS_LDSKIP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_LOADF
        LBDF    RDF
        LOAD    RD, DIRTY
        LDI     1
        STR     RD
        SEP     R4
        DW      TPIN
        DB      1BH,'[2J',0
        LBR     LOOP
EMP:    SEP     R4
        DW      K_PIN
        DB      'The file is empty: ',0
        LBR     PNAME
NOF:    SEP     R4
        DW      K_PIN
        DB      'There is no file ',0
        LBR     PNAME
BIG:    SEP     R4
        DW      K_PIN
        DB      'Too big for HEXEDIT (12,288 bytes at most): ',0
        BR      PNAME
RDF:    SEP     R4
        DW      K_PIN
        DB      'It could not be read: ',0
PNAME:  LOAD    RF, NAMEB
PNM0:   LDA     RF
        BZ      PNM1
        SEP     R4
        DW      F_TYPE
        BR      PNM0
PNM1:   SEP     R4
        DW      K_PCRLF
        BR      ST1
USE:    SEP     R4
        DW      K_PIN
        DB      'HEXEDIT name - its bytes in hex, to change one by one',0DH,0AH,0
ST1:    LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
; PARSEN: NAMEB -> FN11, the folder set (K_PARSE). DF = 1: not a name.
PARSEN: LOAD    RF, NAMEB
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        SEP     R5

; ==== the screen loop
LOOP:   SEP     R4              ; the cursor's row on the screen (TOP moved if it is not)
        DW      SHOWC
        LOAD    RD, DIRTY
        LDN     RD
        BZ      LP1
        SEP     R4
        DW      DRAW
LP1:    SEP     R4
        DW      STATUS
        SEP     R4
        DW      PLACE
        SEP     R4
        DW      RKEY
        PLO     RC
        LOAD    RD, MSG
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    R8, KEYT
LK1:    LDA     R8
        LBZ     LK3
        STR     R2
        GLO     RC
        XOR
        LBZ     LK2
        INC     R8
        INC     R8
        LBR     LK1
LK2:    LDA     R8
        PHI     RA
        LDN     R8
        PLO     RA
        LOAD    R8, LKJ + 1
        GHI     RA
        STR     R8
        INC     R8
        GLO     RA
        STR     R8
LKJ:    LBR     LOOP            ; (patched: stays an LBR)
LK3:    LOAD    RD, SIDE        ; not a key of the table: a byte typed
        LDN     RD
        LBNZ    TYPEC
        GLO     RC              ; the hex side: a hex digit?
        SEP     R4
        DW      HEXV
        LBDF    LOOP
        LBR     TYPEH
KEYT:   DB      11H             ; ^Q
        DW      QUIT
        DB      0BH             ; ^K
        DW      KEYS
        DB      KRT
        DW      RIGHT
        DB      KLT
        DW      LEFT
        DB      KUP
        DW      UP
        DB      KDN
        DW      DOWN
        DB      KPGUP
        DW      PGUP
        DB      KPGDN
        DW      PGDN
        DB      KHOME
        DW      HTOP
        DB      14H
        DW      HTOP
        DB      KEND
        DW      HEND
        DB      09H
        DW      TABK
        DB      07H
        DW      GOTO
        DB      13H
        DW      SAVE
        DB      0CH
        DW      REDRAW
        DB      0

; ---- moving: each keeps CUR within the file (NIB back to the high digit)
RIGHT:  LOAD    R7, 1
        BR      MOVE
LEFT:   LOAD    R7, 0FFFFH
        BR      MOVE
DOWN:   LOAD    R7, 16
        BR      MOVE
UP:     LOAD    R7, 0FFF0H
MOVE:   SEP     R4
        DW      TRYMV
        LBR     LOOP
PGDN:   LOAD    R7, 16 * NROW   ; (past the end: the last byte)
        SEP     R4
        DW      TRYMV
        BDF     HEND
        LBR     LOOP
PGUP:   LOAD    R7, 10000H - 16 * NROW ; (before the start: the first)
        SEP     R4
        DW      TRYMV
        BDF     HTOP
        LBR     LOOP
; TRYMV: CUR + R7 (a signed step), if that is still in the file (DF = 0); else nothing (DF = 1)
TRYMV:  LOAD    RD, NIB
        LDI     0
        STR     RD
        LOAD    RD, CUR + 1
        LDN     RD
        STR     R2
        GLO     R7
        ADD
        PLO     R8
        DEC     RD
        LDN     RD
        STR     R2
        GHI     R7
        ADC
        PHI     R8              ; R8 = the new place; DF = the carry
        GHI     R7              ; a step back that went below 0: no
        ANI     80H
        BZ      MV1
        BNF     MVNO
        BR      MV2
MV1:    BDF     MVNO            ; a step on past $FFFF: no
MV2:    SEP     R4              ; past the last byte: no
        DW      INFILE
        BDF     MVNO
        LOAD    RD, CUR
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        ADI     0               ; DF = 0
        SEP     R5
MVNO:   SMI     0               ; DF = 1
        SEP     R5
SETCUR: LOAD    RD, CUR
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        LBR     LOOP
HTOP:   LOAD    R8, CUR         ; at the start already: the end (^T ^T)
        LDA     R8
        BNZ     HTOP1
        LDN     R8
        BZ      HEND
HTOP1:  LOAD    R8, 0
        LBR     MV0
HEND:   LOAD    RD, SIZE        ; the last byte
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        DEC     R8
MV0:    LOAD    RD, NIB
        LDI     0
        STR     RD
        SEP     R4
        DW      INFILE
        LBDF    LOOP
        LBR     SETCUR
TABK:   LOAD    RD, SIDE
        LDN     RD
        XRI     1
        STR     RD
        LOAD    RD, NIB
        LDI     0
        STR     RD
        LBR     LOOP
REDRAW: LOAD    RD, DIRTY
        LDI     1
        STR     RD
        LBR     LOOP
; INFILE: DF = 1 if R8 is not below SIZE
; ---- ^K: every key; then the screen again
KEYS:   SEP     R4
        DW      TPIN
        DB      1BH,'[2J',1BH,'[H HEXEDIT - every key (^S is Ctrl and S)',0DH,0AH,0DH,0AH
        DB      ' Arrows PgUp PgDn  move',0DH,0AH
        DB      ' ^T  the top; again: the end',0DH,0AH
        DB      ' ^G  go to an offset, in hex',0DH,0AH
        DB      ' 0-F type over a byte',0DH,0AH
        DB      ' Tab the text side; the hex side',0DH,0AH
        DB      ' ^S  save',0DH,0AH
        DB      ' ^Q  leave',0DH,0AH
        DB      ' ^L  draw it again',0DH,0AH,0DH,0AH
        DB      ' Any key: back.',0
        SEP     R4
        DW      GETK
        SEP     R4
        DW      TPIN
        DB      1BH,'[2J',0
        LBR     REDRAW
INFILE: LOAD    RD, SIZE + 1
        LDN     RD
        STR     R2
        GLO     R8
        SM
        DEC     RD
        LDN     RD
        STR     R2
        GHI     R8
        SMB                     ; R8 - SIZE: no borrow (DF = 1) if R8 >= SIZE
        SEP     R5

; ---- a byte typed: TYPEH a hex digit (D), TYPEC a character (RC.0)
TYPEH:  PLO     RC
        SEP     R4
        DW      BYTEP           ; R9 -> the byte
        LOAD    RD, NIB
        LDN     RD
        BNZ     TH2
        GLO     RC              ; the high digit
        SHL
        SHL
        SHL
        SHL
        STR     R2
        LDN     R9
        ANI     0FH
        OR
        STR     R9
        LOAD    RD, NIB
        LDI     1
        STR     RD
        BR      TH3
TH2:    GLO     RC              ; the low digit, then the next byte
        STR     R2
        LDN     R9
        ANI     0F0H
        OR
        STR     R9
        LOAD    RD, NIB
        LDI     0
        STR     RD
        SEP     R4
        DW      CHANGED
        LBR     RIGHT
TH3:    SEP     R4
        DW      CHANGED
        LBR     LOOP
TYPEC:  GLO     RC              ; the characters' side: a key that prints is the byte
        SMI     ' '
        LBNF    LOOP
        GLO     RC
        SMI     7FH
        LBDF    LOOP
        SEP     R4
        DW      BYTEP
        GLO     RC
        STR     R9
        SEP     R4
        DW      CHANGED
        LBR     RIGHT
; CHANGED: CHG = 1; the byte at the cursor drawn again (both sides)
CHANGED: LOAD   RD, CHG
        LDI     1
        STR     RD
        SEP     R4
        DW      GCUR
        LBR     BYTEOUT
; BYTEP: R9 -> the byte at the cursor (BUF + CUR)
BYTEP:  SEP     R4
        DW      GCUR
        GLO     R8
        ADI     LOW(BUF)
        PLO     R9
        GHI     R8
        ADCI    HIGH(BUF)
        PHI     R9
        SEP     R5
GCUR:   LOAD    RD, CUR         ; R8 = CUR
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        SEP     R5
; HEXV: D a hex digit (0-9 A-F a-f) -> its value, DF = 0; not one: DF = 1
HEXV:   PLO     RE
        SMI     '0'
        BNF     HV9
        SMI     10
        BNF     HV1
        GLO     RE
        ORI     20H
        SMI     'a'
        BNF     HV9
        SMI     6
        BDF     HV9
        ADI     6 + 10
        ADI     0
        SEP     R5
HV1:    GLO     RE              ; 0-9
        SMI     '0'
        ADI     0               ; DF = 0
        SEP     R5
HV9:    SMI     0
        SEP     R5

; ---- ^G: an offset in hex
GOTO:   SEP     R4
        DW      TPIN
        DB      1BH,'[23;1H',1BH,'[7m Go to (hex): ',1BH,'[0m ',1BH,'[K',0
        LOAD    R8, INL
        LDI     0
        PLO     R9
GO1:    SEP     R4
        DW      GETK
        PLO     RC
        XRI     0DH
        BZ      GO5
        GLO     RC
        XRI     1BH
        LBZ     LOOP
        GLO     RC
        XRI     08H
        BZ      GO2
        GLO     RC
        XRI     7FH
        BNZ     GO3
GO2:    GLO     R9
        BZ      GO1
        DEC     R9
        DEC     R8
        SEP     R4
        DW      TPIN
        DB      08H,' ',08H,0
        BR      GO1
GO3:    GLO     RC              ; a hex digit: 4 at most
        SEP     R4
        DW      HEXV
        BDF     GO1
        GLO     R9
        XRI     4
        BZ      GO1
        GLO     RC
        STR     R8
        INC     R8
        INC     R9
        GLO     RC
        SEP     R4
        DW      TXB
        BR      GO1
GO5:    GLO     R9
        LBZ     LOOP
        LOAD    RA, INL         ; R8 = the number
        LOAD    R8, 0
GO6:    LDA     RA
        SEP     R4
        DW      HEXV
        STR     R2
        LDI     4
        PLO     RB
GO7:    GLO     R8
        SHL
        PLO     R8
        GHI     R8
        SHLC
        PHI     R8
        DEC     RB
        GLO     RB
        BNZ     GO7
        GLO     R8
        OR
        PLO     R8
        DEC     R9
        GLO     R9
        BNZ     GO6
        LBR     MV0

; ---- ^S: saved (K_SAVER, in the file's own folder)
SAVE:   SEP     R4
        DW      PARSEN
        BDF     SV8
        LOAD    RD, SIZE
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RA, BUF
        LOAD    RD, FN11
        SEP     R4
        DW      K_SAVER
        BDF     SV8
        LOAD    RD, CHG
        LDI     0
        STR     RD
        LOAD    R7, SVOK
        BR      SV9
SV8:    LOAD    R7, SVBAD
SV9:    LOAD    RD, MSG
        GHI     R7
        STR     RD
        INC     RD
        GLO     R7
        STR     RD
        LBR     LOOP
SVOK:   DB      'Saved.',0
SVBAD:  DB      'Not saved: the card is full, or the file is protected.',0

; ---- ^Q: quit (changed: save first? Y saves, N leaves it as it was, Esc goes back)
QUIT:   LOAD    RD, CHG
        LDN     RD
        LBZ     QU9
        SEP     R4
        DW      TPIN
        DB      1BH,'[23;1H',1BH,'[7m Save the changes? Y N (Esc: back) ',1BH,'[0m ',1BH,'[K',0
QU1:    SEP     R4
        DW      GETK
        ORI     20H
        PLO     RC
        XRI     'n'
        BZ      QU9
        GLO     RC
        XRI     1BH OR 20H
        LBZ     LOOP
        GLO     RC
        XRI     'y'
        BNZ     QU1
        SEP     R4
        DW      PARSEN
        BDF     QU8
        LOAD    RD, SIZE
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RA, BUF
        LOAD    RD, FN11
        SEP     R4
        DW      K_SAVER
        BNF     QU9
QU8:    LOAD    R7, SVBAD
        LBR     SV9
QU9:    SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[H',0
        SEP     R5

; ==== drawing
; SHOWC: TOP moved (DIRTY = 1) so the cursor's row is on the screen
SHOWC:  SEP     R4
        DW      GCUR
        GLO     R8              ; R8 = its row's offset
        ANI     0F0H
        PLO     R8
        LOAD    RD, TOP + 1     ; above TOP: TOP = it
        LDN     RD
        STR     R2
        GLO     R8
        SM
        DEC     RD
        LDN     RD
        STR     R2
        GHI     R8
        SMB
        BNF     SC5
        GLO     R8              ; TOP + 20 rows or past: TOP = it - 19 rows
        SMI     LOW(16 * (NROW - 1))
        PLO     R9
        GHI     R8
        SMBI    HIGH(16 * (NROW - 1))
        PHI     R9              ; R9 = the lowest TOP that shows it (DF = 0: below 0, so TOP 0 shows it)
        BNF     SC9
        LOAD    RD, TOP + 1     ; TOP < R9: TOP = R9
        LDN     RD
        STR     R2
        GLO     R9
        SM
        DEC     RD
        LDN     RD
        STR     R2
        GHI     R9
        SMB
        BNF     SC9
        BZ      SC4
        BR      SC6
SC4:    GLO     R9
        STR     R2
        LOAD    RD, TOP + 1
        LDN     RD
        XOR
        BZ      SC9
SC6:    GHI     R9
        PHI     R8
        GLO     R9
        PLO     R8
SC5:    LOAD    RD, TOP
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        LOAD    RD, DIRTY
        LDI     1
        STR     RD
SC9:    SEP     R5
; DRAW: the title and the 20 rows from TOP (a key that comes stops it: DIRTY stays 1)
DRAW:   SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[H',1BH,'[7m HEXEDIT ',0
        LOAD    R8, NAMEB
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      TPIN
        DB      '  ',0
        LOAD    RD, SIZE
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
        SEP     R4
        DW      PNUM
        SEP     R4
        DW      TPIN
        DB      ' bytes ',1BH,'[0m',1BH,'[K',0DH,0AH,1BH,'[K',0
        LOAD    RD, TOP
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
        LDI     NROW
        PLO     R9
DW1:    SEP     R4              ; row R7 (its offset)
        DW      ROWOUT
        SEP     R4
        DW      KWAIT
        BDF     DW9
        GLO     R7
        ADI     16
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        DEC     R9
        GLO     R9
        BNZ     DW1
        SEP     R4
        DW      TPIN
        DB      1BH,'[24;1H',1BH,'[7m Type over  Tab: the text side  ^G go to  ^S save  ^K keys  ^Q quit ',1BH,'[0m',0
        LOAD    RD, DIRTY
        LDI     0
        STR     RD
DW9:    SEP     R5
; ROWOUT: the row at offset R7: "oooo: hh hh .. hh  cccc..", the line cleared (past the end: blank). R7 R9 kept.
ROWOUT: GLO     R9
        STXD
        SEP     R4              ; its screen row: 3 + (R7 - TOP) / 16
        DW      ROWAT
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
        SEP     R4
        DW      INFILE
        LBDF    RO8
        GHI     R7
        SEP     R4
        DW      HEX2
        GLO     R7
        SEP     R4
        DW      HEX2
        SEP     R4
        DW      TPIN
        DB      ': ',0
        LDI     0               ; the hex side
        PLO     R9
RO1:    SEP     R4
        DW      BYTEN           ; DF = 1: past the end
        BDF     RO2
        SEP     R4
        DW      HEX2
        LDI     ' '
        SEP     R4
        DW      TXB
        LBR     RO3
RO2:    SEP     R4
        DW      TPIN
        DB      '   ',0
RO3:    INC     R9
        GLO     R9
        XRI     16
        LBNZ    RO1
        LDI     ' '
        SEP     R4
        DW      TXB
        LDI     0               ; the characters
        PLO     R9
RO4:    SEP     R4
        DW      BYTEN
        BDF     RO8
        SEP     R4
        DW      PCHR
        INC     R9
        GLO     R9
        XRI     16
        BNZ     RO4
RO8:    SEP     R4
        DW      TPIN
        DB      1BH,'[K',0
        IRX
        LDX
        PLO     R9
        SEP     R5
; BYTEN: the byte at R7 + R9.0 -> D; DF = 1: past the file's end
BYTEN:  GLO     R9
        STR     R2
        GLO     R7
        ADD
        PLO     R8
        GHI     R7
        ADCI    0
        PHI     R8
        SEP     R4
        DW      INFILE
        BDF     BN9
        GLO     R8
        ADI     LOW(BUF)
        PLO     RA
        GHI     R8
        ADCI    HIGH(BUF)
        PHI     RA
        LDN     RA
        ADI     0               ; DF = 0
BN9:    SEP     R5
; PCHR: D as a character ('.' for one that does not print)
PCHR:   PLO     RE
        SMI     ' '
        BNF     PC1
        GLO     RE
        SMI     7FH
        BDF     PC1
        GLO     RE
        LBR     TXB
PC1:    LDI     '.'
        LBR     TXB
; ROWAT: the terminal's cursor to the start of R7's row
ROWAT:  LOAD    RD, TOP + 1
        LDN     RD
        STR     R2
        GLO     R7
        SM
        PLO     R8
        DEC     RD
        LDN     RD
        STR     R2
        GHI     R7
        SMB
        PHI     R8              ; R8 = R7 - TOP (320 at most)
        LDI     4
        PLO     RE
RA1:    GHI     R8
        SHR
        PHI     R8
        GLO     R8
        SHRC
        PLO     R8
        DEC     RE
        GLO     RE
        BNZ     RA1
        GLO     R8
        ADI     3
        PLO     R8
        LDI     1
        BR      CUPOS
; CUPOS: the cursor to row R8.0, column D (ESC [ r ; c H). R7 RB kept.
CUPOS:  PHI     R8
        GLO     R7
        STXD
        GHI     R7
        STXD
        GLO     RB
        STXD
        GHI     RB
        STXD
        SEP     R4
        DW      TPIN
        DB      1BH,'[',0
        GLO     R8
        SEP     R4
        DW      PNUM8
        LDI     ';'
        SEP     R4
        DW      TXB
        GHI     R8
        SEP     R4
        DW      PNUM8
        LDI     'H'
        SEP     R4
        DW      TXB
        IRX
        LDXA
        PHI     RB
        LDXA
        PLO     RB
        LDXA
        PHI     R7
        LDX
        PLO     R7
        SEP     R5
; BYTEOUT: the byte at offset R8 drawn again on both sides (if it is on the screen)
BYTEOUT: GLO    R8
        STXD
        GHI     R8
        STXD
        GLO     R8              ; R7 = its row's offset
        ANI     0F0H
        PLO     R7
        GHI     R8
        PHI     R7
        SEP     R4
        DW      ROWAT           ; R8.0 = its screen row
        IRX
        LDXA
        PHI     R9
        LDX
        PLO     R9              ; R9 = the offset again
        GLO     R9
        ANI     0FH
        PLO     RB              ; RB.0 = its column in the row
        SHL                     ; hex: column 7 + 3 x
        STR     R2
        GLO     RB
        ADD
        ADI     7
        PHI     RB
        GHI     RB
        SEP     R4
        DW      CUPOS
        SEP     R4
        DW      BYTE9
        SEP     R4
        DW      HEX2
        GLO     RB              ; the character: column 56 + x
        ADI     56
        SEP     R4
        DW      CUPOS
        SEP     R4
        DW      BYTE9
        BR      PCHR
BYTE9:  GLO     R9              ; D = the byte at offset R9
        ADI     LOW(BUF)
        PLO     RA
        GHI     R9
        ADCI    HIGH(BUF)
        PHI     RA
        LDN     RA
        SEP     R5
; STATUS: row 23 - the offset, the byte in hex, decimal, binary; a message
STATUS: SEP     R4
        DW      TPIN
        DB      1BH,'[23;1H Offset ',0
        SEP     R4
        DW      GCUR
        GHI     R8
        SEP     R4
        DW      HEX2
        GLO     R8
        SEP     R4
        DW      HEX2
        SEP     R4
        DW      TPIN
        DB      ' (',0
        GHI     R8
        PHI     R7
        GLO     R8
        PLO     R7
        SEP     R4
        DW      PNUM
        SEP     R4
        DW      TPIN
        DB      ')  byte ',0
        SEP     R4
        DW      BYTEP
        LDN     R9
        SEP     R4
        DW      HEX2
        SEP     R4
        DW      TPIN
        DB      ' = ',0
        LDN     R9              ; (R9 kept by PNUM, RB not)
        SEP     R4
        DW      PNUM8
        SEP     R4
        DW      TPIN
        DB      ' = ',0
        LDN     R9
        PLO     RB
        LDI     8
        PLO     RC
ST2:    GLO     RB
        SHL
        PLO     RB
        LDI     '0'
        ADCI    0
        SEP     R4
        DW      TXB
        DEC     RC
        GLO     RC
        BNZ     ST2
        LOAD    RD, CHG
        LDN     RD
        BZ      ST3
        SEP     R4
        DW      TPIN
        DB      '  (changed)',0
ST3:    LOAD    RD, MSG         ; a message
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        GHI     R8
        BZ      ST4
        SEP     R4
        DW      TPIN
        DB      '  ',1BH,'[1m',0
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',0
ST4:    SEP     R4
        DW      TPIN
        DB      1BH,'[K',0
        SEP     R5
; PLACE: the terminal's cursor on the byte (its hex digit, or its character)
PLACE:  SEP     R4
        DW      GCUR
        GLO     R8
        ANI     0F0H
        PLO     R7
        GHI     R8
        PHI     R7
        GLO     R8
        ANI     0FH
        PLO     RB
        SEP     R4
        DW      ROWAT
        LOAD    RD, SIDE
        LDN     RD
        BZ      PL1
        GLO     RB
        ADI     56
        LBR     CUPOS
PL1:    GLO     RB
        SHL
        STR     R2
        GLO     RB
        ADD
        ADI     7
        STR     R2
        LOAD    RD, NIB
        LDN     RD
        ADD
        LBR     CUPOS
; HEX2: D in two hex digits
HEX2:   PLO     RE
        STXD
        SHR
        SHR
        SHR
        SHR
        SEP     R4
        DW      HEX1
        IRX
        LDX
        ANI     0FH
HEX1:   SMI     10
        BNF     HX1
        ADI     'A' - '0' - 10
HX1:    ADI     '0' + 10
        LBR     TXB

        INCL    "ttyio.inc"
PEND:
        END
