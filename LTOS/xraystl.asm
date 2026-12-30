; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; xraystl.asm - XRAYSTL.PRG: XRAY -m STELLAR [1-9 | NAME.STL | NAME.LSN] - a STELLAR program run in slow motion: its registers,
;   accumulators, Test flag, calls, memory and screen, what each instruction touches in colour, and each one said in words.
;   XRAY.PRG starts it (its -m). PLANS/XRAY-machines.md has the design.
;
; This STELLAR is a model: 67 of the most used opcodes, with 3 KB of memory of its own ($0000-$0BFF, at SBOX), so nothing a
; program does can harm LTOS or the card. It does what the firmware does, not what the documents say: verify_xraystl.py runs
; every opcode on both, hundreds of times. One it does not have, or an address past the 3 KB, stops the program with a message.
;
;   RA.1 = the page of VARS, always: LDI Vxx / PLO RA / LDN RA reads a variable. The first 64 bytes of VARS are the machine;
;   the next 64 are what they were before this step. B goes one instruction back: PREV has the machine before the last one that
;   was done (OLD0 is also written by one that fails, or waits for a key), UBUF the memory it wrote over.
;   STEP does one instruction: DECODE, then the opcode's own routine (Hxxx, reached by LBR, ends with SEP R5 as STEP's end).
;   TRAP, from any depth in STEP: D = the error; the machine is put back as it was before the step.
;   OPT is the opcodes' table: number, how the operands go (KT), routine, name; WORDS has their words. Words and operands are texts with
;   codes 1-15 in them (TMPL). Output by TXB (ttykey.inc: keys are kept meanwhile): it uses RD RF only.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
SBOX    EQU     6000H
SBHI    EQU     60H
SBE     EQU     0CH             ; its size's high byte
LBUF    EQU     SBOX + 800H     ; a lesson's text, while it is put in (its bytes go below here)
LBMAX   EQU     1020
; LTOS's file buffers (DATBUF, OBUF: $7200-$75FF): no file is read or written while a program runs here
PREV    EQU     7200H           ; the machine before the last step
PSTK    EQU     7280H           ; the program's stack: 64 x 2
UBUF    EQU     7300H           ; the bytes the last step wrote over
UBH     EQU     3               ; its size's high byte
VARS    EQU     7700H
LAB     EQU     7800H           ; the labels: 256 x 2, FFFF none
RING    EQU     7A00H           ; the keys (ttykey.inc)
OUTB    EQU     7A80H           ; what the program printed: 4 lines of 20, and a 0 after each
; ---- the machine (64 bytes)
SACC    EQU     20H
SMA     EQU     22H             ; 4 bytes
SREM    EQU     26H
SDA     EQU     28H             ; 4
STF     EQU     2CH
SCF     EQU     2DH
SPC     EQU     2EH
SCSN    EQU     30H             ; how many CALLs deep
SHALT   EQU     31H             ; 1: ended, 2: waits for a key
SWN     EQU     32H             ; bytes written to memory by the last step (64 at most: to show),
SWA     EQU     33H             ;  where,
VBN     EQU     35H             ;  and how many really (2 bytes): UBUF has them, if it is less than UBH pages
SCV     EQU     37H             ; what a CALL wrote over in CS
SOX     EQU     39H             ; the place in OUTB
SCNT    EQU     3AH             ; the steps done
SSP     EQU     3CH             ; the program's stack: how many bytes are on it,
STOS    EQU     3DH             ;  and the 2 on its top
OLD0    EQU     40H             ; all that, before the last step
; ---- the instruction
VOP     EQU     80H
VB1     EQU     81H
VB2     EQU     82H
VB3     EQU     83H
VKIND   EQU     84H
VX      EQU     85H
VY      EQU     86H
VZ      EQU     87H
VLEN    EQU     88H
VRN     EQU     89H             ; the bytes it read from memory,
VRA     EQU     8AH             ;  and where
VERR    EQU     8CH
VENT    EQU     8DH             ; its record in OPT (0: none)
; ---- the screen
VSPD    EQU     8FH
VRUN    EQU     90H
VMB     EQU     91H             ; the memory window's address
VFULL   EQU     93H             ; 1: draw all
VHN     EQU     94H             ; 1: PREV is there
VLES    EQU     96H             ; the lesson; 0: a file
VAT     EQU     97H             ; the colour in force
VSTK    EQU     98H
VR6     EQU     9AH
VPR     EQU     9CH             ; the memory cells coloured last time: VRN VRA, SWN SWA
VRH     EQU     0A2H            ; the ring's
VRT     EQU     0A3H
VI      EQU     0A4H            ; loop counters
VJ      EQU     0A5H
VGP     EQU     0A6H            ; GETC: the next byte, how many are left
VGL     EQU     0A8H
VQUI    EQU     0AAH            ; 1: LESSON only puts the bytes in memory
VTA     EQU     0ABH            ; LESSON's address
VTP     EQU     0ADH            ;  and place in the text
VLSN    EQU     0AFH            ; 1: the file is a lesson
VFLG    EQU     0B0H            ; the fields shown in colour (23)
VLT     EQU     0C8H            ; the listing's 8 addresses
VLC     EQU     0D8H            ;  the row shown as the present one
CS      EQU     0E0H            ; where each CALL goes back to: 16
RHEAD   EQU     VARS + VRH
RTAIL   EQU     VARS + VRT
KUP     EQU     80H
KDN     EQU     81H
KRT     EQU     82H
KLT     EQU     83H
CNORM   EQU     0
CGRN    EQU     1
CCYN    EQU     2
CYEL    EQU     3
CREV    EQU     4
CBLD    EQU     5
CRED    EQU     6

        ORG     PRGORG - 6
        DW      PBEG, PEND - PBEG, START
        ORG     PRGORG
PBEG:
NAMEB:  DS      62
TITB:   DS      42
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     K_MAIN
; RAV: RA's page (the kernel's card routines use RA)
RAV:    LDI     HIGH(VARS)
        PHI     RA
        SEP     R5

