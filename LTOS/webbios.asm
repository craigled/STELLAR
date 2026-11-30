; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; webbios.asm - a stand-in for the Elf2K ROM ($8000-$FFFF), so LTOS can run on the web without Spare Time
; Gizmos' ROM (theirs, not ours to publish). Our own code: only the BIOS calls LTOS and its programs use,
; at the ROM's addresses, with the ROM's register rules (each checked against the real ROM in the simulator,
; verify_webbios.py):
;   F_BOOT     $FF00  SCRT set up, the stack at $00F0, LBA 0 read to $0100, then $0106 with P = R3
;   F_TYPE     $FF03  D -> the UART (D and RE.0 = the character after)
;   F_READ     $FF06  the UART -> D and RE.0 (waits); echoed if RE.1 bit 0 is set
;   F_MSG      $FF09  the zero-ended string at RF -> the UART (RF past its 0, D = 0)
;   F_IDEREAD  $FF3C  the sector R8:R7 (R8.1 = $E0 + LBA 24-27) -> RF (RF past it); DF = 1: it failed
;   F_INITCALL $FF3F  R4 / R5 = SCRT's call / return, then on at R6 (as R3)
;   F_INPUTL   $FF69  a line -> RF, at most RC characters; Backspace; Enter: DF = 0; Ctrl-C: DF = 1
; and for RCBASIC (Rc/Basic L2): F_INPUT $FF0F, F_LTRIM $FF15, F_MUL16 $FF30, F_DIV16 $FF33, F_HEXIN $FF45, F_ATOI $FF5D,
; F_UINTOUT $FF60, F_INTOUT $FF63, F_FINDTKN $FF6F, F_ISALPHA $FF72, F_ISALNUM $FF78, F_IDNUM $FF7B.
; $8003 (the ROM's monitor) says there is none here and boots LTOS again; RUN's ending is there for STELLAR.PRG.
; Any other call stops with a message.
; The UART: port 2 selects ($15 the line status, $10 the data), port 3 reads / writes it. The CF card: port 2
; selects an IDE register (0-7), port 3 its data.

        CPU     1802

R0      EQU     0
R1      EQU     1
R2      EQU     2
R3      EQU     3
R4      EQU     4
R5      EQU     5
R6      EQU     6
R7      EQU     7
R8      EQU     8
R9      EQU     9
RA      EQU     10
RB      EQU     11
RC      EQU     12
RD      EQU     13
RE      EQU     14
RF      EQU     15

        ORG     8000H
        LBR     COLD            ; $8000: power on
        LBR     MONIT           ; $8003: the ROM's monitor (MON.PRG and the tests' way out)

