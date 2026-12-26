; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; primegen.asm - PRIMEGEN.PRG: PRIMEGEN [-c] [-1] [from] to - the prime numbers up to "to" (2-65535), or from
;   "from" to "to", ten to a line, then how many there were.
;     -c  only how many         -1  one a line, nothing else (for > FILE)
;   The sieve of Eratosthenes in 1802 code: a bit for each odd number (4 KB at $4000 for 65535), each prime p
;   up to 255 crossing out p x p, p x p + 2p ... (a byte pointer and a bit place moved on, no shifts in the loop).
;   To 65535 the sieve takes ~10 s on the 3 MHz Elf2K. verify_primegen.py checks it against Python.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

BITS    EQU     4000H           ; bit i (of byte i / 8, bit i mod 8) = 1: 2i + 1 is not prime

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  SEP     R4              ; the output held back until there is some (hold.inc)
        DW      HOLDO
        LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        LOAD    RD, VARS        ; the variables: 0
        LDI     VEND - VARS
        PLO     RC
ZV:     LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    ZV
OPT1:   SEP     R4              ; the options: -c -1
        DW      K_SKIPSP
        LDN     RF
        XRI     '-'
        LBNZ    OPT9
        INC     RF
OPT2:   LDN     RF
        LBZ     USE
        XRI     ' '
        LBZ     OPT1
        LDA     RF
        ORI     20H
        XRI     'c'
        LBNZ    OP3
        LOAD    RD, OPTC
        LBR     OP5
OP3:    XRI     'c' XOR '1'
        LBNZ    USE
        LOAD    RD, OPT1L
OP5:    LDI     1
        STR     RD
        LBR     OPT2
OPT9:   SEP     R4              ; a number: to (or from, if another comes)
        DW      DECARG
        LBDF    USE
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     ONE
        LOAD    R7, FROM        ; two: from, to
        GHI     RD
        STR     R7
        INC     R7
        GLO     RD
        STR     R7
        SEP     R4
        DW      DECARG
        LBDF    USE
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBNZ    USE
        LBR     TWO
ONE:    LOAD    R7, FROM + 1    ; one: from 1
        LDI     1
        STR     R7
TWO:    LOAD    R7, TO          ; to: 2 at least, and from <= to
        GHI     RD
        STR     R7
        INC     R7
        GLO     RD
        STR     R7
        GHI     RD
        LBNZ    TW1
        GLO     RD
        SMI     2
        LBNF    USE
TW1:    LOAD    R7, FROM + 1    ; to - from: no borrow
        LDN     R7
        STR     R2
        GLO     RD
        SM
        DEC     R7
        LDN     R7
        STR     R2
        GHI     RD
        SMB
        LBNF    USE
; ---- the sieve: RC = the last byte of BITS used ((to - 1) / 2 / 8); bytes cleared
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        GHI     RD              ; (to - 1) / 16 = to / 16 (to odd or even, the same byte)
        PHI     RC
        GLO     RD
        PLO     RC
        LDI     4
        PLO     RE
SV0:    GHI     RC
        SHR
        PHI     RC
        GLO     RC
        SHRC
        PLO     RC
        DEC     RE
        GLO     RE
        LBNZ    SV0
        GLO     RC
        ADI     LOW(BITS)
        PLO     RC
        GHI     RC
        ADCI    HIGH(BITS)
        PHI     RC
        LOAD    R8, BITS
CL1:    LDI     0
        STR     R8
        GLO     R8
        STR     R2
        GLO     RC
        XOR
        LBNZ    CL2
        GHI     R8
        STR     R2
        GHI     RC
        XOR
        LBZ     CL3
CL2:    INC     R8
        LBR     CL1
CL3:    LOAD    RB, 9           ; RB = p x p; R7.0 = p (3, 5 .. 255)
        LDI     3
        PLO     R7
SV1:    LOAD    RD, TO          ; p x p > to: done
        LDA     RD
        STR     R2
        GHI     RB
        SD                      ; to.hi - pp.hi
        LBNF    LIST
        LBNZ    SV2
        LDN     RD
        STR     R2
        GLO     RB
        SD
        LBNF    LIST
SV2:    GLO     R7              ; p crossed out already?
        SHR                     ; its bit: (p - 1) / 2 = p / 2
        PLO     RA
        SHR
        SHR
        SHR
        ADI     LOW(BITS)
        PLO     R8
        LDI     HIGH(BITS)
        PHI     R8
        GLO     RA
        ANI     7
        ADI     LOW(MASKT)
        PLO     R9
        LDI     HIGH(MASKT)
        PHI     R9
        LDN     R9
        STR     R2
        LDN     R8
        AND
        LBNZ    SV8
        GHI     RB              ; from p x p: (pp - 1) / 2 = pp / 2 -> R8 its byte, R9.0 its bit
        SHR
        PHI     RA
        GLO     RB
        SHRC
        PLO     RA
        ANI     7
        PLO     R9
        LDI     3
        PLO     RE
