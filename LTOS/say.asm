; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; say.asm - SAY.PRG: words spoken on Q (the Elf2K's speaker).
;   SAY HELLO               SAY THANK YOU           SAY WOULD YOU LIKE TO PLAY A GAME?
;   SAY -s MHz ...          for an Elf2K clocked at MHz (1.00-9.99; 1.79 if not given: Craig's Elf2K)
;   SAY -l                  the words it knows
; Several in one line are said in turn (SAY RED ALERT WARNING); any case; punctuation is ignored. A word it does not
; know is named and passed over ($? 1). A key between words stops it.
;
; The sound: each phrase recorded (Kokoro's af_heart voice, LTOS/saywords; say_gen.py -> saydata.inc, say1.ovl,
; say2.ovl) and made 1-bit - Q on where the wave is above
; zero - one bit every 14 + 4n machine cycles: n = 4 at 1.79 MHz is 30 cycles, 7,457 bits a second, the rate the
; data was made at. SPEAK (at $3000, so its short branches stay in one page) is eight blocks of the same length,
; the eighth fetching the next byte in its wait, so every bit is the same length.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
; ---- SPEAK: RA -> the sound, RC = its bytes (1 or more), R8.0 = n (4 or more), R8.1 = n - 3. Q off after.
SPEAK:  LDA     RA
        PLO     R9
B1:     GLO     R9              ; 2   bit 1: Q = bit 7 (14 + 4n cycles, the same either way)
        SHL                     ; 2
        PLO     R9              ; 2
        BDF     S1              ; 2
        REQ                     ; 2
        BR      D1              ; 2
S1:     SEQ                     ; 2
        BR      D1              ; 2
D1:     GLO     R8              ; 2
L1:     SMI     1               ; 2
        BNZ     L1              ; 2   4n
B2:     GLO     R9              ; 2   bit 2: Q = bit 7 (14 + 4n cycles, the same either way)
        SHL                     ; 2
        PLO     R9              ; 2
        BDF     S2              ; 2
        REQ                     ; 2
        BR      D2              ; 2
S2:     SEQ                     ; 2
        BR      D2              ; 2
D2:     GLO     R8              ; 2
L2:     SMI     1               ; 2
        BNZ     L2              ; 2   4n
B3:     GLO     R9              ; 2   bit 3: Q = bit 7 (14 + 4n cycles, the same either way)
        SHL                     ; 2
        PLO     R9              ; 2
        BDF     S3              ; 2
        REQ                     ; 2
        BR      D3              ; 2
S3:     SEQ                     ; 2
        BR      D3              ; 2
D3:     GLO     R8              ; 2
L3:     SMI     1               ; 2
        BNZ     L3              ; 2   4n
B4:     GLO     R9              ; 2   bit 4: Q = bit 7 (14 + 4n cycles, the same either way)
        SHL                     ; 2
        PLO     R9              ; 2
        BDF     S4              ; 2
        REQ                     ; 2
        BR      D4              ; 2
S4:     SEQ                     ; 2
        BR      D4              ; 2
D4:     GLO     R8              ; 2
L4:     SMI     1               ; 2
        BNZ     L4              ; 2   4n
B5:     GLO     R9              ; 2   bit 5: Q = bit 7 (14 + 4n cycles, the same either way)
        SHL                     ; 2
        PLO     R9              ; 2
        BDF     S5              ; 2
        REQ                     ; 2
        BR      D5              ; 2
S5:     SEQ                     ; 2
        BR      D5              ; 2
D5:     GLO     R8              ; 2
L5:     SMI     1               ; 2
        BNZ     L5              ; 2   4n
B6:     GLO     R9              ; 2   bit 6: Q = bit 7 (14 + 4n cycles, the same either way)
        SHL                     ; 2
        PLO     R9              ; 2
        BDF     S6              ; 2
        REQ                     ; 2
        BR      D6              ; 2
S6:     SEQ                     ; 2
        BR      D6              ; 2
D6:     GLO     R8              ; 2
L6:     SMI     1               ; 2
        BNZ     L6              ; 2   4n
B7:     GLO     R9              ; 2   bit 7: Q = bit 7 (14 + 4n cycles, the same either way)
        SHL                     ; 2
        PLO     R9              ; 2
        BDF     S7              ; 2
        REQ                     ; 2
        BR      D7              ; 2
S7:     SEQ                     ; 2
        BR      D7              ; 2
D7:     GLO     R8              ; 2
L7:     SMI     1               ; 2
        BNZ     L7              ; 2   4n
B8:     GLO     R9              ; 2   bit 8, then the next byte in its wait: 26 + 4(n - 3) = 14 + 4n
        SHL                     ; 2
        PLO     R9              ; 2
        BDF     S8              ; 2
        REQ                     ; 2
        BR      D8              ; 2
S8:     SEQ                     ; 2
        BR      D8              ; 2
D8:     LDA     RA              ; 2
        PLO     R9              ; 2
        DEC     RC              ; 2
        GLO     RC              ; 2
        BNZ     C8              ; 2
        GHI     RC              ; (once in 256 bytes: 4 cycles more)
        BZ      SPK9
C8:     GHI     R8              ; 2
M8:     SMI     1               ; 2
        BNZ     M8              ; 2   4(n - 3)
        BR      B1              ; 2
SPK9:   REQ
        SEP     R5

START:  SEX     R2
        LOAD    RD, K_RDIR      ; the output held back (as hold.inc's HOLDO, shorter: the voices need the room): only
        LDN     RD              ;  -l has some. What it was is kept in TBUF, which -l does not use
        STR     R2
        LDI     0
        STR     RD
        LOAD    RD, TBUF
        LDN     R2
        STR     RD
        REQ
        LOAD    RD, C100        ; 1.79 MHz unless -s
        LDI     HIGH(179)
        STR     RD
        INC     RD
        LDI     LOW(179)
        STR     RD
        INC     RD              ; NBAD = 0, SAID = 0, NN, LOADED = 0 (no OVL loaded): in this order
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
OPT:    SEP     R4              ; the options: -s MHz, -l
        DW      K_SKIPSP
        LDN     RF
        LBZ     USAGE
        XRI     2DH             ; '-'
        LBNZ    WORDS
        INC     RF
        LDA     RF
        ANI     0DFH
        STR     R2
        XRI     'L'
        LBZ     LIST
        LDN     R2
        XRI     'S'
        LBNZ    USAGE
        SEP     R4
        DW      K_SKIPSP
; ---- -s MHz: the Elf2K's clock, 1.00-9.99 (two decimals kept) -> C100 = MHz x 100 (PLAY's)
        SEP     R4
        DW      NUM             ; the whole MHz
        GHI     R7
        LBZ     MZBAD
        GHI     RD
        LBNZ    MZBAD
        GLO     RD
        SMI     10
        LBDF    MZBAD
        LDI     0
        PHI     RA
        PLO     RA
MZ1:    GLO     RD              ; RA = MHz x 100
        LBZ     MZ2
        DEC     RD
        GLO     RA
        ADI     100
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        LBR     MZ1
MZ2:    LDN     RF
        XRI     2EH             ; '.'
        LBNZ    MZ9
        INC     RF
        LDN     RF              ; tenths
        SMI     '0'
        LBNF    MZ9
        SMI     10
        LBDF    MZ9
        LDA     RF
        SMI     '0'
        PLO     R9
MZ3:    GLO     R9
        LBZ     MZ4
        DEC     R9
        GLO     RA
        ADI     10
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        LBR     MZ3
MZ4:    LDN     RF              ; hundredths
        SMI     '0'
        LBNF    MZ9
        SMI     10
        LBDF    MZ9
        LDA     RF
        SMI     '0'
        STR     R2
        GLO     RA
        ADD
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
MZ5:    LDN     RF              ; more decimals: passed over
        SMI     '0'
        LBNF    MZ9
        SMI     10
        LBDF    MZ9
        INC     RF
        LBR     MZ5
MZ9:    LDN     RF              ; then a space or the end
        LBZ     MZ10
        XRI     20H
        LBNZ    MZBAD
MZ10:   GLO     RA              ; 100-999
        SMI     LOW(1000)
        GHI     RA
        SMBI    HIGH(1000)
        LBDF    MZBAD
        GLO     RA
        SMI     100
        GHI     RA
        SMBI    0
        LBNF    MZBAD
        LOAD    RD, C100
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LBR     OPT
MZBAD:  SEP     R4
        DW      K_PIN
        DB      'SAY -s MHz: the Elf2K',27H,'s clock, 1.00 to 9.99 (1.79 if not given):  SAY -s 3.58 HELLO',0DH,0AH,0
        LBR     FAIL

; ---- the words: the line made upper case, letters and digits only, one space between words
WORDS:  LOAD    RD, TBUF
        LDI     ' '
        PLO     RB              ; the last one put
WD1:    LDA     RF
        LBZ     WD8
        SEP     R4
        DW      UPC
        PLO     RC
        SMI     '0'             ; a digit or a letter?
        LBNF    WD3
        SMI     10
        LBNF    WD2
        GLO     RC
        SMI     'A'
        LBNF    WD3
        SMI     26
        LBDF    WD3
WD2:    GLO     RC
        STR     RD
        INC     RD
        PLO     RB
        LBR     WD1
WD3:    GLO     RB              ; anything else: a space, unless one is there
        XRI     ' '
        LBZ     WD1
        LDI     ' '
        STR     RD
        INC     RD
        PLO     RB
        LBR     WD1
WD8:    LDI     0
        STR     RD
; ---- the clock: n = (C100 x 43 - 3072) / 1024, 4 at least (179 -> 4, 300 -> 9, 358 -> 12); the gap C100 x 16
        LOAD    RD, C100
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RC, 0
        LDI     43
        PLO     R9
CK1:    GLO     RA
        STR     R2
        GLO     RC
        ADD
        PLO     RC
        GHI     RA
        STR     R2
        GHI     RC
        ADC
        PHI     RC
        DEC     R9
        GLO     R9
        LBNZ    CK1
        GLO     RC
        SMI     LOW(3072)
        GHI     RC
        SMBI    HIGH(3072)
        LBNF    CK3             ; (a very slow clock)
        SHR
        SHR
        PLO     R9
        SMI     4
        LBDF    CK4
CK3:    LDI     4               ; slower than 1.66 MHz: n = 4, the words lower and slower
        PLO     R9
CK4:    LOAD    RD, NN
        GLO     R9
        STR     RD
        LDI     4               ; GAPN = C100 x 16
        PLO     R9
CK5:    GLO     RA
        SHL
        PLO     RA
        GHI     RA
        SHLC
        PHI     RA
        DEC     R9
        GLO     R9
        LBNZ    CK5
        LOAD    RD, GAPN
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RF, TBUF
; ---- each word in turn: the longest phrase that starts here, then the rest
SAY1:   LDN     RF
        XRI     ' '
        LBNZ    SAY2
        INC     RF
        LBR     SAY1
SAY2:   LDN     RF
        LBZ     SAYEND
        LOAD    RB, WTAB
SAY3:   LDA     RB              ; RA = its sound, RC = its bytes, RB -> its name
        PHI     RA
        LDA     RB
        PLO     RA
        LDA     RB
        PHI     RC
        LDA     RB
        PLO     RC
        GHI     RA
        LBNZ    SAY4
        GLO     RA
        LBZ     NOWORD          ; the end of the table: not known
SAY4:   GHI     RF              ; the name the same as the text here, up to a space or the end?
        PHI     RD
        GLO     RF
        PLO     RD
SAY5:   LDN     RB
        LBZ     SAY7
        STR     R2
        LDN     RD
        XOR
        LBNZ    SAY6
        INC     RB
        INC     RD
        LBR     SAY5
SAY6:   LDA     RB              ; no: past its name, the next
        LBNZ    SAY6
        LBR     SAY3
SAY7:   LDN     RD
        LBZ     SAY8
        XRI     ' '
        LBNZ    SAY6
SAY8:   GHI     RD              ; yes: said
        PHI     RF
        GLO     RD
        PLO     RF
        SEP     R4              ; a key? stop
        DW      KEYQ
        LBDF    SAYEND
        LOAD    RD, SAID        ; a gap before each but the first
        LDN     RD
        LBZ     SAY9
        SEP     R4
        DW      GAP
SAY9:   LOAD    RD, SAID
        LDI     1
        STR     RD
        GHI     RC              ; from an OVL (its number in the length's top 2 bits)? loaded, if it is not
        ANI     0C0H
        LBZ     SAY9B
        SEP     R4
        DW      OVLOAD
SAY9B:  GHI     RC
        ANI     3FH
        PHI     RC
        LOAD    RD, NN
        LDN     RD
        PLO     R8
        SMI     3
        PHI     R8
        GHI     RF              ; (RF kept over SPEAK)
        STXD
        GLO     RF
        STXD
        SEP     R4
        DW      SPEAK
        IRX
        LDXA
        PLO     RF
        LDX
        PHI     RF
        LBR     SAY1
NOWORD: SEP     R4              ; not known: named, passed over
        DW      K_PIN
        DB      'SAY: no word ',0
NW1:    LDN     RF
        LBZ     NW2
        XRI     ' '
        LBZ     NW2
        LDA     RF
        SEP     R4
        DW      K_OUT
        LBR     NW1
NW2:    SEP     R4
        DW      K_PIN
        DB      ' (SAY -l: the words)',0DH,0AH,0
        LOAD    RD, NBAD
        LDI     1
        STR     RD
        LBR     SAY1
SAYEND: REQ
        LOAD    RD, NBAD
        LDN     RD
        LBNZ    FAIL
        SEP     R5
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        REQ
        SEP     R5

; ---- OVLOAD: D = an OVL's number x 40H: /LIB/SAYn.OVL loaded at OVLA, unless it is there now; checked (this SAY's:
;      SAYSUM, then n). RA RC RF kept. No file, or not this SAY's: said, $? 1, and back to the prompt.
OVLOAD: SHR
        SHR
        SHR
        SHR
        SHR
        SHR
        STR     R2              ; n
        LOAD    RD, LOADED
        LDN     RD
        XOR
        LBZ     OVL9            ; there now
        LDN     R2
        STR     RD              ; LOADED = n
        LOAD    RD, OVNAME + 8
        LDN     R2
        ADI     '0'
        STR     RD              ; "/LIB/SAYn.OVL"
        GHI     RA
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
        LOAD    RF, OVNAME
        LOAD    RA, OVLA
        LOAD    RC, PROGHI - OVLA
        SEP     R4
        DW      K_LOADF
        LOAD    RD, OVLA        ; this SAY's, number n?
        LDA     RD
        XRI     HIGH(SAYSUM)
        LBNZ    OVBAD
        LDA     RD
        XRI     LOW(SAYSUM)
        LBNZ    OVBAD
        LDN     RD
        STR     R2
        LOAD    RD, LOADED
        LDN     RD
        XOR
        LBNZ    OVBAD
        IRX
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
OVL9:   SEP     R5
OVBAD:  LOAD    RD, K_STAT
        LDI     1
        STR     RD
        REQ
        SEP     R4
        DW      K_PIN
        DB      'SAY: ',0
        LOAD    RF, OVNAME
OVB1:   LDA     RF
        LBZ     OVB2
        SEP     R4
        DW      K_OUT
        LBR     OVB1
OVB2:   SEP     R4
        DW      K_PIN
        DB      ' is not this SAY',27H,'s',0DH,0AH,0
        SEP     R4
        DW      K_MAIN
OVNAME: DB      '/LIB/SAY1.OVL',0

; ---- SAY -l: the words
LIST:   LOAD    RD, TBUF        ; the output from here on: where the line said
        LDN     RD
        STR     R2
        LOAD    RD, K_RDIR
        LDN     R2
        STR     RD
        LOAD    RB, WTAB
LI1:    LDA     RB
        STR     R2
        LDA     RB
        OR
        LBZ     LI9
        INC     RB
        INC     RB
        SEP     R4
        DW      K_PIN
        DB      '  ',0
LI2:    LDA     RB
        LBZ     LI3
        SEP     R4
        DW      K_OUT
        LBR     LI2
LI3:    SEP     R4
        DW      K_PCRLF
        LBR     LI1
LI9:    SEP     R5

USAGE:  SEP     R4
        DW      K_PIN
        DB      'SAY word ...      say them on the speaker:  SAY HELLO   SAY RED ALERT',0DH,0AH
        DB      'SAY -l            the words it knows',0DH,0AH
        DB      'SAY -s MHz ...    the Elf2K',27H,'s clock (1.79 if not given):  SAY -s 3.58 HELLO',0DH,0AH,0
        LBR     FAIL

; ---- KEYQ: DF = 1 if a key was pressed (read, so it is not left for the prompt)
KEYQ:   LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        SHR
        LBNF    KQ9
        LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        LDI     1
        SHR
KQ9:    SEP     R5
; ---- GAP: a short quiet between words (GAPN x 6 cycles: 0.08 s)
GAP:    LOAD    RD, GAPN
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
GP1:    DEC     R7
        GHI     R7
        BNZ     GP1
        SEP     R5
; ---- UPC: D in upper case
UPC:    STR     R2
        SMI     'a'
        LBNF    UP9
        SMI     26
        LBDF    UP9
        LDN     R2
        SMI     20H
        SEP     R5
UP9:    LDN     R2
        SEP     R5
NUM:    LDI     0
        PHI     RD
        PLO     RD
        PHI     R7
NU1:    LDN     RF
        SMI     '0'
        LBNF    NU9
        SMI     10
        LBDF    NU9
        LDI     1
        PHI     R7
        GHI     RD
        LBNZ    NU2             ; already 256 or more
        GLO     RD              ; RD = RD x 10 + the digit
        PLO     R9
        LDI     0
        PHI     R9
        GLO     R9
        SHL
        PLO     RD
        LDI     0
        SHLC
        PHI     RD              ; RD = x 2
        GLO     R9
        SHL
        PLO     R9
        GHI     R9
        SHLC
        PHI     R9
        GLO     R9
        SHL
        PLO     R9
        GHI     R9
        SHLC
        PHI     R9
        GLO     R9
        SHL
        PLO     R9
        GHI     R9
        SHLC
        PHI     R9              ; R9 = x 8
        GLO     R9
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     R9
        STR     R2
        GHI     RD
        ADC
        PHI     RD
        LDN     RF
        SMI     '0'
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RD
        ADCI    0
        PHI     RD
NU2:    INC     RF
        LBR     NU1
NU9:    SEP     R5

        INCL    "saydata.inc"
PEND:
; ---- the variables
C100:   DS      2               ; the clock in MHz x 100  (C100 ... LOADED in this order: START)
NBAD:   DS      1               ; 1: a word not known ($? 1)
SAID:   DS      1               ; 1: a word said (a gap before the next)
NN:     DS      1               ; n
LOADED: DS      1               ; the OVL at OVLA (0: none)
GAPN:   DS      2
TBUF:   DS      256             ; the words, upper case
VEND:
OVLA:                           ; SAY1.OVL or SAY2.OVL, when one of their words is said (to PROGHI at most)
PROGHI  EQU     6C00H           ; (KS_PROGHI: a program's room ends here)
        END