; ==== what is run: a lesson (D = 1-9) or the file at NAMEB (0)
MENU:   SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[H',1BH,'[7m XRAY  STELLAR ',1BH,'[0m',0DH,0AH,0AH
        DB      '  Inside STELLAR, the virtual machine: a program in slow motion.',0DH,0AH,0AH,0
        LDI     0               ; the lessons' names: the file's first lines
        SEP     R4
        DW      SCAN
        LBDF    NOLES
        SEP     R4
        DW      TPIN
        DB      0DH,0AH,'  1-9: a lesson.  Esc: quit.',0DH,0AH,0AH
        DB      '  A program of your own (SC makes them):  XRAY -m STELLAR NAME.STL',0DH,0AH,0
MN1:    SEP     R4
        DW      RKEY
        XRI     1BH
        BZ      QUIT
        XRI     1BH XOR 3
        BZ      QUIT
        GLO     RC
        SMI     '1'
        BNF     MN1
        SMI     9
        BDF     MN1
        GLO     RC
        SMI     '0'
PICK:   PLO     RC
        LDI     VLES
        PLO     RA
        GLO     RC
        STR     RA
        LDI     VQUI
        PLO     RA
        LDI     0
        STR     RA
        SEP     R4
        DW      GETIT
        BDF     PK1
        LBR     BEGIN
PK1:    LDI     VLES
        PLO     RA
        LDN     RA
        LBNZ    MENU
        BR      QUIT
NOLES:  SEP     R4
        DW      TPIN
        DB      '/LIB/XRAYSTL.LIB (the lessons) is not on the card.',0DH,0AH,0
        LBR     FAIL
QUIT:   LOAD    RF, SBOX        ; (the program's START off: $6000 is STELLAR's machine 3 too, and the next app would run it)
        LDI     0
        STR     RF
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[H',0
        LBR     K_MAIN
; GETIT: the program into the sandbox, all else in it 0. DF = 1: Esc
GETIT:  LOAD    RF, SBOX
        SEP     R4
        DW      CLRS
        LDI     VLES
        PLO     RA
        LDN     RA
        BNZ     GI2
        LDI     VLSN
        PLO     RA
        LDN     RA
        BNZ     GI3
        LBR     LOADP
GI2:    SEP     R4
        DW      SCAN
        BDF     NOLES
        LBR     LESSON
GI3:    LDI     1
        SEP     R4
        DW      SCAN
        BDF     NOFILE
        LBR     LESSON
NOFILE: SEP     R4
        DW      TPIN
        DB      0DH,'No such file: ',0
        LOAD    R8, NAMEB
        SEP     R4
        DW      PSTR
NOF1:   SEP     R4
        DW      TPIN
        DB      0DH,0AH,0
        LBR     FAIL
; CLRS: the sandbox from RF on: 0
CLRS:   LDI     0
        STR     RF
        INC     RF
        GHI     RF
        XRI     SBHI + SBE
        BNZ     CLRS
        SEP     R5
; FOPN: the file whose name is at RF opened, for GETC. DF = 1: not there
FOPN:   LOAD    RD, KS_PAT
        SEP     R4
        DW      KS_PARSE
        BDF     FO9
        LOAD    RD, KS_PAT
        SEP     R4
        DW      KS_FINDN
        BDF     FO9
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        BNZ     FO8
        SEP     R4
        DW      KS_FOPEN
        SEP     R4
        DW      RAV
        LDI     VGL
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        SHR
        SEP     R5
FO8:    SMI     0
FO9:    SEP     R4
        DW      RAV
        LDI     1
        SHR
        SEP     R5
; GETC: D = the file's next byte (RC.0 too); DF = 1: its end. R7 R8 R9 RB kept.
GETC:   LDI     VGL
        PLO     RA
        LDA     RA
        BNZ     GC1
        LDN     RA
        BNZ     GC1
        GHI     R7
        STXD
        GLO     R7
        STXD
        GHI     R8
        STXD
        GLO     R8
        STXD
        GHI     R9
        STXD
        GLO     R9
        STXD
        GHI     RB
        STXD
        GLO     RB
        STXD
        SEP     R4
        DW      KS_FREAD
        SEP     R4
        DW      RAV
        LDI     0
        SHLC
        PLO     RE
        IRX
        LDXA
        PLO     RB
        LDXA
        PHI     RB
        LDXA
        PLO     R9
        LDXA
        PHI     R9
        LDXA
        PLO     R8
        LDXA
        PHI     R8
        LDXA
        PLO     R7
        LDX
        PHI     R7
        GLO     RE
        BNZ     GC8
        LDI     VGL
        PLO     RA
        GHI     RC
        STR     RA
        INC     RA
        GLO     RC
        STR     RA
        LDI     VGP
        PLO     RA
        LDI     HIGH(KS_DATBUF)
        STR     RA
        INC     RA
        LDI     LOW(KS_DATBUF)
        STR     RA
GC1:    LDI     VGP
        PLO     RA
        LDA     RA
        PHI     RD
        LDN     RA
        PLO     RD
        LDA     RD
        PLO     RC
        GLO     RD
        STR     RA
        DEC     RA
        GHI     RD
        STR     RA
        LDI     VGL + 1
        PLO     RA
        LDN     RA
        BNZ     GC2
        DEC     RA
        LDN     RA
        SMI     1
        STR     RA
        INC     RA
GC2:    LDN     RA
        SMI     1
        STR     RA
        LDI     0
        SHR
        GLO     RC
        SEP     R5
GC8:    SMI     0
        SEP     R5
; LOADP: a .STL into the sandbox: 512 bytes (STELLAR's plate) left out, then as much as there is room for. A file that starts
;   with CD is the program alone.
LOADP:  LOAD    RF, NAMEB
        SEP     R4
        DW      FOPN
        BDF     NOFILE
        LOAD    R8, SBOX
        LOAD    R9, 512
        SEP     R4
        DW      GETC
        LBDF    LP8
        XRI     0CDH
        BNZ     LP2
        GLO     RC
        STR     R8
        INC     R8
        BR      LP3
LP1:    SEP     R4
        DW      GETC
        BDF     LP8
LP2:    DEC     R9
        GLO     R9
        BNZ     LP1
        GHI     R9
        BNZ     LP1
LP3:    SEP     R4
        DW      GETC
        BDF     LP4
        STR     R8
        INC     R8
        GHI     R8
        XRI     SBHI + SBE
        BNZ     LP3
LP4:    LOAD    R8, SBOX
        LDN     R8
        XRI     0CDH
        BNZ     LP8
        SHR
        SEP     R5
LP8:    SEP     R4
        DW      TPIN
        DB      'Not a STELLAR program (NAME.STL): ',0
        LOAD    R8, NAMEB
        SEP     R4
        DW      PSTR
        LBR     NOF1
; SCAN: D = 1-9: that lesson -> LBUF, a 0 after it (in the file at NAMEB if VLES is 0, else /LIB/XRAYSTL.LIB); 0: what is before the
;   first (the menu) is shown. DF = 1: no file, or not that many. R8 where, R9.0 the one wanted, R9.1 the number of the one here, RB.0 1: at a line's start
SCAN:   PLO     R9
        LDI     0
        PHI     R9
        GLO     R9
        STXD
        LOAD    RF, LIBN
        LDI     VLES
        PLO     RA
        LDN     RA
        BNZ     SC1
        LDI     VLSN
        PLO     RA
        LDN     RA
        BZ      SC1
        LOAD    RF, NAMEB
SC1:    SEP     R4
        DW      FOPN
        INC     R2
        LDN     R2
        PLO     R9
        LDI     0
        PHI     R9
        BNF     SC1A
        SEP     R5
SC1A:   LOAD    R8, LBUF
        LDI     1
        PLO     RB
SC2:    SEP     R4
        DW      GETC
        BDF     SC8
        XRI     0DH
        BNZ     SC2A
        GLO     R9
        BNZ     SC2
        LDI     0DH
        SEP     R4
        DW      TXB
        BR      SC2
SC2A:   
        GLO     RB
        BZ      SC4
        GLO     RC
        XRI     'N'
        BNZ     SC4
        GHI     R9              ; a lesson's first line
        ADI     1
        PHI     R9
        GLO     R9
        BZ      SC7
        STR     R2              ; (past the one wanted)
        GHI     R9
        SM
        BZ      SC4
        BNF     SC4
        BR      SC7
SC4:    LDI     0
        PLO     RB
        GLO     RC
        XRI     0AH
        BNZ     SC5
        LDI     1
        PLO     RB
SC5:    GLO     R9
        BNZ     SC6
        GLO     RC
        SEP     R4
        DW      TXB
        BR      SC2
SC6:    STR     R2
        GHI     R9
        XOR
        BNZ     SC2
        GLO     RC
        STR     R8
        INC     R8
        GHI     R8
        XRI     HIGH(LBUF + LBMAX)
        BNZ     SC2
        GLO     R8
        XRI     LOW(LBUF + LBMAX)
        BNZ     SC2
SC7:    
SC8:    LDI     0
        STR     R8
        GLO     R9              ; (enough of them?)
        STR     R2
        GHI     R9
        SM
        BNF     SC9
        LDI     0
        SHR
        SEP     R5
SC9:    SMI     0
        SEP     R5
LIBN:   DB      '/LIB/XRAYSTL.LIB',0
; LESSON: the one at LBUF: its pages, then its bytes typed one by one (VQUI: only the bytes). DF = 1: Esc
;   a line: N: the name   T: words   (empty: Enter goes on)   A: an address   C: bytes to type   H: what they are (after its C)
;   D: bytes put there without typing   any other letter: a remark
LESSON: LDI     VTA
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        LOAD    R8, LBUF + 2    ; its name, for the top line
        LOAD    RF, TITB
        LDI     40
        PLO     RC
LE0:    LDN     R8
        SMI     20H
        BNF     LE0A
        LDA     R8
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     LE0
LE0A:   LDI     0
        STR     RF
        SEP     R4
        DW      CLR
        LOAD    R8, LBUF
LE1:    LDN     R8
        LBZ     LE9
        XRI     0AH
        BZ      LEP
        LDA     R8
        PLO     R9
        LDN     R8
        LBZ     LE9
        XRI     0AH
        BZ      LE1
        INC     R8
        GLO     R9
        XRI     'A'
        BZ      LEA
        XRI     'A' XOR 'D'
        BZ      LED
        XRI     'D' XOR 'C'
        BZ      LEC
        LDI     VQUI
        PLO     RA
        LDN     RA
        BNZ     LEX
        GLO     R9
        XRI     'T'
        BZ      LET
        XRI     'T' XOR 'N'
        BZ      LEN
LEX:    LDA     R8
        BZ      LEX9
        XRI     0AH
        BNZ     LEX
        BR      LE1
LEX9:   DEC     R8
        BR      LE1
LEN:    LDI     CREV
        SEP     R4
        DW      SETC
        SEP     R4
        DW      TPIN
        DB      ' STELLAR  ',0
        SEP     R4
        DW      PLN
        LDI     ' '
        SEP     R4
        DW      TXB
        SEP     R4
        DW      SETN
        SEP     R4
        DW      CRLF
        SEP     R4
        DW      CRLF
        BR      LE1
LET:    LDI     ' '
        SEP     R4
        DW      TXB
        LDI     ' '
        SEP     R4
        DW      TXB
        SEP     R4
        DW      PLN
        SEP     R4
        DW      CRLF
        BR      LE1
LEP:    INC     R8
        LDI     VQUI
        PLO     RA
        LDN     RA
        BNZ     LE1
        SEP     R4
        DW      GOON
        LBDF    LES
        SEP     R4
        DW      CLR
        BR      LE1
LEA:    LDI     0
        PHI     R7
        PLO     R7
LEA1:   SEP     R4
        DW      HEXN
        BDF     LEA2
        SEP     R4
        DW      SHIFT4
        BR      LEA1
LEA2:   LDI     VTA
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        BR      LEX
LED:    SEP     R4
        DW      BYTE
        BDF     LEX
        SEP     R4
        DW      PUTB
        BR      LED
LEC:    LDI     VTP
        PLO     RA
        GHI     R8
        STR     RA
        INC     RA
        GLO     R8
        STR     RA
        LDI     VQUI
        PLO     RA
        LDN     RA
        BNZ     LED
        SEP     R4
        DW      CRLF
        LDI     ' '
        SEP     R4
        DW      TXB
        LDI     ' '
        SEP     R4
        DW      TXB
        LDI     VTA
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LDI     CGRN
        SEP     R4
        DW      SETC
        SEP     R4
        DW      HEX4
        SEP     R4
        DW      SETN
        LDI     0DH
        SEP     R4
        DW      TXB
        SEP     R4
        DW      TPIN
        DB      1BH,'[24C',0
LEC1:   LDA     R8              ; the words for it: an H line right after
        BZ      LEC3
        XRI     0AH
        BNZ     LEC1
        LDN     R8
        XRI     'H'
        BNZ     LEC3
        INC     R8
        INC     R8
        SEP     R4
        DW      PLN
LEC3:   LDI     0DH
        SEP     R4
        DW      TXB
        SEP     R4
        DW      TPIN
        DB      1BH,'[8C',0
        LDI     VTP
        PLO     RA
        LDA     RA
        PHI     R8
        LDN     RA
        PLO     R8
        LDI     0               ; RB.0 1: Enter: the rest is typed for them
        PLO     RB
LEC4:   LDN     R8
        BZ      LEC9
        XRI     0AH
        BZ      LEC9
        XRI     0AH XOR ' '
        BZ      LEC7            ; (the space between two bytes is shown too)
        GLO     RB
        BNZ     LEC7
LEC5:   GLO     RB
        STXD
        SEP     R4
        DW      RKEY
        IRX
        LDX
        PLO     RB
        GLO     RC
        XRI     1BH
        BZ      LES
        XRI     1BH XOR 3
        BZ      LES
        XRI     3 XOR 0DH
        BNZ     LEC6
        LDI     1
        PLO     RB
        BR      LEC7
LEC6:   GLO     RC
        SMI     'a'
        GLO     RC
        BNF     LEC6A
        ANI     0DFH
LEC6A:  STR     R2
        LDN     R8
        XOR
        BZ      LEC7
        LDI     7
        SEP     R4
        DW      TXB
        BR      LEC5
LEC7:   LDN     R8
LEC7A:  SEP     R4
        DW      TXB
        INC     R8
        BR      LEC4
LEC9:   LDI     VTP             ; the bytes into memory
        PLO     RA
        LDA     RA
        PHI     R8
        LDN     RA
        PLO     R8
        LBR     LED
LE9:    LOAD    RF, LBUF
        SEP     R4
        DW      CLRS
        LDI     VQUI

        PLO     RA
        LDN     RA
        BNZ     LE9A
        SEP     R4
        DW      GOON
        SEP     R5
LE9A:   LDI     0
        SHR
        SEP     R5
LES:    SMI     0
        SEP     R5
; GOON: Enter or Space goes on (DF = 0), Esc: DF = 1
GOON:   GHI     R8
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      TPIN
        DB      0DH,0AH,0AH,'  Enter: go on.  Esc: the lessons.',0
GN1:    SEP     R4
        DW      RKEY
        XRI     0DH
        BZ      GN2
        XRI     0DH XOR ' '
        BZ      GN2
        XRI     ' ' XOR 1BH
        BZ      GN3
        XRI     1BH XOR 3
        BNZ     GN1
GN3:    LDI     1
        LSKP
GN2:    LDI     0
        SHR
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
        SEP     R5
; HEXN: a hex digit at R8 -> D, R8 past it; DF = 1: not one
HEXN:   LDN     R8
        SMI     '0'
        LBNF    HX9
        SMI     10
        LBNF    HX1
        SMI     7
        LBNF    HX9
        SMI     6
        BDF     HX9
        ADI     6
HX1:    ADI     10
        PLO     RC
        INC     R8
        LDI     0
        SHR
        GLO     RC
        SEP     R5
HX9:    SMI     0
        SEP     R5
; SHIFT4: R7 = R7 * 16 + D
SHIFT4: PLO     RC
        LDI     4
        PHI     RC
SH41:   GLO     R7
        SHL
        PLO     R7
        GHI     R7
        SHLC
        PHI     R7
        GHI     RC
        SMI     1
        PHI     RC
        BNZ     SH41
        GLO     RC
        STR     R2
        GLO     R7
        OR
        PLO     R7
        SEP     R5
; BYTE: two hex digits at R8 (spaces before them passed) -> R7.0; DF = 1: none
BYTE:   LDN     R8
        XRI     ' '
        BNZ     BY1
        INC     R8
        BR      BYTE
BY1:    SEP     R4
        DW      HEXN
        BDF     HX9
        SEP     R4
        DW      SHIFT4
        SEP     R4
        DW      HEXN
        BDF     HX9
        SEP     R4
        DW      SHIFT4
        LDI     0
        SHR
        SEP     R5
; PUTB: R7.0 at VTA in the sandbox, VTA + 1
PUTB:   LDI     VTA
        PLO     RA
        LDA     RA
        ANI     7
        ADI     SBHI
        PHI     RF
        LDN     RA
        PLO     RF
        GLO     R7
        STR     RF
        LDN     RA
        ADI     1
        STR     RA
        DEC     RA
        LDN     RA
        ADCI    0
        STR     RA
        SEP     R5
; PLN: the line at R8, R8 after it
PLN:    LDN     R8
        BZ      PL9
        LDA     R8
        XRI     0AH
        BZ      PL9
        XRI     0AH
        SEP     R4
        DW      TXB
        BR      PLN
PL9:    SEP     R5
CLR:    LDI     VQUI
        PLO     RA
        LDN     RA
        BNZ     PL9
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[H',0
        LDI     CNORM
        PLO     RC
        LDI     VAT
        PLO     RA
        GLO     RC
        STR     RA
        SEP     R5

; ==== the main loop
BEGIN:  LOAD    RF, KIN
        LDI     0
        STR     RF
        SEP     R4
        DW      RESET
DRAWA:  LDI     VFULL
        PLO     RA
        LDI     1
        STR     RA
        SEP     R4
        DW      FRAME
SHOW:   SEP     R4
        DW      DRAW
        SEP     R4
        DW      SAID
LOOP:   LDI     SHALT
        PLO     RA
        LDN     RA
        XRI     2
        BZ      LKEY
        LDI     VRUN
        PLO     RA
        LDN     RA
        BZ      LKEY
        SEP     R4              ; running
        DW      PAUSE
        LBNF    KSTEP
        SEP     R4
        DW      RKEY
        LDI     VRUN
        PLO     RA
        LDI     0
        STR     RA
        GLO     RC
        XRI     ' '
        BZ      SHOW
        XRI     ' ' XOR 'r'
        BZ      SHOW
        XRI     'r' XOR 'R'
        BZ      SHOW
        BR      LK1
LKEY:   SEP     R4
        DW      RKEY
        LDI     SHALT
        PLO     RA
        LDN     RA
        XRI     2
        BNZ     LK1
        GLO     RC              ; the key is the program's
        BZ      LOOP
        XRI     1BH
        LBZ     KESC
        GLO     RC
        SHL
        BDF     LOOP
        LOAD    RD, KIN
        GLO     RC
        STR     RD
        LBR     KSTEP
LK1:    GLO     RC
        SMI     'a'
        LBNF    LK2
        SMI     26
        LBDF    LK2
        GLO     RC
        SMI     20H
        PLO     RC
LK2:    LOAD    R8, KEYT
LK3:    LDA     R8
        LBZ     LOOP
        STR     R2
        GLO     RC
        XOR
        BZ      LK4
        INC     R8
        INC     R8
        BR      LK3
LK4:    LDA     R8
        PHI     R9
        LDN     R8
        PLO     R9
; JUMP: to R9 (LBR to it)
JUMP:   LOAD    R8, JMP + 1
        GHI     R9
        STR     R8
        INC     R8
        GLO     R9
        STR     R8
JMP:    
        LBR     LOOP            ;L (its address is put in: always long)
KEYT:   DB      ' '
        DW      KSTEP
        DB      0DH
        DW      KSTEP
        DB      KRT
        DW      KSTEP
        DB      KDN
        DW      KSTEP
        DB      'B'
        DW      KBACK
        DB      KLT
        DW      KBACK
        DB      KUP
        DW      KBACK
        DB      'R'
        DW      KRUN
        DB      '+'
        DW      KFAST
        DB      '='
        DW      KFAST
        DB      '-'
        DW      KSLOW
        DB      '0'
        DW      KRES
        DB      'M'
        DW      KMEM
        DB      'K'
        DW      KKEY
        DB      'L'
        DW      KLES
        DB      'T'
        DW      KTYPE
        DB      '?'
        DW      KHELP
        DB      'H'
        DW      KHELP
        DB      0CH
        DW      DRAWA
        DB      1BH
        DW      KESC
        DB      3
        DW      QUIT
        DB      0
KESC:   LDI     VLES
        PLO     RA
        LDN     RA
        LBZ     QUIT
KLES:   LBR     MENU
KRUN:   LDI     SHALT
        PLO     RA
        LDN     RA
        SMI     1
        LBZ     LOOP
        LDI     VRUN
        PLO     RA
        LDI     1
        STR     RA
KSTEP:  LDI     SHALT
        PLO     RA
        LDN     RA
        SMI     1
        LBZ     LOOP
        SEP     R4
        DW      ONE
        LBR     SHOW
KFAST:  LDI     VSPD
        PLO     RA
        LDN     RA
        XRI     9
        LBZ     LOOP
        LDN     RA
        ADI     1
        BR      KSP
KSLOW:  LDI     VSPD
        PLO     RA
        LDN     RA
        SMI     1
        LBZ     LOOP
KSP:    STR     RA
        SEP     R4
        DW      TITLE
        LBR     LOOP
KTYPE:  LDI     0               ; T: the lesson again
        LSKP
KRES:   LDI     1               ; 0: from the start
        PLO     RC
        LDI     VQUI
        PLO     RA
        GLO     RC
        STR     RA
        SEP     R4
        DW      GETIT
        LBDF    MENU
        LBR     BEGIN
KHELP:  LOAD    R8, HLPT
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      RKEY
        LBR     DRAWA
KMEM:   SEP     R4
        DW      ROW23
        DB      'Memory from (4 hex digits): ',0
        LOAD    R7, 0
        LDI     4
        PLO     RB
KM1:    GLO     RB
        STXD
        SEP     R4
        DW      RKEY
        IRX
        LDX
        PLO     RB
        GLO     RC
        SMI     'a'
        GLO     RC
        BNF     KM2
        ANI     0DFH
KM2:    PLO     RC
        LOAD    R8, KTMP
        GLO     RC
        STR     R8
        SEP     R4
        DW      HEXN
        BDF     KM9
        SEP     R4
        DW      SHIFT4
        LDN     R8
        DEC     R8
        LDN     R8
        SEP     R4
        DW      TXB
        DEC     RB
        GLO     RB
        LBNZ    KM1
        GLO     R7
        ANI     0F8H
        PLO     R7
        GHI     R7
        SMI     SBE
        BNF     KM4
        LDI     SBE - 1
        PHI     R7
        LDI     0F8H
        PLO     R7
KM4:    
        GHI     R7
        XRI     SBE - 1
        BNZ     KM3
        GLO     R7
        SMI     0C0H
        BNF     KM3
        LDI     0C0H
        PLO     R7
KM3:    LDI     VMB
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        SEP     R4
        DW      MEMALL
KM9:    SEP     R4
        DW      SAID
        LBR     LOOP
KKEY:   SEP     R4
        DW      ROW23
        DB      'The key for the program: ',0
        SEP     R4
        DW      RKEY
        GLO     RC
        SHL
        BDF     KM9
        LOAD    RD, KIN
        GLO     RC
        STR     RD
        BR      KM9
; ROW23: row 23 cleared, then as TPIN
ROW23:  SEP     R4
        DW      AT
        DB      23,1
        SEP     R4
        DW      TPIN
        DB      1BH,'[K ',0
        LBR     TPIN
KTMP:   DB      0,0
KIN:    DB      0
KBACK:  LDI     VHN
        PLO     RA
        LDN     RA
        BZ      KB0
        LDI     VBN
        PLO     RA
        LDN     RA
        SMI     UBH
        BNF     KB1
KB0:    SEP     R4
        DW      ROW23
        DB      'One step back, no more (and not one that wrote 768 bytes).  0: from the start.',0
        LBR     LOOP
KB1:    LDA     RA
        PHI     RB
        LDN     RA
        PLO     RB
        LDI     VHN
        PLO     RA
        LDI     0
        STR     RA
        LDI     VRUN
        PLO     RA
        LDI     0
        STR     RA
        LDI     SWA ; memory as it was
        PLO     RA
        LDA     RA
        ADI     SBHI
        PHI     RF
        LDN     RA
        PLO     RF
        LOAD    RD, UBUF
KB2A:   GLO     RB
        BNZ     KB2B
        GHI     RB
        BZ      KB2
KB2B:   LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        BR      KB2A
KB2:    LDI     SCSN ; it did a CALL: what was in CS
        PLO     RA
        LDN     RA
        STR     R2
        LOAD    RF, PREV + SCSN
        LDN     RF
        SD
        BZ      KB3
        BNF     KB3
        LDN     RF
        SHL
        ADI     CS
        PLO     RF
        LDI     HIGH(VARS)
        PHI     RF
        LDI     SCV
        PLO     RA
        LDA     RA
        STR     RF
        INC     RF
        LDN     RA
        STR     RF
KB3:    LOAD    RF, PREV ; the machine then
        LDI     0
        PLO     RA
        LDI     40H
        PLO     RC
KB4:    LDA     RF
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     KB4
        SEP     R4
        DW      SAVEO
        LDI     VRN
        PLO     RA
        LDI     0
        STR     RA
        LDI     VERR
        PLO     RA
        LDI     0
        STR     RA
        SEP     R4
        DW      SCRCUT
        LDI     VFULL
        PLO     RA
        LDI     1
        STR     RA
        SEP     R4
        DW      DRAW
        SEP     R4
        DW      AT
        DB      23,1
        SEP     R4
        DW      TPIN
        DB      1BH,'[K',1BH,'[22;1H',1BH,'[K A step back, to ',0
        SEP     R4
        DW      OLDI
        SEP     R4
        DW      HEX4
        SEP     R4
        DW      TPIN
        DB      ': ',0
        SEP     R4
        DW      INSTR
        LBR     LOOP
; ONE: a step; the machine before it kept in PREV unless it failed or waits
ONE:    SEP     R4
        DW      STEP
        LDI     VERR
        PLO     RA
        LDN     RA
        BNZ     ON8
        LDI     SHALT
        PLO     RA
        LDN     RA
        XRI     2
        LBZ     PL9
        LDN     RA
        BZ      ON1
        LDI     VRUN
        PLO     RA
        LDI     0
        STR     RA
ON1:    LOAD    RF, PREV
        LDI     OLD0
        PLO     RA
        LDI     40H
        PLO     RC
ON2:    LDA     RA
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     ON2
        LDI     VHN
        PLO     RA
        LDI     1
        STR     RA
ON3:    LDI     SCNT + 1
        PLO     RA
        LDN     RA
        ADI     1
        STR     RA
        DEC     RA
        LDN     RA
        ADCI    0
        STR     RA
        SEP     R5
ON8:    LDI     VRUN
        PLO     RA
        LDI     0
        STR     RA
        SEP     R5
; PAUSE: between two steps of a run; DF = 1: a key came
PAUSE:  LDI     VSPD
        PLO     RA
        LDN     RA
        ADI     LOW(SPDT - 1)
        PLO     RF
        LDI     HIGH(SPDT - 1)
        ADCI    0
        PHI     RF
        LDN     RF
        PLO     R9
PA1:    SEP     R4
        DW      RXPOLL
        LDI     VRH
        PLO     RA
        LDA     RA
        STR     R2
        LDN     RA
        XOR
        BNZ     PA9
        GLO     R9
        BZ      PA8
        DEC     R9
        SEP     R4
        DW      RXWAIT
        LBR     PA1
PA8:    SHR
        SEP     R5
PA9:    SMI     0
        SEP     R5
SPDT:   DB      150,90,55,33,20,11,5,2,0 ; x ~20 ms, after the drawing
; RESET: the machine, its labels, its screen
RESET:  LDI     0
        PLO     RA
RS1:    LDI     0
        STR     RA
        INC     RA
        GLO     RA
        XRI     VSPD
        BNZ     RS1
        LDI     VRUN
        PLO     RA
RS2:    LDI     0
        STR     RA
        INC     RA
        GLO     RA
        XRI     VLES
        BNZ     RS2
        LDI     VPR
        PLO     RA
        LDI     6
        PLO     RC
RS3:    LDI     0
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     RS3
        LDI     VLC
        PLO     RA
        LDI     0FFH
        STR     RA
        LDI     CS
        PLO     RA
RS4:    LDI     0
        STR     RA
        INC     RA
        GLO     RA
        BNZ     RS4
        LDI     HIGH(VARS)
        PHI     RA
        LOAD    RF, OUTB
        LDI     84
        PLO     RC
RS5:    LDI     0
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     RS5
        LDI     VLT
        PLO     RA
        LDI     16
        PLO     RC
RS6:    LDI     0FFH
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     RS6
; NOLAB: no labels
NOLAB:  LOAD    RF, LAB
NL1:    LDI     0FFH
        STR     RF
        INC     RF
        GHI     RF
        XRI     HIGH(RING)
        BNZ     NL1
        SEP     R5

; ==== the machine
; STEP: one instruction
STEP:   LDI     VSTK
        PLO     RA
        GHI     R2
        STR     RA
        INC     RA
        GLO     R2
        STR     RA
        INC     RA
        GHI     R6
        STR     RA
        INC     RA
        GLO     R6
        STR     RA
        SEP     R4
        DW      SAVEO
        LDI     SHALT           ; (SWN)
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        LDI     VBN
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        LDI     VRN
        PLO     RA
        LDI     0
        STR     RA
        LDI     VERR
        PLO     RA
        LDI     0
        STR     RA
        LDI     SPC
        PLO     RA
        SEP     R4
        DW      GETD
        GHI     RD
        PHI     R7
        GLO     RD
        PLO     R7
        LDI     1
        SEP     R4
        DW      INSIDE
        SEP     R4
        DW      DECODE
        LDI     VENT
        PLO     RA
        LDA     RA
        BNZ     SP1
        LDI     21
        BR      TRAP
SP1:    PHI     RF
        LDN     RA
        PLO     RF
        INC     RF              ; its routine
        INC     RF
        LDA     RF
        PHI     R9
        LDN     RF
        PLO     R9
        LDI     SPC + 1
        PLO     RA
        LDN     RA
        STR     R2
        LDI     VLEN
        PLO     RA
        LDN     RA
        ADD
        PLO     RF
        LDI     SPC
        PLO     RA
        LDN     RA
        ADCI    0
        STR     RA
        INC     RA
        GLO     RF
        STR     RA
        LBR     JUMP
; TRAP: D = the error; the machine as before
TRAP:   PLO     RC
        LDI     HIGH(VARS)
        PHI     RA
        LDI     VERR
        PLO     RA
        GLO     RC
        STR     RA
        LDI     VSTK
        PLO     RA
        LDA     RA
        PHI     R2
        LDA     RA
        PLO     R2
        LDA     RA
        PHI     R6
        LDN     RA
        PLO     R6
        LDI     0
        PLO     RA
        LOAD    RF, VARS + OLD0
        LDI     40H
        PLO     RC
TR1:    LDA     RF
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     TR1
        LDI     VRN
        PLO     RA
        LDI     0
        STR     RA
        SEP     R5
; SAVEO: the machine kept, as before
SAVEO:  LDI     0
        PLO     RA
        LOAD    RF, VARS + OLD0
        LDI     40H
        PLO     RC
SO1:    LDA     RA
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     SO1
        SEP     R5
; DECODE: the instruction at R7: VOP VB1-3, VLEN, VENT, VKIND, VX VY VZ
DECODE: SEP     R4
        DW      LENG
        LDI     VOP
        PLO     RA
        LDN     RA
        XRI     0F0H
        BZ      DE4
        LDN     RA
DE4:    STR     R2              ; its record: 12 bytes (BRK's is HALT's)
        LOAD    RF, OPT
        LDI     NOPT
        PLO     RC
DE5:    LDN     RF
        XOR
        BZ      DE6
        GLO     RF
        ADI     12
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        DEC     RC
        GLO     RC
        BNZ     DE5
        LDI     VENT
        PLO     RA
        LDI     0
        STR     RA
        LDI     VKIND
        PLO     RA
        LDI     0
        STR     RA
        SEP     R5
DE6:    LDI     VENT
        PLO     RA
        GHI     RF
        STR     RA
        INC     RA
        GLO     RF
        STR     RA
        INC     RF
        LDI     VKIND
        PLO     RA
        LDN     RF
        STR     RA
        PLO     RC
        ANI     0F0H
        BNZ     DE7
        LDI     VB1             ; x = its low half, z = the high one
        PLO     RA
        SEP     R4
        DW      NIBS
        GLO     RB
        STR     RA
        INC     RA
        INC     RA
        GHI     RB
        STR     RA
        SEP     R5
DE7:    XRI     10H
        BNZ     DE8
        LDI     VB1             ; 1x: x y, 0 z
        PLO     RA
        SEP     R4
        DW      NIBS
        GHI     RB
        STR     RA
        INC     RA
        GLO     RB
        STR     RA
        LDI     VB2
        PLO     RA
        SEP     R4
        DW      NIBS
        INC     RA
        INC     RA
        GLO     RB
        STR     RA
        SEP     R5
DE8:    XRI     30H
        BNZ     DE9
        LDI     VB1             ; 2x: 0 z, x y
        PLO     RA
        SEP     R4
        DW      NIBS
        INC     RA
        INC     RA
        GLO     RB
        STR     RA
        LDI     VB2
        PLO     RA
        SEP     R4
        DW      NIBS
        GHI     RB
        STR     RA
        INC     RA
        GLO     RB
        STR     RA
        SEP     R5
DE9:    LDI     VB1             ; 3x: 0 x, z y
        PLO     RA
        SEP     R4
        DW      NIBS
        GLO     RB
        STR     RA
        LDI     VB2
        PLO     RA
        SEP     R4
        DW      NIBS
        INC     RA
        GLO     RB
        STR     RA
        INC     RA
        GHI     RB
        STR     RA
        SEP     R5
; LENG: only VOP VB1-3 and VLEN
LENG:   GHI     R7
        ADI     SBHI
        PHI     RF
        GLO     R7
        PLO     RF
        LDI     VOP
        PLO     RA
        LDA     RF
        STR     RA
        INC     RA
        LDA     RF
        STR     RA
        INC     RA
        LDA     RF
        STR     RA
        INC     RA
        LDN     RF
        STR     RA
        LDI     VOP             ; its length
        PLO     RA
        LDN     RA
        SHR
        ADI     LOW(LENT)
        PLO     RF
        LDI     HIGH(LENT)
        ADCI    0
        PHI     RF
        LDN     RA
        SHR
        LDN     RF
        BDF     LN1
        SHR
        SHR
        SHR
        SHR
LN1:    ANI     0FH
        PLO     RC
        SMI     5
        LBNF    DE3
        STR     R2
        LDI     VB1
        PLO     RA
        LDN     RA
        SHR
        SHR
        SHR
        SHR
        PLO     RB
        LDX
        BZ      DE1
        XRI     1
        BZ      DE2
        GLO     RB
        ADI     2
        BR      DE2A
DE1:    GLO     RB
        BNZ     DE1A
        LDI     2
DE1A:   ADI     2
        BR      DE2A
DE2:    GLO     RB
        XRI     1
        BZ      DE2B
        LDI     2
        LSKP
DE2B:   LDI     4
DE2A:   PLO     RC
DE3:    LDI     VLEN
        PLO     RA
        GLO     RC
        STR     RA
        SEP     R5
NIBS:   LDN     RA
        ANI     0FH
        PLO     RB
        LDN     RA
        SHR
        SHR
        SHR
        SHR
        PHI     RB
        LDI     VX
        PLO     RA
        SEP     R5
; GETD: RD = the two bytes at RA; ACCD GX GY GZ I12 I23: Acc, Rx, Ry, Rz, the number in bytes 1-2, 2-3
GX:     LDI     VX
        PLO     RA
        LSKP
GY:     LDI     VY
        PLO     RA
        LDN     RA
        SHL
        PLO     RA
GETD:   LDA     RA
        PHI     RD
        LDN     RA
        PLO     RD
        SEP     R5
I12:    LDI     VB1
        PLO     RA
        BR      GETD
I23:    LDI     VB2
        PLO     RA
        BR      GETD
ACCD:   LDI     SACC
        PLO     RA
        BR      GETD
; SX SY SZ SA: RD into Rx, Ry, Rz, Acc
SX:     LDI     VX
        BR      SR
SY:     LDI     VY
        BR      SR
SZ:     LDI     VZ
SR:     PLO     RA
        LDN     RA
        SHL
        PLO     RA
PUTD:   GHI     RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        SEP     R5
SA:     LDI     SACC
        PLO     RA
        BR      PUTD
; PARTS: RD into the register whose number is at RA; VZ 0: all, 1: its low byte, 2: its high byte
PARTS:  LDN     RA
        SHL
        PLO     RB
        LDI     VZ
        PLO     RA
        LDN     RA
        BZ      PT0
        XRI     1
        BZ      PT1
        XRI     3
        BNZ     T23
        GLO     RB
        PLO     RA
        GHI     RD
        STR     RA
        SEP     R5
PT1:    GLO     RB
        PLO     RA
        INC     RA
        GLO     RD
        STR     RA
        SEP     R5
PT0:    GLO     RB
        PLO     RA
        BR      PUTD
T23:    LDI     23
        LBR     TRAP
T12:    LDI     12
        LBR     TRAP
; INSIDE: D bytes at R7: all in the sandbox? RF = there. (R7 kept)
INSIDE: SMI     1
        STR     R2
        GHI     R7
        SMI     SBE
        BDF     IN9
        GLO     R7
        ADD
        GHI     R7
        ADCI    0
        SMI     SBE
        BDF     IN9
        GHI     R7
        ADI     SBHI
        PHI     RF
        GLO     R7
        PLO     RF
        SEP     R5
IN9:    LDI     20
        LBR     TRAP
; CHKR: D bytes will be read at R7; CHKW: D bytes written (what is there kept for B). RF = there
CHKR:   PLO     RC
        LDI     VRN
        PLO     RA
        GLO     RC
        STR     RA
        INC     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        GLO     RC
        BR      INSIDE
CHKW:   PLO     RB
        LDI     0
        PHI     RB
; CHKWB: RB bytes will be written from R7 on (RB, R7 kept). RF = there; RC RD used
CHKWB:  DEC     RB
        GLO     RB
        STR     R2
        GLO     R7
        ADD
        GHI     RB
        STR     R2
        GHI     R7
        ADC
        INC     RB
        BDF     IN9
        SMI     SBE
        BDF     IN9
        GHI     RB
        BNZ     CW2
        GLO     RB
        SMI     41H
        BDF     CW2
        GLO     RB
        LSKP
CW2:    LDI     40H
        PLO     RC
        LDI     SWN
        PLO     RA
        GLO     RC
        STR     RA
        INC     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        INC     RA
        GHI     RB
        STR     RA
        INC     RA
        GLO     RB
        STR     RA
        GHI     RB
        SMI     UBH
        BDF     CW4
        SEP     R4
        DW      RFR7
        LOAD    RD, UBUF
        GHI     RB
        PHI     RC
        GLO     RB
        PLO     RC
CW3:    LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     CW3
        GHI     RC
        BNZ     CW3
CW4:
RFR7:   GHI     R7
        ADI     SBHI
        PHI     RF
        GLO     R7
        PLO     RF
        SEP     R5
R7D:    GHI     RD
        PHI     R7
        GLO     RD
        PLO     R7
        SEP     R5
RBD:    GHI     RD
        PHI     RB
        GLO     RD
        PLO     RB
        SEP     R5
; ---- the opcodes' routines
HLOADXI: SEP     R4
        DW      I23
        LDI     VX
        PLO     RA
        LBR     PARTS
HLOADAI: SEP     R4
        DW      I12
        LBR     SA
HCOPYAX: SEP     R4
        DW      AZP
        SEP     R4
        DW      GETD
        LBR     SX
HCOPYXA: SEP     R4
        DW      GX
        LDI     VZ
        PLO     RA
        LDN     RA
        LBZ     SA
        XRI     1
        BZ      CX1
        XRI     3
        LBNZ    T23
        LDI     SDA
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        INC     RA
        LBR     PUTD
CX1:
; MA0: RD into MA, its high half and the remainder 0
MA0:    LDI     SMA
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        INC     RA
        SEP     R4
        DW      PUTD
        INC     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        SEP     R5
AZP:    LDI     VZ              ; RA = the low 16 bits of Acc, MA or DA
        PLO     RA
        LDN     RA
        BZ      AZ0
        XRI     1
        BZ      AZ1
        XRI     3
        LBNZ    T23
        LDI     SDA + 2
        PLO     RA
        SEP     R5
AZ0:    LDI     SACC
        PLO     RA
        SEP     R5
AZ1:    LDI     SMA + 2
        PLO     RA
        SEP     R5
HCOPYXY: SEP     R4
        DW      GX
        LDI     VY
        PLO     RA
        LBR     PARTS
HCOPYMAA: LDI     SMA + 2
        PLO     RA
        SEP     R4
        DW      GETD
        LBR     SA
HCOPYREMA: LDI     SREM
        PLO     RA
        SEP     R4
        DW      GETD
        LBR     SA
IDX:    SEP     R4              ; READIDX, WRITEIDX: R7 = the address
        DW      GX
        SEP     R4
        DW      RBD
        SEP     R4
        DW      I23
        GLO     RB
        STR     R2
        GLO     RD
        ADD
        PLO     R7
        GHI     RB
        STR     R2
        GHI     RD
        ADC
        PHI     R7
        SEP     R5
HREADIDX: SEP     R4
        DW      IDX
        LDI     1
        SEP     R4
        DW      CHKR
        LDN     RF
        PLO     RD
        LDI     0
        PHI     RD
        LBR     SA
HWRITEIDX: SEP     R4
        DW      IDX
        LDI     1
        SEP     R4
        DW      CHKW
        LDI     SACC + 1
        PLO     RA
        LDN     RA
        STR     RF
        SEP     R5
ONETWO: LDI     VZ
        PLO     RA
        LDN     RA
        LBZ     T12
        SMI     3
        LBDF    T12
        LDN     RA
        SEP     R5
HCOPYMXY: SEP     R4
        DW      ONETWO
        SEP     R4
        DW      GX
        SEP     R4
        DW      R7D
        LDI     VZ
        PLO     RA
        LDN     RA
        SEP     R4
        DW      CHKR
        LDI     VZ
        PLO     RA
        LDN     RA
        XRI     1
        BZ      CM1
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        LBR     SY
CM1:    LDN     RF
        PLO     RD
        LDI     VY
        PLO     RA
        LDN     RA
        SHL
        ADI     1
        PLO     RA
        GLO     RD
        STR     RA
        SEP     R5
HCOPYXMY: SEP     R4
        DW      ONETWO
        SEP     R4
        DW      GY
        SEP     R4
        DW      R7D
        LDI     VZ
        PLO     RA
        LDN     RA
        SEP     R4
        DW      CHKW
        SEP     R4
        DW      GX
        LDI     VZ
        PLO     RA
        LDN     RA
        XRI     1
        BZ      CW1
        GHI     RD
        STR     RF
        INC     RF
CW1:    GLO     RD
        STR     RF
        SEP     R5
; CIP: COPYIMXA's and COPYIAMX's operands: R7 = Ry, RB.1 RB.0 = the accumulator's place and width, RA -> VX, D = x
CIP:    LDI     VX
        PLO     RA
        LDN     RA
        LBZ     T12
        SMI     5
        LBDF    T12
        SEP     R4
        DW      GY
        SEP     R4
        DW      R7D
        LDI     VZ
        PLO     RA
        LDN     RA
        BZ      CI0
        XRI     1
        BZ      CI1
        XRI     3
        LBNZ    T23
        LDI     SDA
        LSKP
CI1:    LDI     SMA
        PHI     RB
        LDI     4
        BR      CI2
CI0:    LDI     SACC
        PHI     RB
        LDI     2
CI2:    PLO     RB
        STR     R2
        LDI     VX
        PLO     RA
        LDN     RA
        SD
        LBNF    T12
        LDN     RA
        SEP     R5
HCOPYIAMX: SEP     R4
        DW      CIP
        STR     R2
        GLO     RB
        SM
        STR     R2
        GHI     RB
        ADD
        STXD
        LDN     RA
        SEP     R4
        DW      CHKW
        LDI     VX
        PLO     RA
        LDN     RA
        PLO     RC
        IRX
        LDX
        PLO     RA
IA1:    LDA     RA
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     IA1
        SEP     R5
; COPYIMXA: x bytes from M(Ry) to Acc (2 bytes), MA, DA (4); the rest of it 0
HCOPYIMXA: SEP     R4
        DW      CIP
        SEP     R4
        DW      CHKR
        LDI     VX
        PLO     RA
        LDN     RA
        PLO     RC
        GHI     RB
        PLO     RA
CI3:    GLO     RC
        STR     R2
        GLO     RB
        SM
        BZ      CI4
        LDI     0
        STR     RA
        INC     RA
        DEC     RB
        BR      CI3
CI4:    LDA     RF
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     CI4
        SEP     R5
HMEMMODE: LDI     VB1
        PLO     RA
        LDN     RA
        XRI     1
        BZ      RETN
        LDI     24
        LBR     TRAP
HNOP:   
HLBL:   
RETN:   SEP     R5
HINCX:  LDI     VZ
        PLO     RA
        LDN     RA
        LBNZ    T23
        SEP     R4
        DW      GX
        INC     RD
        SEP     R4
        DW      SX
        GLO     RD
        BNZ     CF0
        GHI     RD
        BNZ     CF0
CF1:    LDI     1
        LSKP
CF0:    LDI     0
SETCF:  PLO     RC
        LDI     SCF
        PLO     RA
        GLO     RC
        STR     RA
        SEP     R5
SETDF:  LDI     0
        SHLC
        BR      SETCF
HDECX:  LDI     VZ
        PLO     RA
        LDN     RA
        LBNZ    T23
        SEP     R4
        DW      GX
        GLO     RD
        LBNZ    DX1
        GHI     RD
        LBNZ    DX1
        DEC     RD
        SEP     R4
        DW      SX
        LBR     CF0
DX1:    DEC     RD
        SEP     R4
        DW      SX
        LBR     CF1
; XYD: RD = Rx, RB = Ry
XYD:    SEP     R4
        DW      GY
        SEP     R4
        DW      RBD
        LBR     GX
HADDXI: SEP     R4
        DW      I23
        SEP     R4
        DW      RBD
        SEP     R4
        DW      GX
        SEP     R4
        DW      SUM
        LBR     SX
SUM:    GLO     RB              ; RD + RB, DF
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RB
        STR     R2
        GHI     RD
        ADC
        PHI     RD
        SEP     R5
DIFF:   GLO     RB              ; RD - RB, DF 0: below 0
        STR     R2
        GLO     RD
        SM
        PLO     RD
        GHI     RB
        STR     R2
        GHI     RD
        SMB
        PHI     RD
        SEP     R5
HADDXYZ: SEP     R4
        DW      XYD
        SEP     R4
        DW      SUM
        SEP     R4
        DW      SETDF
        LBR     SZ
HSUBXYZ: SEP     R4
        DW      XYD
        SEP     R4
        DW      DIFF
        LDI     0
        SHLC
        XRI     1
        SEP     R4
        DW      SETCF
        LBR     SZ
HADDAI: SEP     R4
        DW      I12
        SEP     R4
        DW      RBD
        SEP     R4
        DW      ACCD
        SEP     R4
        DW      SUM
        SEP     R4
        DW      SETDF
        LBR     SA
HDIVXY: SEP     R4
        DW      GY
        SEP     R4
        DW      RBD
        GLO     RB
        BNZ     DV0
        GHI     RB
        BNZ     DV0
        LDI     7
        LBR     TRAP
DV0:    SEP     R4              ; RD / RB -> RD, R7 what is left
        DW      GX
        LOAD    R7, 0
        LDI     16
        PLO     RC
DV1:    GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     R7
        SHLC
        PLO     R7
        GHI     R7
        SHLC
        PHI     R7
        BDF     DV2
        GLO     RB
        STR     R2
        GLO     R7
        SM
        PLO     RF
        GHI     RB
        STR     R2
        GHI     R7
        SMB
        BNF     DV3
        PHI     R7
        GLO     RF
        PLO     R7
        INC     RD
        BR      DV3
DV2:    GLO     RB
        STR     R2
        GLO     R7
        SM
        PLO     R7
        GHI     RB
        STR     R2
        GHI     R7
        SMB
        PHI     R7
        INC     RD
DV3:    DEC     RC
        GLO     RC
        BNZ     DV1
        SEP     R4
        DW      MA0
        LDI     SREM
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        SEP     R5
HTESTXI: SEP     R4
        DW      I23
        BR      TX0
HTESTXZ: LOAD    RD, 0
TX0:    SEP     R4
        DW      RBD
        SEP     R4
        DW      GX
        LDI     VZ
        PLO     RA
        LDN     RA
        BZ      SAME
        XRI     1
        BZ      TXL
        XRI     3
        LBNZ    T23
        GHI     RB
        PLO     RB
        GHI     RD
        PLO     RD
TXL:    LDI     0
        PHI     RB
        PHI     RD
SAME:   GLO     RB
        STR     R2
        GLO     RD
        XOR
        BNZ     TF0
        GHI     RB
        STR     R2
        GHI     RD
        XOR
        BNZ     TF0
TF1:    LDI     1
        LSKP
TF0:    LDI     0
        PLO     RC
        LDI     STF
        PLO     RA
        GLO     RC
        STR     RA
        SEP     R5
HTESTAI: SEP     R4
        DW      I12
        SEP     R4
        DW      RBD
        SEP     R4
        DW      ACCD
        LBR     SAME
HTESTXY: SEP     R4
        DW      XYD
        LBR     SAME
HTESTGXY: SEP     R4
        DW      XYD
        SEP     R4
        DW      DIFF
        LBDF    TF1
        LBR     TF0
HTESTLXY: SEP     R4
        DW      XYD
        SEP     R4
        DW      DIFF
        LBDF    TF0
        LBR     TF1
HIFTRUEI: LDI     STF
        PLO     RA
        LDN     RA
        LBZ     RETN
HGAL:   SEP     R4
        DW      I12
GOTO:   SEP     R4
        DW      R7D
        LDI     1
        SEP     R4
        DW      INSIDE
        LDI     SPC
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        SEP     R5
HIFFALSEI: LDI     STF
        PLO     RA
        LDN     RA
        LBNZ    RETN
        BR      HGAL
HIFTRUEL: LDI     STF
        PLO     RA
        LDN     RA
        LBZ     RETN
HGTL:   LDI     VB1
        PLO     RA
        LDN     RA
        SEP     R4
        DW      LABEL
        BNF     GOTO
        LDI     1
        LBR     TRAP
HIFFALSEL: LDI     STF
        PLO     RA
        LDN     RA
        LBNZ    RETN
        BR      HGTL
; LABEL: label D -> RD (RF at its second byte); DF = 1: there is none
LABEL:  SHL
        PLO     RF
        LDI     HIGH(LAB)
        ADCI    0
        PHI     RF
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        GHI     RD
        ADI     1
        SEP     R5
HCALL:  LDI     SCSN
        PLO     RA
        LDN     RA
        XRI     16
        BNZ     CL1
        LDI     25
        LBR     TRAP
CL1:    LDN     RA
        SHL
        ADI     CS
        PLO     RF
        LDI     HIGH(VARS)
        PHI     RF
        LDI     SCV
        PLO     RA
        LDA     RF
        STR     RA
        INC     RA
        LDN     RF
        STR     RA
        LDI     SPC + 1
        PLO     RA
        LDN     RA
        STR     RF
        DEC     RA
        DEC     RF
        LDN     RA
        STR     RF
        LDI     SCSN
        PLO     RA
        LDN     RA
        ADI     1
        STR     RA
        BR      HGAL
HRETURN: LDI     VB1
        PLO     RA
        LDN     RA
        LBNZ    T23
        LDI     SCSN
        PLO     RA
        LDN     RA
        BNZ     RT1
        LDI     3
        LBR     TRAP
RT1:    SMI     1
        STR     RA
        SHL
        ADI     CS
        PLO     RA
        SEP     R4
        DW      GETD
        BR      GOTO
HPRINTSTR: SEP     R4
        DW      GX
        SEP     R4
        DW      R7D
        LDI     1
        SEP     R4
        DW      CHKR
PS1:    LDI     1
        SEP     R4
        DW      INSIDE
        LDN     RF
        BZ      PS9
        SEP     R4
        DW      PUTS
        INC     R7
        BR      PS1
PS9:    LDI     VRA + 1
        PLO     RA
        LDN     RA
        STR     R2
        GLO     R7
        SM
        ADI     1
        PLO     RC
        LDI     VRN
        PLO     RA
        GLO     RC
        STR     RA
        SEP     R5
HSEROUT: LDI     SACC + 1
        PLO     RA
        LDN     RA
        BR      PUTS
HSEROUTI: LDI     VB1
        PLO     RA
        LDN     RA
; PUTS: D on the program's screen (OUTB)
PUTS:   ANI     7FH
        PLO     RC
        XRI     0DH
        LBZ     RETN
        XRI     0DH XOR 0AH
        BZ      PUNL
        LDI     SOX             ; the end of a line of 20?
        PLO     RA
        LDN     RA
PU1:    SMI     21
        BDF     PU1
        XRI     0FFH
        BNZ     PU2
        GLO     RC
        STXD
        SEP     R4
        DW      PUNL
        IRX
        LDX
        PLO     RC
PU2:    GLO     RC
        SMI     20H
        BDF     PU3
        LDI     '.'
        PLO     RC
PU3:    LDI     SOX
        PLO     RA
        LDN     RA
        ADI     LOW(OUTB)
        PLO     RF
        LDI     HIGH(OUTB)
        PHI     RF
        GLO     RC
        STR     RF
        LDN     RA
        ADI     1
        STR     RA
        SEP     R5
PUNL:   LDI     SOX             ; the next line
        PLO     RA
        LDI     0
        PLO     RC
PN1:    GLO     RC
        ADI     21
        PLO     RC
        STR     R2
        LDN     RA
        SM
        BDF     PN1
        GLO     RC
        STR     RA
        XRI     84
        LBNZ    RETN
        LDI     63              ; the last: all one up
        STR     RA
        LOAD    RF, OUTB
        LOAD    RD, OUTB + 21
        LDI     63
        PLO     RC
PN2:    LDA     RD
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     PN2
        LDI     21
        PLO     RC
PN3:    LDI     0
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     PN3
        SEP     R5
; SCRCUT: after a step back: OUTB from SOX on: 0
SCRCUT: LDI     SOX
        PLO     RA
        LDN     RA
        PLO     RC
        ADI     LOW(OUTB)
        PLO     RF
        LDI     HIGH(OUTB)
        PHI     RF
SQ1:    GLO     RC
        XRI     84
        LBZ     RETN
        LDI     0
        STR     RF
        INC     RF
        INC     RC
        BR      SQ1
HSERIN: LOAD    RF, KIN
        LDN     RF
        BZ      SI1
        PLO     RD
        LDI     0
        PHI     RD
        STR     RF
        LBR     SA
SI1:    LDI     SWN + OLD0
        PLO     RA
        LDN     RA
        PLO     RC
        LDI     SWN
        PLO     RA
        GLO     RC
        STR     RA
        LDI     VBN + OLD0
        PLO     RA
        SEP     R4
        DW      GETD
        LDI     VBN
        PLO     RA
        SEP     R4
        DW      PUTD
        LDI     SPC + OLD0
        PLO     RA
        SEP     R4
        DW      GETD
        LDI     SPC
        PLO     RA
        SEP     R4
        DW      PUTD
        LDI     SHALT
        PLO     RA
        LDI     2
        STR     RA
        SEP     R5
HHALT:  LDI     SPC + OLD0
        PLO     RA
        SEP     R4
        DW      GETD
        LDI     SPC
        PLO     RA
        SEP     R4
        DW      PUTD
        LDI     SHALT
        PLO     RA
        LDI     1
        STR     RA
        SEP     R5
; ---- those added 2026-12-29
HSUBXI: SEP     R4
        DW      I23
        SEP     R4
        DW      RBD
        SEP     R4
        DW      GX
        SEP     R4
        DW      DIFF
        LBR     SX
HSUBAI: SEP     R4
        DW      I12
        SEP     R4
        DW      RBD
        SEP     R4
        DW      ACCD
        SEP     R4
        DW      DIFF
        LDI     0
        SHLC
        XRI     1
        SEP     R4
        DW      SETCF
        LBR     SA
HCOPYAMA: SEP     R4
        DW      ACCD
        LBR     MA0
HADDAX: SEP     R4
        DW      GX
        SEP     R4
        DW      RBD
        SEP     R4
        DW      ACCD
        BR      AM1
HADDXY: SEP     R4
        DW      XYD
AM1:    SEP     R4
        DW      SUM
        LDI     0
        SHLC
        PLO     RC
        SEP     R4
        DW      MA0
        LDI     SMA + 1
        PLO     RA
        GLO     RC
        STR     RA
        LBR     CF0
HSUBXY: SEP     R4
        DW      XYD
        SEP     R4
        DW      DIFF
        BDF     SB1
        GLO     RD ; (below 0: MA is how much, Carry says so)
        SDI     0
        PLO     RD
        GHI     RD
        SDBI    0
        PHI     RD
        SEP     R4
        DW      MA0
        LBR     CF1
SB1:    SEP     R4
        DW      MA0
        LBR     CF0
HMULTXA: SEP     R4
        DW      GX
        SEP     R4
        DW      RBD
        SEP     R4
        DW      ACCD
        BR      MU0
HMULTXY: SEP     R4
        DW      XYD
MU0:    LOAD    R7, 0 ; RD x RB -> R7 RD
        LDI     16
        PLO     RC
MU1:    GLO     RD
        ANI     1
        ADI     0
        BZ      MU2
        GLO     RB
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     RB
        STR     R2
        GHI     R7
        ADC
        PHI     R7
MU2:    GHI     R7
        SHRC
        PHI     R7
        GLO     R7
        SHRC
        PLO     R7
        GHI     RD
        SHRC
        PHI     RD
        GLO     RD
        SHRC
        PLO     RD
        DEC     RC
        GLO     RC
        BNZ     MU1
        SEP     R4
        DW      MA0
        LDI     SMA
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        LBZ     CF0
        LBR     CF1
; OR, XOR, AND: the 1802's own instruction is put in at LGA and LGB
HOR:    LDI     0F1H
        BR      LG
HXOR:   LDI     0F3H
        BR      LG
HAND:   LDI     0F2H
LG:     PLO     RC
        LOAD    RF, LGA
        GLO     RC
        STR     RF
        LOAD    RF, LGB
        GLO     RC
        STR     RF
        LDI     VZ
        PLO     RA
        LDN     RA
        BZ      LG0
        XRI     1
        LBNZ    T23
        SEP     R4
        DW      I23
        BR      LG1
LG0:    SEP     R4
        DW      ACCD
LG1:    SEP     R4
        DW      RBD
        SEP     R4
        DW      GX
        GLO     RB
        STR     R2
        GLO     RD
LGA:
        OR
        PLO     RD
        GHI     RB
        STR     R2
        GHI     RD
LGB:
        OR
        PHI     RD
        LBR     MA0
HCOPYMX2I: SEP     R4
        DW      GX
        SEP     R4
        DW      R7D
        LDI     2
        SEP     R4
        DW      CHKW
        LDI     VB2
        PLO     RA
        LDA     RA
        STR     RF
        INC     RF
        LDN     RA
        STR     RF
        SEP     R5
HFILLMEMXY: SEP     R4
        DW      GX
        SEP     R4
        DW      R7D
        SEP     R4
        DW      GY
        GLO     R7
        STR     R2
        GLO     RD
        SM
        PLO     RB
        GHI     R7
        STR     R2
        GHI     RD
        SMB
        PHI     RB
        LBNF    RETN
        INC     RB
        SEP     R4
        DW      CHKWB
        LDI     VB2
        PLO     RA
FI1:    LDN     RA
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        BNZ     FI1
        GHI     RB
        LBNZ    FI1
        SEP     R5
HCOPYMXMY: LDI     VB2
        PLO     RA
        LDI     0
        PHI     RB
        LDN     RA
        PLO     RB
        BNZ     MM1
        LDI     1 ; 00: 256
        PHI     RB
MM1:    SEP     R4
        DW      GX
        SEP     R4
        DW      R7D
        GLO     RB
        SEP     R4
        DW      CHKR
        GHI     RF
        PHI     R9
        GLO     RF
        PLO     R9
        SEP     R4
        DW      GY
        SEP     R4
        DW      R7D
        SEP     R4
        DW      CHKWB
MM2:    LDA     R9
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        BNZ     MM2
        GHI     RB
        BNZ     MM2
        SEP     R5
HSERST: LOAD    RF, KIN
        LDN     RF
        LBZ     TF0
        LBR     TF1
; RAND: x ^= x << 7, x ^= x >> 9, x ^= x << 8 (not the firmware's numbers)
RND:    DB      5AH,0A5H
HRAND:  LOAD    RF, RND
        LDA     RF
        PHI     RD
        SHR
        LDN     RF
        PLO     RD
        SHRC
        PLO     RB
        LDI     0
        SHRC
        STR     R2
        GLO     RD
        XOR
        PLO     RD
        GLO     RB
        STR     R2
        GHI     RD
        XOR
        PHI     RD
        SHR
        STR     R2
        GLO     RD
        XOR
        PLO     RD
        STR     RF
        STR     R2
        GHI     RD
        XOR
        PHI     RD
        DEC     RF
        STR     RF
        LBR     SA
; SHIFTBA: x: 0 left 1 left, round 2 right 3 right, round; z: 0 Acc, 1 its low byte, 2 its high one (the byte is put in both halves)
HSHIFTBA: LDI     VX
        PLO     RA
        LDN     RA
        SMI     4
        LBDF    T23
        SEP     R4
        DW      ACCD
        LDI     VZ
        PLO     RA
        LDN     RA
        BZ      SF2
        XRI     1
        BZ      SF1
        XRI     3
        LBNZ    T23
        GHI     RD
        LSKP
SF1:    GLO     RD
        PHI     RD
        PLO     RD
SF2:    LDI     VX
        PLO     RA
        LDN     RA
        SHR
        BNZ     SF4
        BNF     SF3
        GHI     RD
        SHL
SF3:    GLO     RD
        SHLC
        PLO     RD
        PLO     RB
        GHI     RD
        SHLC
        PHI     RD
        BR      SF6
SF4:    BNF     SF5
        GLO     RD
        SHR
SF5:    GHI     RD
        SHRC
        PHI     RD
        PLO     RB
        GLO     RD
        SHRC
        PLO     RD
SF6:    SEP     R4
        DW      SETDF
        LDI     VZ
        PLO     RA
        LDN     RA
        LBZ     SA
        XRI     1
        BZ      SF7
        LDI     SACC
        LSKP
SF7:    LDI     SACC + 1
        PLO     RA
        GLO     RB
        STR     RA
        SEP     R5
HPUSHX: SEP     R4
        DW      GX
        LDI     SSP
        PLO     RA
        LDN     RA
        PLO     RC
        SHL
        BDF     T26
        GLO     RC
        ADI     2
        STR     RA
        GLO     RC
        SEP     R4
        DW      PSRF
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
PP2:    LDI     STOS
        PLO     RA
        LBR     PUTD
T26:    LDI     26
        LBR     TRAP
PSRF:   ADI     LOW(PSTK)
        PLO     RF
        LDI     HIGH(PSTK)
        PHI     RF
        SEP     R5
HPOPX:  LDI     SSP
        PLO     RA
        LDN     RA
        BZ      T26
        SMI     2
        STR     RA
        SEP     R4
        DW      PSRF
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        SEP     R4
        DW      SX
        LDI     SSP
        PLO     RA
        LDN     RA
        LBNZ    PP1
        PHI     RD
        PLO     RD
        LBR     PP2
PP1:    DEC     RF
        DEC     RF
        DEC     RF
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        LBR     PP2
; CVT2DEC: R7 RD, a bit at a time, into DA: twice DA and that bit, in decimal (3 to a digit of 5 or more first)
HCVT2DEC: LOAD    R7, 0
        LDI     VZ
        PLO     RA
        LDN     RA
        BZ      DB0
        XRI     1
        BZ      DB1
        XRI     3
        LBNZ    T23
        SEP     R4
        DW      GX
        BR      DB2
DB0:    SEP     R4
        DW      ACCD
        BR      DB2
DB1:    LDI     SMA
        PLO     RA
        LDA     RA
        PHI     R7
        LDA     RA
        PLO     R7
        SEP     R4
        DW      GETD
DB2:    LDI     SDA
        PLO     RA
        LDI     4
        PLO     RC
DB3:    LDI     0
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     DB3
        LDI     32
        PLO     RB
DB4:    LDI     SDA
        PLO     RA
DB5:    LDN     RA
        ADI     33H
        PLO     RF
        ANI     8
        BNZ     DB6
        GLO     RF
        SMI     3
        PLO     RF
DB6:    GLO     RF
        ANI     80H
        BNZ     DB7
        GLO     RF
        SMI     30H
        PLO     RF
DB7:    GLO     RF
        STR     RA
        INC     RA
        GLO     RA
        XRI     SDA + 4
        BNZ     DB5
        GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     R7
        SHLC
        PLO     R7
        GHI     R7
        SHLC
        PHI     R7
        LDI     4
        PLO     RC
DB8:    DEC     RA
        LDN     RA
        SHLC
        STR     RA
        DEC     RC
        GLO     RC
        BNZ     DB8
        DEC     RB
        GLO     RB
        BNZ     DB4
        LBR     CF0
; OUTDEC: DA's 8 digits, but not the 0s before the first
HOUTDEC: LDI     0
        PHI     RB
        PLO     RB
OD1:    GLO     RB
        SHR
        ADI     SDA
        PLO     RA
        GLO     RB
        ANI     1
        BNZ     OD2
        LDN     RA
        SHR
        SHR
        SHR
        SHR
        BR      OD3
OD2:    LDN     RA
        ANI     0FH
OD3:    PLO     RC
        BNZ     OD4
        GHI     RB
        BNZ     OD4
        GLO     RB
        XRI     7
        BNZ     OD5
OD4:    LDI     1
        PHI     RB
        GLO     RC
        ADI     '0'
        SEP     R4
        DW      PUTS
OD5:    INC     RB
        GLO     RB
        XRI     8
        BNZ     OD1
        SEP     R5
; START: the labels, up to F0 00 00
HSTART: SEP     R4
        DW      NOLAB
        LDI     SPC + OLD0
        PLO     RA
        SEP     R4
        DW      GETD
        SEP     R4
        DW      R7D
HS1:    GHI     R7
        SMI     SBE
        LBDF    HS9
        SEP     R4
        DW      LENG
        LDI     VOP
        PLO     RA
        LDN     RA
        XRI     0F0H
        BNZ     HS2
        INC     RA
        LDA     RA
        BNZ     HS2
        LDN     RA
        LBZ     HS8
HS2:    LDI     VOP
        PLO     RA
        LDN     RA
        XRI     0B3H
        BNZ     HS3
        INC     RA
        LDN     RA
        SHL
        PLO     RF
        LDI     HIGH(LAB)
        ADCI    0
        PHI     RF
        GHI     R7
        STR     RF
        INC     RF
        GLO     R7
        STR     RF
HS3:    LDI     VLEN
        PLO     RA
        LDN     RA
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        LBR     HS1
HS9:    LDI     22
        LBR     TRAP
HS8:    LDI     SPC + OLD0      ; (START's own again)
        PLO     RA
        SEP     R4
        DW      GETD
        SEP     R4
        DW      R7D
        LBR     DECODE

; ==== the screen
FRAME:  LDI     VFLG
        PLO     RA
        LDI     23
        PLO     RC
FR1:    LDI     0
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     FR1
        LDI     VAT
        PLO     RA
        LDI     CNORM
        STR     RA
        LOAD    R8, FRT
        SEP     R4
        DW      PSTR
        LBR     TITLE
FRT:    DB      1BH,'[0m',1BH,'[2J',1BH,'[3;2H',1BH,'[1mPROGRAM',1BH,'[3;37HMACHINE',1BH,'[3;60HREGISTERS'
        DB      1BH,'[13;2HMEMORY',1BH,'[13;37HCALLS GO BACK TO',1BH,'[13;58HSCREEN',1BH,'[0m'
        DB      1BH,'[24;1H',1BH,'[7m Space',1BH,'[0m step ',1BH,'[7m B',1BH,'[0m back ',1BH,'[7m R',1BH,'[0m run ',1BH,'[7m + -',1BH,'[0m speed '
        DB      1BH,'[7m 0',1BH,'[0m restart ',1BH,'[7m L',1BH,'[0m lessons ',1BH,'[7m ?',1BH,'[0m keys ',1BH,'[7m Esc',1BH,'[0m quit',0
HLPT:   DB      1BH,'[0m',1BH,'[13;1H',1BH,'[J'
        DB      ' Space Enter Down Right: a step.  B Up Left: one step back.  R: run, or stop.',0DH,0AH
        DB      ' + -: speed.  0: from the start again.  T: type the lesson again.  L: lessons.',0DH,0AH
        DB      ' M: memory from an address on.  K: a key for the program.  Ctrl-L: draw again.',0DH,0AH,0AH
        DB      ' Green: the instruction, cyan: what it read, yellow: what it changed.',0DH,0AH
        DB      ' Numbers are hexadecimal, but not (these) and the steps.  A key goes on.',0
; TITLE: the top line, the speed
TITLE:  SEP     R4
        DW      AT
        DB      1,1
        LDI     CREV
        SEP     R4
        DW      SETC
        SEP     R4
        DW      TPIN
        DB      ' XRAY  STELLAR  ',0
        LDI     VLES
        PLO     RA
        LDN     RA
        BZ      TI1
        ADI     '0'
        SEP     R4
        DW      TXB
        LDI     ' '
        SEP     R4
        DW      TXB
        LBR     TI2
TI1:    LDI     VLSN
        PLO     RA
        LDN     RA
        LBNZ    TI2
        LOAD    R8, NAMEB
        SEP     R4
        DW      PSTR
        BR      TI3
TI2:    LOAD    R8, TITB
        SEP     R4
        DW      PSTR
TI3:    LDI     ' '
        SEP     R4
        DW      TXB
        SEP     R4
        DW      SETN
        SEP     R4
        DW      AT
        DB      1,58
        SEP     R4
        DW      TPIN
        DB      'Step       Speed ',0
        LDI     VSPD
        PLO     RA
        LDN     RA
        ADI     '0'
        LBR     TXB
DRAW:   SEP     R4
        DW      AT
        DB      1,63
        LDI     SCNT
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      DEC5
        SEP     R4
        DW      LIST
; the fields: those that changed, or are still in colour from before; VFULL: all
        LDI     0
        PLO     R9
DR1:    SEP     R4
        DW      FIELD
        INC     R9
        GLO     R9
        XRI     23
        BNZ     DR1
        SEP     R4
        DW      MEMW
        SEP     R4
        DW      CALLS
        SEP     R4
        DW      OLDI
        SEP     R4
        DW      OUTW
        LDI     VFULL
        PLO     RA
        LDI     0
        STR     RA
        LBR     SETN
; FREC: field R9.0's record: RB.1 its place, RB.0 its bytes, R8.1 R8.0 row and column
FREC:   GLO     R9
        SMI     16
        BDF     FC1
        ADI     16
        SHL
        PHI     RB
        LDI     2
        PLO     RB
        GLO     R9
        ANI     7
        ADI     4
        PHI     R8
        GLO     R9
        ANI     8
        BZ      FC0
        LDI     10
FC0:    ADI     63
        PLO     R8
        SEP     R5
FC1:    SHL
        SHL
        ADI     LOW(FTAB)
        PLO     RF
        LDI     HIGH(FTAB)
        ADCI    0
        PHI     RF
        LDA     RF
        PHI     RB
        LDA     RF
        PLO     RB
        LDA     RF
        PHI     R8
        LDN     RF
        PLO     R8
        SEP     R5
FTAB:   DB      SACC,2,4,43
        DB      SMA,4,5,43
        DB      SREM,2,6,43
        DB      SDA,4,7,43
        DB      STF,1,8,43
        DB      SCF,1,9,43
        DB      STOS,2,10,43
; CHG: DF = 1: field RB changed in the last step
CHG:    GLO     RB
        PLO     RC
        GHI     RB
        PLO     RA
        ADI     OLD0
        PLO     RF
        LDI     HIGH(VARS)
        PHI     RF
CH1:    LDA     RF
        STR     R2
        LDA     RA
        XOR
        BNZ     CH9
        DEC     RC
        GLO     RC
        BNZ     CH1
        SHR
        SEP     R5
CH9:    SMI     0
        SEP     R5
FIELD:  SEP     R4
        DW      FREC
        SEP     R4
        DW      CHG
        LDI     0               ; R9.1: it changed
        SHLC
        PHI     R9
        GLO     R9
        ADI     VFLG
        PLO     RA
        LDN     RA
        STR     R2
        GHI     R9
        STR     RA
        OR
        STR     R2
        LDI     VFULL
        PLO     RA
        LDN     RA
        OR
        LBZ     RETN
        GLO     R9              ; its name, when all is drawn
        SMI     16
        LBDF    FD1
        LDI     VFULL
        PLO     RA
        LDN     RA
        LBZ     FD2
        GLO     R8
        SMI     3
        PLO     R8
        SEP     R4
        DW      ATR8
        GLO     R9
        SEP     R4
        DW      RNAME
        LDI     ' '
        SEP     R4
        DW      TXB
        GLO     R8
        ADI     3
        PLO     R8
        BR      FD3
FD1:    LDI     VFULL
        PLO     RA
        LDN     RA
        BZ      FD2
        LDI     37
        PLO     R8
        SEP     R4
        DW      ATR8
        GLO     R9
        SEP     R4
        DW      FNAME
        SEP     R4
        DW      FREC
FD2:    SEP     R4
        DW      ATR8
FD3:    GHI     R9
        BZ      FD4
        LDI     CYEL
FD4:    SEP     R4
        DW      SETC
        SEP     R4
        DW      FVAL
        SEP     R4
        DW      SETN
        GLO     R9              ; Acc: in decimal too
        XRI     16
        LBNZ    RETN
        LDI     SACC
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      TPIN
        DB      ' (',0
        SEP     R4
        DW      DECN
        SEP     R4
        DW      TPIN
        DB      ')    ',8,8,8,0
        SEP     R5
; FVAL: field RB's value (S or, with RB.1 + OLD0, what it was)
FVAL:   GHI     RB
        ANI     3FH
        XRI     STF
        BZ      FV5
        XRI     STF XOR SCF
        BZ      FV6
        GLO     RB
        PLO     RC
        GHI     RB
        PLO     RA
FV1:    GLO     RC
        STXD
        GLO     RA
        STXD
        LDN     RA
        SEP     R4
        DW      HEX2
        IRX
        LDXA
        PLO     RA
        LDX
        PLO     RC
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     FV1
        SEP     R5
FV5:    GHI     RB
        PLO     RA
        LDN     RA
        BZ      FV5F
        SEP     R4
        DW      TPIN
        DB      'TRUE ',0
        SEP     R5
FV5F:   SEP     R4
        DW      TPIN
        DB      'FALSE',0
        SEP     R5
FV6:    GHI     RB
        PLO     RA
        LDN     RA
        ADI     '0'
        LBR     TXB
; FNAME: field D's name
FNAME:  PLO     RC
        SMI     16
        BNF     RNAMEC
        SHL
        SHL
        SHL
        ADI     LOW(FNT)
        PLO     R8
        LDI     HIGH(FNT)
        ADCI    0
        PHI     R8
        LBR     PSTRK
FNT:    DB      'Acc',0,0,0,0,0
        DB      'MA',0,0,0,0,0,0
        DB      'rem',0,0,0,0,0
        DB      'DA',0,0,0,0,0,0
        DB      'Test',0,0,0,0
        DB      'Carry',0,0,0
        DB      'Stack',0,0,0
RNAMEC: GLO     RC
RNAME:  STXD
        LDI     'R'
        SEP     R4
        DW      TXB
        IRX
        LDX
        LBR     HEX1
; CALLS: where the calls go back to: the last 8, the newest first
CALLS:  LDI     SCSN
        PLO     RA
        LDN     RA
        STR     R2
        LDI     SCSN + OLD0
        PLO     RA
        LDN     RA
        XOR
        BNZ     CA0
        LDI     VFULL
        PLO     RA
        LDN     RA
        LBZ     RETN
CA0:    LDI     14
        PHI     R8
        LDI     37
        PLO     R8
        LDI     SCSN
        PLO     RA
        LDN     RA
        PHI     R9
CA1:    SEP     R4
        DW      ATR8
        GHI     R9
        BZ      CA2
        SMI     1
        PHI     R9
        SHL
        ADI     CS
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      HEX4
        BR      CA3
CA2:    SEP     R4
        DW      TPIN
        DB      '    ',0
CA3:    GHI     R8
        ADI     1
        PHI     R8
        XRI     22
        BNZ     CA1
        SEP     R5
; OUTW: the program's screen, if the step printed
OUTW:   LDI     SOX
        PLO     RA
        LDN     RA
        STR     R2
        LDI     SOX + OLD0
        PLO     RA
        LDN     RA
        XOR
        BNZ     OW0
        LDI     VFULL
        PLO     RA
        LDN     RA
        BNZ     OW0
        LDI     VOP
        PLO     RA
        LDN     RA
        SMI     0C1H
        LBNF    RETN
OW0:    LDI     14
        PHI     R8
        LDI     0
        PHI     R9
OW1:    LDI     58
        PLO     R8
        SEP     R4
        DW      ATR8
        GHI     R8
        STXD
        GHI     R9
        ADI     LOW(OUTB)
        PLO     R8
        LDI     HIGH(OUTB)
        PHI     R8
        LDI     20
        PLO     RC
OW2:    LDN     R8
        BZ      OW3
        INC     R8
        BR      OW4
OW3:    LDI     ' '
OW4:    SEP     R4
        DW      TXBC
        DEC     RC
        GLO     RC
        BNZ     OW2
        IRX
        LDX
        PHI     R8
        GHI     R9
        ADI     21
        PHI     R9
        GHI     R8
        ADI     1
        PHI     R8
        XRI     18
        BNZ     OW1
        SEP     R5
TXBC:   LBR     TXB
; ---- PROGRAM: 8 instructions, the present one in green
LIST:   LDI     VLC             ; R9.1 the row that was
        PLO     RA
        LDN     RA
        PHI     R9
        LDI     0
        PLO     R9
        LDI     VLT
        PLO     RA
LI1:    LDI     SPC             ; in one of them?
        PLO     RA
        LDA     RA
        STR     R2
        GLO     R9
        SHL
        ADI     VLT
        PLO     RA
        LDN     RA
        XOR
        BNZ     LI2
        LDI     SPC + 1
        PLO     RA
        LDN     RA
        STR     R2
        GLO     R9
        SHL
        ADI     VLT + 1
        PLO     RA
        LDN     RA
        XOR
        BZ      LI5
LI2:    INC     R9
        GLO     R9
        XRI     8
        BNZ     LI1
        LDI     SPC             ; no: from here on
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LDI     0
        PLO     R9
LI3:    GLO     R9
        SHL
        ADI     VLT
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        GHI     R7
        SMI     SBE
        BDF     LI4
        SEP     R4
        DW      DECODE
        LDI     VLEN
        PLO     RA
        LDN     RA
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
LI4:    INC     R9
        GLO     R9
        XRI     8
        BNZ     LI3
        LDI     VLC
        PLO     RA
        LDI     0
        STR     RA
        LBR     LI7
LI5:    LDI     VLC
        PLO     RA
        GLO     R9
        STR     RA
        LDI     VFULL
        PLO     RA
        LDN     RA
        LBNZ    LI7
        GLO     R9              ; the one that was, and the new one
        STXD
        GHI     R9
        SMI     8
        BDF     LI6
        ADI     8
        PLO     R9
        SEP     R4
        DW      LROW
LI6:    IRX
        LDX
        PLO     R9
        BR      LROW
LI7:    LDI     0
        PLO     R9
LI8:    SEP     R4
        DW      LROW
        INC     R9
        GLO     R9
        XRI     8
        BNZ     LI8
        SEP     R5
; LROW: row R9.0
LROW:   GLO     R9
        ADI     4
        PHI     R8
        LDI     1
        PLO     R8
        SEP     R4
        DW      ATR8
        GLO     R9
        STXD
        SHL
        ADI     VLT
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LDI     VLC
        PLO     RA
        LDN     RA
        STR     R2
        GLO     R9
        XOR
        BNZ     LR1
        LDI     CGRN
        SEP     R4
        DW      SETC
        LDI     '>'
        LSKP
LR1:    LDI     ' '
        SEP     R4
        DW      TXB
        GHI     R7
        SMI     SBE
        BNF     LR2
        SEP     R4
        DW      TPIN
        DB      '                                  ',0
        BR      LR9
LR2:    SEP     R4
        DW      DECODE
        SEP     R4
        DW      HEX4
        LDI     ' '
        SEP     R4
        DW      TXB
        LDI     0               ; its bytes
        PLO     RB
LR3:    LDI     VLEN
        PLO     RA
        LDN     RA
        STR     R2
        GLO     RB
        SM
        BDF     LR4
        GLO     RB
        ADI     VOP
        PLO     RA
        LDN     RA
        SEP     R4
        DW      HEX2
        BR      LR5
LR4:    SEP     R4
        DW      TPIN
        DB      '  ',0
LR5:    LDI     ' '             ; a space after each byte
        SEP     R4
        DW      TXB
        INC     RB
        GLO     RB
        XRI     4
        BNZ     LR3
        SEP     R4
        DW      TPIN
        DB      '                 ',1BH,'[17D',0
        SEP     R4
        DW      INSTR
LR9:    SEP     R4
        DW      SETN
        IRX
        LDX
        PLO     R9
        SEP     R5
; INSTR: the instruction DECODE has looked at, as text
INSTR:  LDI     VENT
        PLO     RA
        LDA     RA
        BNZ     IS1
        SEP     R4
        DW      TPIN
        DB      '? not in XRAY',0
        SEP     R5
IS1:    PHI     RF
        LDN     RA
        PLO     RF
        LDI     VOP
        PLO     RA
        LDN     RA
        XRI     0F0H
        BNZ     IS2
        SEP     R4
        DW      TPIN
        DB      'BRK',0
        SEP     R5
IS2:    GLO     RF
        ADI     4
        PLO     R8
        GHI     RF
        ADCI    0
        PHI     R8
        LDI     8
        PLO     RC
IS3:    LDN     R8
        XRI     ' '
        BZ      IS4
        LDA     R8
        SEP     R4
        DW      TXB
        DEC     RC
        GLO     RC
        LBNZ    IS3
IS4:    LDI     ' '
        SEP     R4
        DW      TXB
        LOAD    R8, KT          ; its operands' text: the kind's
        LDI     VKIND
        PLO     RA
        LDN     RA
        ANI     0FH
        PLO     RC
IS5:    GLO     RC
        BZ      TMPL
IS6:    LDA     R8
        BNZ     IS6
        DEC     RC
        BR      IS5
; TMPL: the text at R8, with codes: 1 Rx  2 Ry  3 Rz  4 Acc / MA / DA (z)  5 which half (z)  6 bytes 2-3  7 x, a number  8 b2  9 bytes 1-2
;   0AH Acc (z = 0) or bytes 2-3  0BH where label b1 is  0CH b1  0DH Acc, MA or Rx (z)  0EH b1 as a character  0FH z, a number  10H what a branch did
TMPL:   LDA     R8
        LBZ     RETN
        PLO     RC
        SMI     20H
        LBDF    TM9
        GLO     RC
        SMI     11
        BDF     TM1
        GLO     RC
        SMI     4
        BDF     TM0
        GLO     RC
        ADI     VX - 1
        PLO     RA
        LDN     RA
        SEP     R4
        DW      RNAME
        BR      TMPL
TM0:    BZ      TMA
        SMI     1
        BZ      TMH
        SMI     1
        BZ      TM23
        SMI     1
        BZ      TMX
        SMI     1
        BZ      TMN
        SMI     2
        BZ      TMAI
        LDI     VB1
        PLO     RA
        BR      TM24
TM23:   LDI     VB2
        PLO     RA
TM24:   LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      HEX4
        BR      TMPL
TMAI:   LDI     VZ
        PLO     RA
        LDN     RA
        BNZ     TM23
        BR      TMA
TMN:    LDI     VB2
        LBR     TMB1
TMX:    LDI     VX
        PLO     RA
TMX1:   LDN     RA
        SEP     R4
        DW      HEX1
        BR      TMPL
TMA:    LDI     VZ
        PLO     RA
        LDN     RA
        BZ      TMA0
        SMI     1
        BZ      TMA1
        LDI     19
        BR      TMA2
TMA0:   LDI     16
        BR      TMA2
TMA1:   LDI     17
TMA2:   PLO     RC
        GHI     R8
        STXD
        GLO     R8
        STXD
        GLO     RC
        SEP     R4
        DW      FNAME
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
        BR      TMPL
TMH:    LDI     VZ
        PLO     RA
        LDN     RA
        BZ      TMPL
        XRI     1
        BZ      TMH1
        SEP     R4
        DW      TPIN
        DB      ' (high byte)',0
        BR      TMPL
TMH1:   SEP     R4
        DW      TPIN
        DB      ' (low byte)',0
        BR      TMPL
TM1:    LBZ     TML
        SMI     1
        LBZ     TMB
        SMI     1
        LBZ     TMS
        SMI     1
        LBZ     TMC
        SMI     1
        LBZ     TMZ
        LDI     STF + OLD0      ; 10H
        PLO     RA
        LDN     RA
        LBZ     TMF
        SEP     R4
        DW      TPIN
        DB      'the Test is TRUE: ',0
        BR      TMF1
TMF:    SEP     R4
        DW      TPIN
        DB      'the Test is FALSE: ',0
TMF1:   SEP     R4
        DW      WENT
        BDF     TMF2
        SEP     R4
        DW      TPIN
        DB      'just go on',0
        LBR     TMPL
TMF2:   SEP     R4
        DW      TPIN
        DB      'so go there',0
        LBR     TMPL
TMS:    LDI     VZ
        PLO     RA
        LDN     RA
        XRI     2
        LBNZ    TMA
        LDI     VX
        PLO     RA
        LDN     RA
        SEP     R4
        DW      RNAME
        LBR     TMPL
TMZ:    LDI     VZ
        PLO     RA
        LBR     TMX1
TMB:    LDI     VB1
TMB1:   PLO     RA
        LDN     RA
        SEP     R4
        DW      HEX2
        LBR     TMPL
TMC:    LDI     VB1
        PLO     RA
        LDN     RA
        SMI     21H
        LBNF    TMPL
        LDN     RA
        SMI     7FH
        LBDF    TMPL
        LDI     ' '
        SEP     R4
        DW      TXB
        LDI     27H
        SEP     R4
        DW      TXB
        LDI     VB1
        PLO     RA
        LDN     RA
        SEP     R4
        DW      TXB
        LDI     27H
        SEP     R4
        DW      TXB
        LBR     TMPL
TML:    LDI     VB1
        PLO     RA
        LDN     RA
        SEP     R4
        DW      LABEL
        LBDF    TMPL
        SEP     R4
        DW      R7D
        LDI     '>'
        SEP     R4
        DW      TXB
        SEP     R4
        DW      HEX4
        LBR     TMPL
TM9:    GLO     RC
        SEP     R4
        DW      TXB
        LBR     TMPL
; WENT: DF = 1: the last step went somewhere else than the next instruction. (DECODE's VLEN is its)
WENT:   LDI     SPC + OLD0 + 1
        PLO     RA
        LDN     RA
        STR     R2
        LDI     VLEN
        PLO     RA
        LDN     RA
        ADD
        PLO     RC
        LDI     SPC + OLD0
        PLO     RA
        LDN     RA
        ADCI    0
        STR     R2
        LDI     SPC
        PLO     RA
        LDA     RA
        XOR
        LBNZ    CH9
        GLO     RC
        STR     R2
        LDN     RA
        XOR
        LBNZ    CH9
        SHR
        SEP     R5
; ---- MEMORY: 64 bytes; it moves to what is read or written
MEMW:   LDI     SWN
        PLO     RA
        LDN     RA
        BNZ     MW1
        LDI     VRN
        PLO     RA
        LDN     RA
        BZ      MW3
MW1:    INC     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      INWIN
        BNF     MW2
        LDI     VMB
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        ANI     0C0H
        STR     RA
        LBR     MEMALL
MW3:    
MW2:    LDI     VFULL
        PLO     RA
        LDN     RA
        LBNZ    MEMALL
        LDI     VPR             ; those in colour before
        PLO     RA
        SEP     R4
        DW      CELLS
        LDI     VPR + 3
        PLO     RA
        SEP     R4
        DW      CELLS
        LDI     VRN
        PLO     RA
        SEP     R4
        DW      CELLS
        LDI     SWN
        PLO     RA
        SEP     R4
        DW      CELLS
        BR      MKEEP
MEMALL: LDI     14
        PHI     R8
        LDI     VMB
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
MA1:    LDI     2
        PLO     R8
        SEP     R4
        DW      ATR8
        SEP     R4
        DW      HEX4
        LDI     8
        PLO     RB
MA2:    LDI     ' '
        SEP     R4
        DW      TXB
        SEP     R4
        DW      CELLV
        INC     R7
        DEC     RB
        GLO     RB
        BNZ     MA2
        GHI     R8
        ADI     1
        PHI     R8
        XRI     22
        BNZ     MA1
MKEEP:  LDI     VRN
        PLO     RA
        LDA     RA
        PLO     RB
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LDI     VPR
        PLO     RA
        SEP     R4
        DW      MK1
        LDI     SWN
        PLO     RA
        LDA     RA
        PLO     RB
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LDI     VPR + 3
        PLO     RA
MK1:    GLO     RB
        STR     RA
        INC     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        SEP     R5
; INWIN: R7 in the window? DF = 0: yes, D its place there
INWIN:  LDI     VMB + 1
        PLO     RA
        LDN     RA
        STR     R2
        GLO     R7
        SM
        PLO     RC
        DEC     RA
        LDN     RA
        STR     R2
        GHI     R7
        SMB
        LBNZ    CH9
        GLO     RC
        SMI     40H
        GLO     RC
        SEP     R5
; CELLS: the cells of the bytes RA tells (how many, where) drawn
CELLS:  LDA     RA
        LBZ     RETN
        PLO     RB
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
CE1:    SEP     R4
        DW      INWIN
        BDF     CE2
        PLO     RC
        SHR
        SHR
        SHR
        ADI     14
        PHI     R8
        GLO     RC
        ANI     7
        STR     R2
        SHL
        ADD
        ADI     7
        PLO     R8
        SEP     R4
        DW      ATR8
        SEP     R4
        DW      CELLV
CE2:    INC     R7
        DEC     RB
        GLO     RB
        BNZ     CE1
        SEP     R5
; CELLV: the byte at R7 in its colour
CELLV:  LDI     SWN
        PLO     RA
        SEP     R4
        DW      HIT
        BNF     CV1
        LDI     CYEL
        BR      CV3
CV1:    LDI     VRN
        PLO     RA
        SEP     R4
        DW      HIT
        BNF     CV2
        LDI     CCYN
        BR      CV3
CV2:    LDI     CNORM
CV3:    SEP     R4
        DW      SETC
        GHI     R7
        ADI     SBHI
        PHI     RF
        GLO     R7
        PLO     RF
        LDN     RF
        SEP     R4
        DW      HEX2
        LBR     SETN
; HIT: R7 among the bytes RA tells? DF = 1: yes
HIT:    LDA     RA
        PLO     RC
        INC     RA
        LDN     RA
        STR     R2
        GLO     R7
        SM
        PLO     RF
        DEC     RA
        LDN     RA
        STR     R2
        GHI     R7
        SMB
        BNZ     HI9
        GLO     RC
        STR     R2
        GLO     RF
        SM
        BDF     HI9
        SMI     0
        SEP     R5
HI9:    LDI     0
        SHR
        SEP     R5
; ---- the step in words: rows 22, 23
SAID:   SEP     R4
        DW      AT
        DB      23,1
        SEP     R4
        DW      TPIN
        DB      1BH,'[K',1BH,'[22;1H',1BH,'[K ',0
        LDI     VERR
        PLO     RA
        LDN     RA
        LBNZ    SDE
        LDI     SHALT
        PLO     RA
        LDN     RA
        XRI     2
        LBZ     SDK
        LDI     SCNT
        PLO     RA
        LDA     RA
        BNZ     SD1
        LDN     RA
        BNZ     SD1
        SEP     R4
        DW      TPIN
        DB      'Ready. Space: the first instruction.',0
        SEP     R5
SD1:    SEP     R4
        DW      OLDI
        LDI     CBLD
        SEP     R4
        DW      SETC
        SEP     R4
        DW      INSTR
        SEP     R4
        DW      SETN
        SEP     R4
        DW      TPIN
        DB      ': ',0
        LOAD    R8, WORDS ; its words: as many texts on as its record is from OPT
        LOAD    RF, OPT
        LDI     VENT + 1
        PLO     RA
SD7:    GLO     RF
        STR     R2
        LDN     RA
        XOR
        BNZ     SD8
        GHI     RF
        STR     R2
        DEC     RA
        LDA     RA
        XOR
        BZ      SD9
SD8:    LDA     R8
        BNZ     SD8
        GLO     RF
        ADI     12
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        BR      SD7
SD9:    SEP     R4
        DW      TMPL
        SEP     R4
        DW      AT
        DB      23,2
        LDI     SHALT
        PLO     RA
        LDN     RA
        BZ      SD2
        SEP     R4
        DW      TPIN
        DB      'The program has ended.  0: from the start again.',0
        SEP     R5
SD2:    LDI     0               ; what changed
        PLO     R9
SD3:    SEP     R4
        DW      FREC
        SEP     R4
        DW      CHG
        LBNF    SD4
        GLO     R9
        SEP     R4
        DW      FNAME
        SEP     R4
        DW      TPIN
        DB      ' was ',0
        GHI     RB
        ADI     OLD0
        PHI     RB
        SEP     R4
        DW      FVAL
        SEP     R4
        DW      TPIN
        DB      ', now ',0
        GHI     RB
        SMI     OLD0
        PHI     RB
        SEP     R4
        DW      FVAL
        SEP     R4
        DW      TPIN
        DB      '. ',0
SD4:    INC     R9
        GLO     R9
        XRI     23
        LBNZ    SD3
        LDI     SWN
        PLO     RA
        LDN     RA
        BZ      SD5
        SMI     9
        BNF     SD5A
        LDI     0FFH
SD5A:   ADI     9
        PLO     RB
        INC     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      TPIN
        DB      'Memory ',0
        SEP     R4
        DW      HEX4
        SEP     R4
        DW      TPIN
        DB      ' is now ',0
        GHI     R7
        ADI     SBHI
        PHI     R8
        GLO     R7
        PLO     R8
SD6:    LDA     R8
        SEP     R4
        DW      HEX2
        DEC     RB
        GLO     RB
        BNZ     SD6
        SEP     R4
        DW      TPIN
        DB      '. ',0
SD5:    LDI     VOP
        PLO     RA
        LDN     RA
        XRI     0CDH
        LBZ     RETN
        SEP     R4
        DW      WENT
        LBNF    RETN
        SEP     R4
        DW      TPIN
        DB      'Next: ',0
        LDI     SPC
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LBR     HEX4
SDK:    LDI     CYEL
        SEP     R4
        DW      SETC
        SEP     R4
        DW      TPIN
        DB      'SERIN: the program waits for a key. Press one for it.',0
        LBR     SETN
SDE:    LDI     CRED
        SEP     R4
        DW      SETC
        SEP     R4
        DW      TPIN
        DB      'Stopped at ',0
        LDI     SPC
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      HEX4
        SEP     R4
        DW      SETN
        SEP     R4
        DW      TPIN
        DB      ': ',0
        LOAD    R8, ERRT        ; its message: (number, text, 0) ...
SE1:    LDN     R8
        LBZ     RETN
        STR     R2
        LDI     VERR
        PLO     RA
        LDN     RA
        XOR
        INC     R8
        LBZ     PSTRK
SE2:    LDA     R8
        BNZ     SE2
        BR      SE1
; OLDI: DECODE of the instruction just done
OLDI:   LDI     SPC + OLD0
        PLO     RA
        SEP     R4
        DW      GETD
        SEP     R4
        DW      R7D
        LBR     DECODE
ERRT:   DB      1,'there is no label with that number.',0
        DB      3,'RETURN, but no CALL.',0
        DB      7,'a number cannot be divided by 0.',0
        DB      12,'too many bytes for it, or none.',0
        DB      20,'an address outside the 3 KB (0000-0BFF).',0
        DB      21,'XRAY does not have this opcode (it has 67 of the 196).',0
        DB      22,'no F0 00 00 at the end, in the 3 KB.',0
        DB      23,'XRAY does not have this form of the instruction.',0
        DB      24,'XRAY only has addresses from the start (20 01).',0
        DB      25,'16 CALLs deep, and no RETURN.',0
        DB      26,'POPX with nothing pushed, or 64 PUSHXs deep.',0,0

; ==== the terminal
CRLF:   SEP     R4
        DW      TPIN
        DB      0DH,0AH,0
        SEP     R5
; TPIN: the text after the call. PSTR: the one at R8
TPIN:   LDA     R6
        LBZ     RETN
        SEP     R4
        DW      TXB
        BR      TPIN
PSTRK:  
PSTR:   LDA     R8
        LBZ     RETN
        SEP     R4
        DW      TXB
        BR      PSTR
; AT: the cursor to the row and column after the call; ATR8: to R8.1, R8.0
AT:     LDA     R6
        PHI     R8
        LDA     R6
        PLO     R8
ATR8:   LDI     1BH
        SEP     R4
        DW      TXB
        LDI     '['
        SEP     R4
        DW      TXB
        GHI     R8
        SEP     R4
        DW      DEC2
        LDI     ';'
        SEP     R4
        DW      TXB
        GLO     R8
        SEP     R4
        DW      DEC2
        LDI     'H'
        LBR     TXB
; DEC2: D, 0-99, in decimal. (RC)
DEC2:   PLO     RC
        LDI     '0'
        PHI     RC
D21:    GLO     RC
        SMI     10
        BNF     D22
        PLO     RC
        GHI     RC
        ADI     1
        PHI     RC
        BR      D21
D22:    GHI     RC
        XRI     '0'
        LBZ     D23
        GHI     RC
        SEP     R4
        DW      TXB
D23:    GLO     RC
        ADI     '0'
        LBR     TXB
; HEX4: R7. HEX2, HEX1: D
HEX4:   GHI     R7
        SEP     R4
        DW      HEX2
        GLO     R7
HEX2:   STXD
        SHR
        SHR
        SHR
        SHR
        SEP     R4
        DW      HEX1
        IRX
        LDX
HEX1:   ANI     0FH
        SMI     10
        BNF     HE1
        ADI     7
HE1:    ADI     3AH
        LBR     TXB
; DECN: R7 in decimal; DEC5: 5 wide. (R7 RB RC used)
DECN:   LDI     0
        LSKP
DEC5:   LDI     ' '
        PHI     RC
        LOAD    R8, P10
DN1:    LDI     '0'
        PLO     RC
DN2:    INC     R8
        LDN     R8
        STR     R2
        GLO     R7
        SM
        PLO     RB
        DEC     R8
        LDN     R8
        STR     R2
        GHI     R7
        SMB
        BNF     DN3
        PHI     R7
        GLO     RB
        PLO     R7
        INC     RC
        BR      DN2
DN3:    INC     R8
        LDA     R8
        XRI     1
        BZ      DN5
        GLO     RC
        XRI     '0'
        BNZ     DN4
        GHI     RC
        BZ      DN1
        XRI     ' '
        BNZ     DN4A
        LDI     ' '
        SEP     R4
        DW      TXB
        BR      DN1
DN4:    LDI     '0'
        PHI     RC
DN4A:   GLO     RC
        SEP     R4
        DW      TXB
        BR      DN1
DN5:    GLO     RC
        LBR     TXB
P10:    DW      10000,1000,100,10,1
; SETC: colour D, if it is not in force
SETN:   LDI     CNORM
SETC:   PLO     RC
        LDI     VAT
        PLO     RA
        LDN     RA
        STR     R2
        GLO     RC
        XOR
        LBZ     RETN
        GLO     RC
        STR     RA
        SEP     R4
        DW      TPIN
        DB      1BH,'[0',0
        GLO     RC
        SHL
        SHL
        SHL
        ADI     LOW(SGRT)
        PLO     RC
        LDI     HIGH(SGRT)
        ADCI    0
        PHI     RC
SG1:    LDA     RC
        BZ      SG2
        SEP     R4
        DW      TXB
        BR      SG1
SG2:    LDI     'm'
        LBR     TXB
SGRT:   DB      0,0,0,0,0,0,0,0
        DB      ';1;32',0,0,0
        DB      ';4;36',0,0,0
        DB      ';33;7',0,0,0
        DB      ';7',0,0,0,0,0,0
        DB      ';1',0,0,0,0,0,0
        DB      ';1;31',0,0,0
; ==== the opcodes: number, kind (its high half: which nibbles are x, y, z: DECODE; its low half: KT's text), routine, name
NOPT    EQU     67
OPT:    
        DB      0CDH,0
        DW      HSTART
        DB      'START   '
        DB      011H,1
        DW      HLOADXI
        DB      'LOADXI  '
        DB      010H,3
        DW      HLOADAI
        DB      'LOADAI  '
        DB      021H,8
        DW      HCOPYAX
        DB      'COPYAX  '
        DB      022H,9
        DW      HCOPYXA
        DB      'COPYXA  '
        DB      023H,36
        DW      HCOPYXY
        DB      'COPYXY  '
        DB      025H,0
        DW      HCOPYMAA
        DB      'COPYMAA '
        DB      027H,0
        DW      HCOPYREMA
        DB      'COPYREMA'
        DB      02EH,1
        DW      HREADIDX
        DB      'READIDX '
        DB      02FH,1
        DW      HWRITEIDX
        DB      'WRITEIDX'
        DB      039H,42
        DW      HCOPYMXY
        DB      'COPYMXY '
        DB      03AH,42
        DW      HCOPYXMY
        DB      'COPYXMY '
        DB      035H,59
        DW      HCOPYIMXA
        DB      'COPYIMXA'
        DB      020H,7
        DW      HMEMMODE
        DB      'MEMMODE '
        DB      042H,2
        DW      HINCX
        DB      'INCX    '
        DB      043H,2
        DW      HDECX
        DB      'DECX    '
        DB      052H,1
        DW      HADDXI
        DB      'ADDXI   '
        DB      050H,21
        DW      HADDXYZ
        DB      'ADDXYZ  '
        DB      051H,21
        DW      HSUBXYZ
        DB      'SUBXYZ  '
        DB      04EH,3
        DW      HADDAI
        DB      'ADDAI   '
        DB      04DH,20
        DW      HDIVXY
        DB      'DIVXY   '
        DB      086H,1
        DW      HTESTXI
        DB      'TESTXI  '
        DB      08CH,2
        DW      HTESTXZ
        DB      'TESTXZ  '
        DB      081H,3
        DW      HTESTAI
        DB      'TESTAI  '
        DB      087H,20
        DW      HTESTXY
        DB      'TESTXY  '
        DB      089H,20
        DW      HTESTLXY
        DB      'TESTLXY '
        DB      088H,20
        DW      HTESTGXY
        DB      'TESTGXY '
        DB      0A0H,3
        DW      HIFTRUEI
        DB      'IFTRUEI '
        DB      0A1H,3
        DW      HIFFALSEI
        DB      'IFFALSEI'
        DB      0A2H,6
        DW      HIFTRUEL
        DB      'IFTRUEL '
        DB      0A3H,6
        DW      HIFFALSEL
        DB      'IFFALSEL'
        DB      0B0H,3
        DW      HGAL
        DB      'GAL     '
        DB      0B4H,6
        DW      HGTL
        DB      'GTL     '
        DB      0B3H,7
        DW      HLBL
        DB      'LBL     '
        DB      0BDH,3
        DW      HCALL
        DB      'CALL    '
        DB      0BEH,7
        DW      HRETURN
        DB      'RETURN  '
        DB      0C1H,2
        DW      HPRINTSTR
        DB      'PRINTSTR'
        DB      0C9H,0
        DW      HSEROUT
        DB      'SEROUT  '
        DB      0CAH,12
        DW      HSEROUTI
        DB      'SEROUTI '
        DB      0CBH,0
        DW      HSERIN
        DB      'SERIN   '
        DB      0C4H,0
        DW      HNOP
        DB      'NOP     '
        DB      000H,0
        DW      HHALT
        DB      'HALT    '
        DB      024H,0
        DW      HCOPYAMA
        DB      'COPYAMA '
        DB      036H,59
        DW      HCOPYIAMX
        DB      'COPYIAMX'
        DB      032H,1
        DW      HCOPYMX2I
        DB      'COPYMX2I'
        DB      03BH,29
        DW      HCOPYMXMY
        DB      'COPYMXMY'
        DB      0FBH,29
        DW      HFILLMEMXY
        DB      'FILLMEMX'
        DB      053H,1
        DW      HSUBXI
        DB      'SUBXI   '
        DB      04FH,3
        DW      HSUBAI
        DB      'SUBAI   '
        DB      044H,20
        DW      HADDXY
        DB      'ADDXY   '
        DB      045H,20
        DW      HSUBXY
        DB      'SUBXY   '
        DB      046H,2
        DW      HADDAX
        DB      'ADDAX   '
        DB      04AH,20
        DW      HMULTXY
        DB      'MULTXY  '
        DB      049H,2
        DW      HMULTXA
        DB      'MULTXA  '
        DB      063H,15
        DW      HOR
        DB      'OR      '
        DB      064H,15
        DW      HXOR
        DB      'XOR     '
        DB      065H,15
        DW      HAND
        DB      'AND     '
        DB      060H,7
        DW      HSHIFTBA
        DB      'SHIFTBA '
        DB      06BH,14
        DW      HCVT2DEC
        DB      'CVT2DEC '
        DB      06EH,0
        DW      HOUTDEC
        DB      'OUTDEC  '
        DB      072H,2
        DW      HPUSHX
        DB      'PUSHX   '
        DB      073H,2
        DW      HPOPX
        DB      'POPX    '
        DB      0C0H,7
        DW      HNOP
        DB      'DLYI    '
        DB      0C3H,0
        DW      HRAND
        DB      'RAND    '
        DB      0C7H,7
        DW      HNOP
        DB      'SETMULTI'
        DB      0CCH,0
        DW      HSERST
        DB      'SERST   '
        DB      0F2H,7
        DW      HNOP
        DB      'SETSIZE '
; the words, in the same order
WORDS:  
        DB      'look through the program for its labels, up to F0 00 00',0
        DB      'put the number ',6,' in ',1,5,0
        DB      'put the number ',9,' in Acc',0
        DB      'copy ',4,' to ',1,0
        DB      'copy ',1,' to ',4,0
        DB      'copy ',1,' to ',2,5,0
        DB      'copy MA (its low 16 bits) to Acc',0
        DB      'copy the remainder to Acc',0
        DB      'Acc = the byte at ',6,' + ',1,0
        DB      'the byte at ',6,' + ',1,' = Acc (its low byte)',0
        DB      'copy ',15,' byte(s) of memory, where ',1,' points, to ',2,0
        DB      'copy ',15,' byte(s) of ',1,' to memory, where ',2,' points',0
        DB      'copy ',7,' byte(s) of memory, where ',2,' points, to ',4,0
        DB      'addresses count from the start of the program',0
        DB      'add 1 to ',1,0
        DB      'take 1 from ',1,0
        DB      'add ',6,' to ',1,0
        DB      3,' = ',1,' + ',2,0
        DB      3,' = ',1,' - ',2,0
        DB      'add ',9,' to Acc',0
        DB      1,' / ',2,': the answer in MA, what is left over in rem',0
        DB      'is ',1,' = ',6,5,'?',0
        DB      'is ',1,' = 0',5,'?',0
        DB      'is Acc = ',9,'?',0
        DB      'is ',1,' = ',2,'?',0
        DB      'is ',1,' less than ',2,'?',0
        DB      'is ',1,' as big as ',2,', or bigger?',0
        DB      16,0
        DB      16,0
        DB      16,0
        DB      16,0
        DB      'go to ',9,0
        DB      'go to label ',12,0
        DB      'label ',12,' is here. Nothing to do',0
        DB      'go to ',9,', and remember the way back',0
        DB      'back to just after the last CALL',0
        DB      'print the text ',1,' points at, up to a 00',0
        DB      'print the character in Acc',0
        DB      'print this character',0
        DB      'wait for a key: its code goes to Acc',0
        DB      'do nothing',0
        DB      'the end',0
        DB      'copy Acc to MA',0
        DB      'copy ',7,' byte(s) of ',4,' to memory, where ',2,' points',0
        DB      'put the bytes ',6,' in memory, where ',1,' points',0
        DB      'copy ',8,' bytes of memory from where ',1,' points to where ',2,' does',0
        DB      'fill memory with ',8,', from where ',1,' points to where ',2,' does',0
        DB      'take ',6,' from ',1,0
        DB      'take ',9,' from Acc',0
        DB      'MA = ',1,' + ',2,0
        DB      'MA = ',1,' - ',2,' (Carry: it was below 0)',0
        DB      'MA = Acc + ',1,0
        DB      'MA = ',1,' x ',2,0
        DB      'MA = ',1,' x Acc',0
        DB      'MA = ',1,' OR ',0AH,', bit by bit',0
        DB      'MA = ',1,' XOR ',0AH,', bit by bit',0
        DB      'MA = ',1,' AND ',0AH,', bit by bit',0
        DB      'move the bits of Acc by one',5,'. 0 1: left. 2 3: right. 1 3: round',0
        DB      'write ',0DH,' in decimal, in DA',0
        DB      'print the decimal number in DA',0
        DB      'put ',1,' on the stack',0
        DB      'take the top of the stack into ',1,0
        DB      'wait a moment',0
        DB      'put a random number in Acc',0
        DB      '01: take turns with other machines. XRAY has one',0
        DB      'is a key waiting? (K: give it one)',0
        DB      'more memory for the program. XRAY has 3 KB',0
; the operands' texts
KT:     
        DB      0
        DB      1,' ',6,0
        DB      1,0
        DB      9,0
        DB      1,' ',2,0
        DB      1,' ',2,' ',3,0
        DB      12,11,0
        DB      12,0
        DB      4,' ',1,0
        DB      1,' ',4,0
        DB      15,' ',1,' ',2,0
        DB      7,' ',4,' ',2,0
        DB      12,14,0
        DB      1,' ',2,' ',8,0
        DB      0DH,0
        DB      1,' ',0AH,0
; how long each of STELLAR's opcodes is (START and the listing), two to a byte; 5 LOADZAI, 6 OR XOR AND, 7 TESTMXI: it depends on the operand
LENT:   
        DB      012H,022H,022H,022H,021H,021H,022H,022H
        DB      034H,051H,021H,022H,022H,021H,011H,011H
        DB      022H,023H,011H,011H,021H,011H,011H,044H
        DB      023H,042H,023H,033H,033H,033H,032H,011H
        DB      011H,022H,022H,022H,022H,022H,022H,033H
        DB      033H,044H,033H,022H,022H,022H,021H,011H
        DB      022H,026H,066H,011H,011H,022H,012H,011H
        DB      022H,022H,022H,022H,011H,011H,011H,011H
        DB      023H,021H,022H,042H,022H,022H,022H,011H
        DB      021H,011H,022H,022H,012H,022H,037H,023H
        DB      033H,022H,033H,022H,033H,022H,011H,011H
        DB      032H,022H,024H,034H,033H,042H,023H,021H
        DB      022H,021H,011H,012H,021H,021H,011H,022H
        DB      022H,023H,033H,033H,022H,022H,042H,033H
        DB      011H,011H,011H,011H,011H,011H,011H,011H
        DB      013H,021H,011H,021H,011H,023H,032H,012H
LETT:   DB      'A',KUP,'B',KDN,'C',KRT,'D',KLT,0
DIGT:   DB      0
        INCL    "ttykey.inc"
REND    EQU     $               ; ---- to here it stays in memory; the rest only starts it, and is in the program's 3 KB
START:  LOAD    RD, K_STAMP
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLDK
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLDK
        SEP     R4
        DW      KS_MNTCHK
        SEP     R4
        DW      RAV
        LDI     0
        PLO     RA
ST1:    LDI     0
        STR     RA
        INC     RA
        GLO     RA
        BNZ     ST1
        SEP     R4
        DW      RAV
        LDI     VSPD
        PLO     RA
        LDI     5
        STR     RA
        SEP     R4              ; the machine's name: STELLAR
        DW      K_SKIPSP
        LOAD    R8, NSTL
ST2:    LDN     R8
        BZ      ST3
        STR     R2
        LDN     RF
        ANI     0DFH
        XOR
        BNZ     NOMACH
        INC     R8
        INC     RF
        BR      ST2
ST3:    LDN     RF
        BZ      ST4
        XRI     ' '
        BNZ     NOMACH
ST4:    SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     MENU
        SMI     '1'
        BNF     ST5
        SMI     9
        BDF     ST5
        INC     RF
        LDN     RF
        DEC     RF
        BZ      ST4A
        XRI     ' '
        BNZ     ST5
ST4A:   LDN     RF
        SMI     '0'
        LBR     PICK
ST5:    LOAD    R8, NAMEB       ; a file's name -> NAMEB. RC.1 = the last 3 letters are LSN
        LDI     60
        PLO     RC
        LDI     0
        PHI     RC
ST6:    LDN     RF
        BZ      ST7
        XRI     ' '
        BZ      ST7
        LDA     RF
        STR     R8
        INC     R8
        DEC     RC
        GLO     RC
        BNZ     ST6
ST7:    LDI     0
        STR     R8
        LOAD    RD, NLSN
ST8:    LDN     RD
        BZ      ST9
        DEC     R8
        STR     R2
        LDN     R8
        ANI     0DFH
        XOR
        BNZ     ST10
        INC     RD
        BR      ST8
ST9:    LDI     VLSN
        PLO     RA
        LDI     1
        STR     RA
ST10:   LDI     0
        LBR     PICK
NSTL:   DB      'STELLAR',0
NLSN:   DB      'NSL',0
NOMACH: SEP     R4
        DW      K_PIN
        DB      'XRAY -m STELLAR: the other machine it has (XRAY alone: the 1802).',0DH,0AH,0
        LBR     FAIL
OLDK:   SEP     R4
        DW      K_PIN
        DB      'XRAYSTL is for another version of LTOS.',0DH,0AH,0
        LBR     FAIL
PEND    EQU     $
        END