SV3:    GHI     RA
        SHR
        PHI     RA
        GLO     RA
        SHRC
        PLO     RA
        DEC     RE
        GLO     RE
        LBNZ    SV3
        GLO     RA
        ADI     LOW(BITS)
        PLO     R8
        GHI     RA
        ADCI    HIGH(BITS)
        PHI     R8
        GLO     R7              ; the step, p bits: RA.0 = p / 8 bytes, RA.1 = p mod 8 bits
        ANI     7
        PHI     RA
        GLO     R7
        SHR
        SHR
        SHR
        PLO     RA
        LDI     HIGH(MASKT)
        PHI     RF
SV4:    GLO     R9              ; cross it out
        ADI     LOW(MASKT)
        PLO     RF
        LDN     RF
        STR     R2
        LDN     R8
        OR
        STR     R8
        GHI     RA              ; on p
        STR     R2
        GLO     R9
        ADD
        PLO     R9
        SMI     8
        LBNF    SV5
        PLO     R9
        INC     R8
SV5:    GLO     RA
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        GHI     R8
        ADCI    0
        PHI     R8
        GLO     R8              ; past the last byte?
        STR     R2
        GLO     RC
        SM
        GHI     R8
        STR     R2
        GHI     RC
        SMB
        LBDF    SV4
SV8:    GLO     R7              ; the next p: pp + 4p + 4
        ADI     1
        SHL
        SHL
        STR     R2              ; (4 (p + 1): p 255 at most, so 1,024: the carry too)
        GLO     RB
        ADD
        PLO     RB
        GHI     RB
        ADCI    0
        PHI     RB
        GLO     R7
        ADI     1
        SHR
        SHR
        SHR
        SHR
        SHR
        SHR
        STR     R2
        GHI     RB
        ADD
        PHI     RB
        GLO     R7
        ADI     2
        PLO     R7
        LBNF    SV1             ; p past 255: done
; ---- the list: 2, then the odd numbers from..to whose bit is 0
LIST:   LOAD    RD, FROM        ; 2, if from <= 2
        LDA     RD
        LBNZ    LS1
        LDN     RD
        SMI     3
        LBDF    LS1
        LOAD    RD, 2
        SEP     R4
        DW      PRIME
LS1:    LOAD    RD, FROM        ; RD = from, odd, 3 at least
        LDA     RD
        PHI     R7
        LDN     RD
        ORI     1
        PLO     R7
        GHI     R7
        LBNZ    LS2
        GLO     R7
        SMI     3
        LBDF    LS2
        LDI     3
        PLO     R7
LS2:    GHI     R7              ; its bit: R8, R9.0
        SHR
        PHI     RA
        GLO     R7
        SHRC
        PLO     RA
        ANI     7
        PLO     R9
        LDI     3
        PLO     RE
LS3:    GHI     RA
        SHR
        PHI     RA
        GLO     RA
        SHRC
        PLO     RA
        DEC     RE
        GLO     RE
        LBNZ    LS3
        GLO     RA
        ADI     LOW(BITS)
        PLO     R8
        GHI     RA
        ADCI    HIGH(BITS)
        PHI     R8
LS4:    LOAD    RD, TO          ; past to: the end
        LDA     RD
        STR     R2
        GHI     R7
        SD
        LBNF    LEND
        LBNZ    LS5
        LDN     RD
        STR     R2
        GLO     R7
        SD
        LBNF    LEND
LS5:    GLO     R9
        ADI     LOW(MASKT)
        PLO     RF
        LDI     HIGH(MASKT)
        PHI     RF
        LDN     RF
        STR     R2
        LDN     R8
        AND
        LBNZ    LS6
        GLO     R7              ; a prime (R7 R8 R9 kept)
        STXD
        GHI     R7
        STXD
        GLO     R8
        STXD
        GHI     R8
        STXD
        GLO     R9
        STXD
        GHI     R7
        PHI     RD
        GLO     R7
        PLO     RD
        SEP     R4
        DW      PRIME
        IRX
        LDXA
        PLO     R9
        LDXA
        PHI     R8
        LDXA
        PLO     R8
        LDXA
        PHI     R7
        LDX
        PLO     R7
LS6:    GLO     R9              ; the next odd number
        ADI     1
        PLO     R9
        XRI     8
        LBNZ    LS7
        PLO     R9
        INC     R8