COLD:   LDI     0
        PHI     R2
        LDI     0F0H
        PLO     R2
        SEX     R2
        LDI     1
        PHI     RE              ; RE.1 = 1: the UART, echo on (as the ROM's monitor leaves it)
        LBR     BOOT

; ---------------------------------------------------------------- SCRT (RCA's standard call and return)
        SEP     R3              ; (the call's last step: on in the subroutine)
SCALL:  PLO     RE              ; R4: SEP R4 / DW addr - R6 pushed, R6 = the return, R3 = addr; D kept
        GHI     R6
        SEX     R2
        STXD
        GLO     R6
        STXD
        GHI     R3
        PHI     R6
        GLO     R3
        PLO     R6
        LDA     R6
        PHI     R3
        LDA     R6
        PLO     R3
        GLO     RE
        BR      SCALL-1

        SEP     R3              ; (the return's last step: back in the caller)
SRET:   PLO     RE              ; R5: SEP R5 - R3 = R6, R6 popped; D kept
        GHI     R6
        PHI     R3
        GLO     R6
        PLO     R3
        SEX     R2
        IRX
        LDXA
        PLO     R6
        LDX
        PHI     R6
        GLO     RE
        BR      SRET-1

INITC:  LDI     HIGH(SRET)      ; F_INITCALL: as the ROM's - R5 and R4 set, then SEP R5 with the stack 2 up
        PHI     R5              ;  (the return pops R6 and goes on at the old R6)
        LDI     LOW(SRET)
        PLO     R5
        LDI     HIGH(SCALL)
        PHI     R4
        LDI     LOW(SCALL)
        PLO     R4
        INC     R2
        INC     R2
        SEP     R5

; ---------------------------------------------------------------- the console
TYPE:   PLO     RE              ; F_TYPE: D -> the UART
TYPE2:  STXD                    ; (F_READ's echo comes in here)
TY1:    LDI     15H
        STR     R2
        OUT     2
        DEC     R2
        INP     3
        ANI     20H
        BZ      TY1             ; the last byte still going
        LDI     10H
        STR     R2
        OUT     2
        LDX                     ; the character, back from the stack
        OUT     3
        DEC     R2
        SEP     R5

READ:   LDI     15H             ; F_READ: the UART -> D (waits)
        STR     R2
        OUT     2
        DEC     R2
RD1:    INP     3
        ANI     01H
        BZ      RD1
        LDI     10H
        STR     R2
        OUT     2
        DEC     R2
        INP     3
        PLO     RE
        GHI     RE
        SHR
        GLO     RE
        BDF     TYPE2           ; RE.1 bit 0: echo it
        SEP     R5

MSG:    LDA     RF              ; F_MSG: the string at RF
        BZ      MSGX
        SEP     R4
        DW      TYPE
        BR      MSG
MSGX:   SEP     R5

INLINE: LDA     R6              ; SEP R4 / DW INLINE / DB 'text',0: the text after the call
        BZ      MSGX
        SEP     R4
        DW      TYPE
        BR      INLINE

INPUTL: GLO     RA              ; F_INPUTL: a line into RF, at most RC characters; RA.0 counts them
        STXD
        GHI     RA
        STXD
        LDI     0
        PLO     RA
IL1:    SEP     R4
        DW      READ            ; (echoed, if RE.1 says so)
        PLO     RE
        SMI     03H
        BZ      ILC             ; Ctrl-C
        SMI     05H
        BZ      ILB             ; Backspace
        SMI     05H
        BZ      ILE             ; Enter
        GLO     RC
        BNZ     IL2
        GHI     RC
        BNZ     IL2
        LDI     08H             ; full: the echo taken back
        SEP     R4
        DW      TYPE
        BR      ILX
IL2:    GLO     RE
        STR     RF
        INC     RF
        INC     RA
        DEC     RC
        BR      IL1
ILB:    GLO     RA
        BZ      IL1             ; nothing to take back
        DEC     RA
        DEC     RF
        INC     RC
ILX:    SEP     R4
        DW      INLINE
        DB      ' ',08H,0
        BR      IL1
ILE:    LDI     0
        SHR                     ; DF = 0
ILZ:    STR     RF              ; the line ends with a 0
        IRX
        LDXA
        PHI     RA
        LDX
        PLO     RA
        SEP     R5
ILC:    SMI     0               ; DF = 1 (D is 0)
        LDI     0
        BR      ILZ

; ---------------------------------------------------------------- the CF card
IDESEL: STR     R2              ; select IDE register D
        OUT     2
        DEC     R2
        SEP     R5
IDEW:   LDI     7               ; wait while the card is busy; D = its status
        SEP     R4
        DW      IDESEL
IW1:    INP     3
        ANI     80H
        BNZ     IW1
        INP     3
        SEP     R5

IDERD:  GLO     RC              ; F_IDEREAD: the sector R8:R7 -> RF
        STXD
        GHI     RC
        STXD
        SEP     R4
        DW      IDEW
        LDI     1               ; 8-bit transfers (feature $01)
        SEP     R4
        DW      IDESEL
        LDI     1
        STR     R2
        OUT     3
        DEC     R2
        LDI     7
        SEP     R4
        DW      IDESEL
        LDI     0EFH
        STR     R2
        OUT     3
        DEC     R2
        SEP     R4
        DW      IDEW
        LDI     2               ; one sector, at LBA R8:R7
        SEP     R4
        DW      IDESEL
        LDI     1
        STR     R2
        OUT     3
        DEC     R2
        LDI     3
        SEP     R4
        DW      IDESEL
        GLO     R7
        STR     R2
        OUT     3
        DEC     R2
        LDI     4
        SEP     R4
        DW      IDESEL
        GHI     R7
        STR     R2
        OUT     3
        DEC     R2
        LDI     5
        SEP     R4
        DW      IDESEL
        GLO     R8
        STR     R2
        OUT     3
        DEC     R2
        LDI     6
        SEP     R4
        DW      IDESEL
        GHI     R8
        STR     R2
        OUT     3
        DEC     R2
        LDI     7               ; READ SECTOR
        SEP     R4
        DW      IDESEL
        LDI     20H
        STR     R2
        OUT     3
        DEC     R2
        SEP     R4
        DW      IDEW
        ANI     01H
        BNZ     IDEF            ; an error
        LDI     0
        SEP     R4
        DW      IDESEL
        LDI     2
        PHI     RC
        LDI     0
        PLO     RC
        SEX     RF
IR1:    INP     3               ; 512 bytes -> RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     IR1
        GHI     RC
        BNZ     IR1
        SEX     R2
        ADI     0               ; DF = 0
        BR      IDEX
IDEF:   SMI     0               ; DF = 1
IDEX:   IRX
        LDXA
        PHI     RC
        LDX
        PLO     RC
        LDI     0
        SEP     R5

; ---------------------------------------------------------------- RCBASIC's calls (Rc/Basic L2 under LTOS)
; Our own code for the ROM's line, arithmetic, number and text calls that RCBASIC uses, giving back what the ROM
; gives back (measured on the real ROM in the simulator; verify_webbios.py compares the two on many inputs).
INPUT:  LDI     1               ; F_INPUT: F_INPUTL with room for 256 characters
        PHI     RC
        LDI     0
        PLO     RC
        LBR     INPUTL

LTRIM:  LDN     RF              ; F_LTRIM: RF past spaces and tabs; DF = 0 at the string's end, else 1
        LBZ     LT9
        XRI     ' '
        LBZ     LT1
        XRI     ' ' XOR 9
        LBNZ    LT8
LT1:    INC     RF
        LBR     LTRIM
LT8:    SMI     0
        SEP     R5
LT9:    ADI     0
        SEP     R5

MUL16:  LDI     0               ; F_MUL16: RB = RF * RD (its low 16 bits); RC, RD (left 0) and RF used
        PHI     RB
        PLO     RB
        LDI     16
        PLO     RC
MU1:    GHI     RD              ; RD >>= 1, its low bit into DF
        SHR
        PHI     RD
        GLO     RD
        RSHR
        PLO     RD
        LBNF    MU2
        GLO     RF              ; RB += RF
        STR     R2
        GLO     RB
        ADD
        PLO     RB
        GHI     RF
        STR     R2
        GHI     RB
        ADC
        PHI     RB
MU2:    GLO     RF              ; RF <<= 1
        SHL
        PLO     RF
        GHI     RF
        SHLC
        PHI     RF
        DEC     RC
        GLO     RC
        LBNZ    MU1
        ADI     0               ; D = 0, DF = 0
        SEP     R5

DIV16:  GHI     RD              ; F_DIV16: RB = RF / RD, RF = the remainder (unsigned); R8 (left 0) and R9 used.
        LBNZ    DV0             ;  By 0: RB = $FFFF, RF kept, D = $FF, DF = 0
        GLO     RD
        LBNZ    DV0
        LDI     0FFH
        PHI     RB
        PLO     RB
        ADI     0
        SEP     R5
DV0:    GHI     RF              ; RB: the dividend shifted out, the quotient shifted in
        PHI     RB
        GLO     RF
        PLO     RB
        LDI     0               ; R9: the remainder
        PHI     R9
        PLO     R9
        PHI     R8
        LDI     16
        PLO     R8
DV1:    GLO     RB              ; R9:RB <<= 1
        SHL
        PLO     RB
        GHI     RB
        SHLC
        PHI     RB
        GLO     R9
        SHLC
        PLO     R9
        GHI     R9
        SHLC
        PHI     R9
        LBDF    DVS             ; past 16 bits: more than RD, so it goes
        GLO     RD              ; R9 - RD (into RF.0 and D): no borrow -> keep it, a 1 into the quotient
        STR     R2
        GLO     R9
        SM
        PLO     RF
        GHI     RD
        STR     R2
        GHI     R9
        SMB
        LBNF    DV2
        PHI     R9
        GLO     RF
        PLO     R9
        INC     RB
        LBR     DV2
DVS:    GLO     RD
        STR     R2
        GLO     R9
        SM
        PLO     R9
        GHI     RD
        STR     R2
        GHI     R9
        SMB
        PHI     R9
        INC     RB
DV2:    DEC     R8
        GLO     R8
        LBNZ    DV1
        GHI     R9              ; RF = the remainder
        PHI     RF
        GLO     R9
        PLO     RF
        SMI     0               ; DF = 1, D = 0
        LDI     0
        SEP     R5

ISDIG:  SMI     '0'             ; ISDIG: D a decimal digit? DF = 1, D its value; else DF = 0
        LBNF    NO
        SMI     10
        LBDF    NO
        ADI     10              ; (carries: DF = 1)
        SEP     R5
NO:     ADI     0               ; DF = 0
        SEP     R5
HEXV:   PLO     RE              ; HEXV: D a hex digit (either case)? DF = 1, D its value; else DF = 0
        SMI     '0'
        LBNF    HV2
        SMI     10
        LBDF    HV2
        ADI     10
        SEP     R5
HV2:    GLO     RE
        ANI     0DFH            ; a-f -> A-F
        SMI     'A'
        LBNF    NO
        SMI     6
        LBDF    NO
        ADI     16              ; (carries: DF = 1)
        SEP     R5

ATOI:   LDI     0               ; F_ATOI: decimal digits at RF -> RD, RF past them; a '-' before them is passed over
        PHI     RD              ;  (as the ROM does). No digit: DF = 1, RF kept. D = the character after them.
        PLO     RD
        LDN     RF
        XRI     '-'
        LBNZ    AT0
        INC     RF
        INC     RD              ; (RD.0 = 1: a '-' passed)
AT0:    LDN     RF
        SEP     R4
        DW      ISDIG
        LBDF    ATG
        GLO     RD              ; no digit: after a '-', RD = 0 and DF = 0 (as the ROM); else DF = 1
        LBZ     AT02
        LDI     0
        PLO     RD
        ADI     0
        LDN     RF
        SEP     R5
AT02:   SMI     0               ; DF = 1, D = 0
        SEP     R5
ATG:    LDI     0
        PLO     RD
AT1:    LDA     RF              ; RD = RD * 10 + the digit
        SEP     R4
        DW      ISDIG
        PLO     RE
        GLO     RD              ; RD * 2 to the stack, RD * 8, the sum
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        STXD
        GLO     RD
        STR     R2
        GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     RD
        ADD
        PLO     RD
        IRX
        GHI     RD
        ADC
        PHI     RD
        GLO     RE              ; + the digit
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RD
        ADCI    0
        PHI     RD
        LDN     RF
        SEP     R4
        DW      ISDIG
        LBDF    AT1
        LDN     RF              ; DF = 0 (ISDIG's), D = the character after
        SEP     R5

HEXIN:  LDI     0               ; F_HEXIN: hex digits at RF -> RD (the last four count), RF past them; none: DF = 1
        PHI     RD
        PLO     RD
        LDN     RF
        SEP     R4
        DW      HEXV
        LBDF    HX1
        LDN     RF              ; none: DF = 1, or DF = 0 at the string's end (as the ROM)
        LBZ     HX0
        LDI     0
        SMI     0
        SEP     R5
HX0:    ADI     0
        SEP     R5
HX1:    PLO     RE
        INC     RF
        GLO     RD              ; RD <<= 4
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     RE
        STR     R2
        GLO     RD
        OR
        PLO     RD
        LDN     RF
        SEP     R4
        DW      HEXV
        LBDF    HX1
        SEP     R5              ; (DF = 0)

INTOUT: GHI     RD              ; F_INTOUT: RD, signed, in decimal at RF (no 0 after), RF past it; RD left 0
        ANI     80H
        LBZ     UINTOUT
        LDI     '-'
        STR     RF
        INC     RF
        GLO     RD
        SDI     0
        PLO     RD
        GHI     RD
        SDBI    0
        PHI     RD
UINTOUT: GHI    RB              ; F_UINTOUT: RD, unsigned, the same. R8 R9 RB RC kept (on the stack meanwhile)
        STXD
        GLO     RB
        STXD
        GHI     R9
        STXD
        GLO     R9
        STXD
        GHI     R8
        STXD
        GLO     R8
        STXD
        GHI     RC
        STXD
        GLO     RC
        STXD
        GHI     RF              ; RC: where the digits go
        PHI     RC
        GLO     RF
        PLO     RC
        LDI     0               ; a 0 under the digits
        STXD
UO1:    GHI     RD              ; the last digit: RD / 10, its remainder to the stack
        PHI     RF
        GLO     RD
        PLO     RF
        LDI     0
        PHI     RD
        LDI     10
        PLO     RD
        SEP     R4
        DW      DIV16
        GLO     RF
        ADI     '0'
        STXD
        GHI     RB
        PHI     RD
        GLO     RB
        PLO     RD
        GHI     RD
        LBNZ    UO1
        GLO     RD
        LBNZ    UO1
UO2:    IRX                     ; the digits, first one first
        LDX
        LBZ     UO3
        STR     RC
        INC     RC
        LBR     UO2
UO3:    GHI     RC
        PHI     RF
        GLO     RC
        PLO     RF
        IRX
        LDXA
        PLO     RC
        LDXA
        PHI     RC
        LDXA
        PLO     R8
        LDXA
        PHI     R8
        LDXA
        PLO     R9
        LDXA
        PHI     R9
        LDXA
        PLO     RB
        LDX
        PHI     RB
        ADI     0
        SEP     R5

ISALPHA: PLO    RE              ; F_ISALPHA: D a letter? DF = 1 (as the ROM: A-Z, a-z, and [ and { too); D kept
        ANI     0DFH
        SMI     41H
        LBNF    IA0
        SMI     1BH
        LBDF    IA0
        GLO     RE
        SMI     0
        SEP     R5
IA0:    GLO     RE
        ADI     0
        SEP     R5
ISALNUM: PLO    RE              ; F_ISALNUM: a letter (as F_ISALPHA) or a digit? DF = 1; D kept
        SMI     '0'
        LBNF    IAL
        SMI     10
        LBDF    IAL
        GLO     RE
        SMI     0
        SEP     R5
IAL:    GLO     RE
        LBR     ISALPHA

IDNUM:  GHI     RF              ; F_IDNUM: a number at RF? DF = 0 and D = 0 (decimal: digits, then not a letter)
        STXD                    ;  or D = 1 (hex: digits then hex digits, then H or h). Else DF = 1. RF kept.
        GLO     RF
        STXD
        LDN     RF
        SEP     R4
        DW      ISDIG
        LBNF    IDF
ID1:    INC     RF
        LDN     RF
        SEP     R4
        DW      ISDIG
        LBDF    ID1
        LDN     RF
        ANI     0DFH
        XRI     'H'
        LBZ     IDH
        LDN     RF
        SEP     R4
        DW      HEXV
        LBDF    ID2
        LDN     RF
        SEP     R4
        DW      ISALPHA
        LBDF    IDF
        LDI     0
        LBR     IDOK
ID2:    INC     RF
        LDN     RF
        SEP     R4
        DW      HEXV
        LBDF    ID2
        LDN     RF
        ANI     0DFH
        XRI     'H'
        LBNZ    IDF
IDH:    LDI     1
IDOK:   PLO     RE
        IRX
        LDXA
        PLO     RF
        LDX
        PHI     RF
        GLO     RE
        ADI     0               ; DF = 0
        SEP     R5
IDF:    IRX
        LDXA
        PLO     RF
        LDX
        PHI     RF
        LDN     RF
        SMI     0               ; DF = 1
        SEP     R5

FINDT:  GHI     RF              ; F_FINDTKN: the table at R7 (words, each one's last character + $80; a 0 ends it)
        STXD                    ;  against the text at RF: the first word the text starts with -> DF = 1, RD.0 its
        GLO     RF              ;  number, RF past it. None: DF = 0, RD.0 = how many words, RF kept. R7 kept.
        STXD
        GHI     R7
        STXD
        GLO     R7
        STXD
        LDI     0
        PLO     RD
FT1:    LDN     R7
        LBZ     FTNO
FT2:    LDA     R7
        PLO     RE
        ANI     80H
        LBNZ    FTL
        GLO     RE
        STR     R2
        LDA     RF
        XOR
        LBZ     FT2
FTS:    LDA     R7              ; no: on past this word's last character
        ANI     80H
        LBZ     FTS
FTN:    INC     RD              ; the next word, from the text's start again
        INC     R2
        INC     R2
        INC     R2
        LDA     R2
        PLO     RF
        LDN     R2
        PHI     RF
        DEC     R2
        DEC     R2
        DEC     R2
        DEC     R2
        LBR     FT1
FTL:    GLO     RE              ; the word's last character
        ANI     7FH
        STR     R2
        LDA     RF
        XOR
        LBNZ    FTN
        IRX                     ; found: R7 back, RF left past the word
        LDXA
        PLO     R7
        LDXA
        PHI     R7
        IRX
        LDI     0
        SMI     0               ; DF = 1
        SEP     R5
FTNO:   IRX                     ; none: R7 and RF back
        LDXA
        PLO     R7
        LDXA
        PHI     R7
        LDXA
        PLO     RF
        LDX
        PHI     RF
        LDI     0
        ADI     0               ; DF = 0
        SEP     R5

; ---------------------------------------------------------------- boot, and no monitor
BOOT:   LDI     0               ; F_BOOT
        PHI     R2
        LDI     0F0H
        PLO     R2
        SEX     R2
        LDI     HIGH(BOOT2)
        PHI     R6
        LDI     LOW(BOOT2)
        PLO     R6
        LBR     INITC
BOOT2:  LDI     0
        PLO     R7
        PHI     R7
        PLO     R8
        PLO     RF
        LDI     0E0H
        PHI     R8
        LDI     01H
        PHI     RF              ; LBA 0 -> $0100
        SEP     R4
        DW      IDERD
        LBDF    NOCARD
        LBR     0106H           ; the boot sector, P = R3

NOCARD: SEP     R4
        DW      INLINE
        DB      0DH,0AH,'No card to boot from.',0DH,0AH,0
        LBR     MONIT2

UNKN:   LDI     0               ; a BIOS call this stand-in does not have
        PHI     R2
        LDI     0F0H
        PLO     R2
        SEX     R2
        LDI     HIGH(UNK2)
        PHI     R6
        LDI     LOW(UNK2)
        PLO     R6
        LBR     INITC
UNK2:   SEP     R4
        DW      INLINE
        DB      0DH,0AH,'That needs the Elf2K ROM, which the web version does not have.',0DH,0AH,0
        LBR     MONIT2

MONIT:  LDI     0               ; $8003: the ROM's monitor - none here
        PHI     R2
        LDI     0F0H
        PLO     R2
        SEX     R2
        LDI     HIGH(MONIT2)
        PHI     R6
        LDI     LOW(MONIT2)
        PLO     R6
        LBR     INITC
MONIT2: SEP     R4
        DW      INLINE
        DB      0DH,0AH,'(The Elf2K ROM monitor is not part of the web version.)',0DH,0AH
        DB      'Press a key to start LTOS again.',0DH,0AH,0
        GHI     RE
        ANI     0FEH
        PHI     RE              ; no echo for this key
        SEP     R4
        DW      READ
        GHI     RE
        ORI     01H
        PHI     RE
        LBR     BOOT

; ---------------------------------------------------------------- RUN's ending, for STELLAR.PRG
; STELLAR.PRG finds the monitor's breakpoint entry by looking in the ROM for how the monitor's RUN ends:
; LDI hi / PHI R1 / LDI lo / PLO R1 / SEX R0 / SEP R0. Here it is: a STELLAR program that ends with R1 still
; at it (no BACK) comes to BRK, which boots LTOS again.
MRUN:   LDI     HIGH(BRK)
        PHI     R1
        LDI     LOW(BRK)
        PLO     R1
        SEX     R0
        SEP     R0
BRK:    LBR     MONIT

; ---------------------------------------------------------------- the ROM's call table
        ORG     0FF00H
        LBR     BOOT            ; FF00 F_BOOT
        LBR     TYPE            ; FF03 F_TYPE
        LBR     READ            ; FF06 F_READ
        LBR     MSG             ; FF09 F_MSG
        LBR     UNKN            ; FF0C
        LBR     INPUT           ; FF0F F_INPUT
        LBR     UNKN            ; FF12
        LBR     LTRIM           ; FF15 F_LTRIM
        LBR     UNKN            ; FF18
        LBR     UNKN            ; FF1B
        LBR     UNKN            ; FF1E
        LBR     UNKN            ; FF21
        LBR     UNKN            ; FF24
        LBR     UNKN            ; FF27
        LBR     UNKN            ; FF2A
        LBR     UNKN            ; FF2D
        LBR     MUL16           ; FF30 F_MUL16
        LBR     DIV16           ; FF33 F_DIV16
        LBR     UNKN            ; FF36
        LBR     UNKN            ; FF39
        LBR     IDERD           ; FF3C F_IDEREAD
        LBR     INITC           ; FF3F F_INITCALL
        LBR     UNKN            ; FF42
        LBR     HEXIN           ; FF45 F_HEXIN
        LBR     UNKN            ; FF48
        LBR     UNKN            ; FF4B
        LBR     TYPE            ; FF4E (the ROM's second F_TYPE)
        LBR     UNKN            ; FF51
        LBR     UNKN            ; FF54
        LBR     UNKN            ; FF57
        LBR     UNKN            ; FF5A
        LBR     ATOI            ; FF5D F_ATOI
        LBR     UINTOUT         ; FF60 F_UINTOUT
        LBR     INTOUT          ; FF63 F_INTOUT
        LBR     UNKN            ; FF66
        LBR     INPUTL          ; FF69 F_INPUTL
        LBR     UNKN            ; FF6C
        LBR     FINDT           ; FF6F F_FINDTKN
        LBR     ISALPHA         ; FF72 F_ISALPHA
        LBR     UNKN            ; FF75
        LBR     ISALNUM         ; FF78 F_ISALNUM
        LBR     IDNUM           ; FF7B F_IDNUM
        LBR     UNKN            ; FF7E
        END