LS7:    GLO     R7
        ADI     2
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        LBNF    LS4             ; (past 65535: the end)
LEND:   LOAD    RD, OPT1L       ; -1: nothing more
        LDN     RD
        LBNZ    DONE
        LOAD    RD, OPTC
        LDN     RD
        LBNZ    LE1
        LOAD    RD, COL         ; a line part-filled: ended
        LDN     RD
        LBZ     LE1
        SEP     R4
        DW      K_PCRLF
LE1:    LOAD    RD, COUNT
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     RD
        GHI     R7
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' primes from ',0
        LOAD    RD, FROM
        SEP     R4
        DW      PWORD
        SEP     R4
        DW      K_PIN
        DB      ' to ',0
        LOAD    RD, TO
        SEP     R4
        DW      PWORD
        SEP     R4
        DW      K_PIN
        DB      '.',0DH,0AH,0
DONE:   SEP     R5
USE:    SEP     R4
        DW      K_PIN
        DB      'PRIMEGEN [-c] [-1] [from] to - the primes up to to (65535 at most)',0DH,0AH,0
        LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5

; PWORD: the word at RD (high first) in decimal
PWORD:  LDA     RD
        PHI     R7
        LDN     RD
        PLO     RD
        GHI     R7
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R5

; PRIME: RD is one - counted; -c: no more; -1: it and a new line; else 7 wide, 10 to a line
PRIME:  LOAD    RA, COUNT + 1
        LDN     RA
        ADI     1
        STR     RA
        DEC     RA
        LDN     RA
        ADCI    0
        STR     RA
        LOAD    RA, OPTC
        LDN     RA
        LBNZ    PR9
        LOAD    RA, OPT1L
        LDN     RA
        LBZ     PR1
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PCRLF
        LBR     PR9
PR1:    LOAD    RA, TENS        ; spaces: 6 less one for each power of ten RD reaches
        LDI     6
        PLO     RB
PR2:    LDA     RA
        PHI     RC
        LDA     RA
        PLO     RC
        GHI     RC
        LBNZ    PR3
        GLO     RC
        LBZ     PR4
PR3:    GLO     RC
        STR     R2
        GLO     RD
        SM
        GHI     RC
        STR     R2
        GHI     RD
        SMB
        LBNF    PR4
        DEC     RB
        LBR     PR2
PR4:    GLO     RB
        LBZ     PR5
        GLO     RD              ; (RD kept over F_TYPE)
        STXD
        GHI     RD
        STXD
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        IRX
        LDXA
        PHI     RD
        LDX
        PLO     RD
        DEC     RB
        LBR     PR4
PR5:    SEP     R4
        DW      K_PDEC
        LOAD    RA, COL         ; ten to a line
        LDN     RA
        ADI     1
        STR     RA
        XRI     10
        LBNZ    PR9
        STR     RA
        SEP     R4
        DW      K_PCRLF
PR9:    SEP     R5
TENS:   DW      10, 100, 1000, 10000, 0

; DECARG: RF -> a decimal number (0-65535) -> RD; DF = 1: none, or too big. RF past it.
DECARG: SEP     R4
        DW      K_SKIPSP
        LOAD    RD, 0
        LDN     RF
        SMI     '0'
        LBNF    DA8
        SMI     10
        LBDF    DA8
DA1:    LDN     RF
        SMI     '0'
        LBNF    DA7
        SMI     10
        LBDF    DA7
        GHI     RD              ; RD > 6553: x 10 is too big (6553 x 10 + 9 = 65539: checked below too)
        SMI     19H
        LBNF    DA2
        LBNZ    DA8
        GLO     RD
        SMI     99H + 1
        LBDF    DA8
DA2:    GLO     RD              ; RD x 10 = RD x 8 + RD x 2
        SHL
        PLO     RC
        GHI     RD
        SHLC
        PHI     RC
        GLO     RC
        SHL
        PLO     RD
        GHI     RC
        SHLC
        PHI     RD
        GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     RC
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RC
        STR     R2
        GHI     RD
        ADC
        PHI     RD
        LDA     RF              ; + the digit
        SMI     '0'
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RD
        ADCI    0
        PHI     RD
        LBDF    DA8             ; past 65535
        LBR     DA1
DA7:    LDN     RF              ; a number must end at a space or the line's end
        LBZ     DA9
        XRI     ' '
        LBZ     DA9
DA8:    SMI     0               ; DF = 1
        SEP     R5
DA9:    ADI     0               ; DF = 0
        SEP     R5

        ORG     ($ + 7) AND 0FFF8H
MASKT:  DB      1, 2, 4, 8, 10H, 20H, 40H, 80H
        INCL    "hold.inc"
PEND:
VARS:
OPTC:   DS      1
OPT1L:  DS      1
COL:    DS      1
FROM:   DS      2               ; (high first)
TO:     DS      2
COUNT:  DS      2
VEND:
        END
