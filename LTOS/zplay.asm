; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; zplay.asm - ZPLAY.PRG: plays a text adventure, a Z-machine version 3 story file (PLANS/LTOS-ZMACHINE.md).
;   ZPLAY ZORK1        (ZORK1.Z3, in this folder or as typed; a saved game: ZORK1.SAV beside it)
; The story stays on the card: 512-byte pages of it come into buffers as they are wanted. The pages that change (the
; dynamic memory) are kept in a work file, /_ZWORK.DAT, written back when their buffer is needed.
;
;   PT    $7700  a byte for each page of the story: the high byte of its buffer, 0 if it is not in memory
;   BI    $7100  + a buffer's high byte: its page; + 1: its flags (1 used lately, 2 holds a page, $80 changed)
;   ZSTK  $7800  the Z-machine's stack, growing up: words, the high byte first. A routine's frame: page, offset (2),
;                where its result goes, the caller's FP (2), then FP -> its variables, then its own part
; Registers kept all the time: R9 = FETCH, RA = the program counter (a real address in the buffer PCBUF),
;   RB = the Z stack (the next free byte), R0.0 the instruction x 2, R0.1 how many operands. R8 and R7 = the first
;   two operands (all of them in ARGS too, for the VAR kind). RF = a Z-machine address, RD = a value.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
PT      EQU     7700H
BI      EQU     7100H
ZSTK    EQU     7800H
ZLIM    EQU     7BH             ; a call with the stack at $7B00 or past it: full
WBUF    EQU     7050H           ; the word being put together (80), after the line typed (KS_LINE)
HISTB   EQU     70A0H           ; the lines typed before, the last first, each with a 0 (to HISTE)
HISTE   EQU     7142H
RING    EQU     71E0H           ; 32 keys that came early
KUP     EQU     80H             ; RKEY's codes
KDN     EQU     81H
KRT     EQU     82H
KLT     EQU     83H
KHOME   EQU     84H
KEND    EQU     85H
KDEL    EQU     86H
BUFE    EQU     76H             ; the buffers: BUF1 to $6FFF, $7200-$75FF
NEXTMX  EQU     24              ; a file in 24 pieces at most

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  LBR     INIT

; ---- FETCH: the next byte of the program -> D. SEP R9 (R3 is the caller's). Uses RC only when a page ends.
FTX:    SEP     R3
FETCH:  GLO     RA
        BZ      FT2
FT1:    LDA     RA
        BR      FTX
FT2:    LOAD    RC, PCBUF       ; a page's start: this buffer's own, or past its end?
        LDN     RC
        STR     R2
        GHI     RA
        XOR
        ANI     0FEH
        BZ      FT1
        GHI     R3              ; past it: the next page, by a call made for the caller
        STXD
        GLO     R3
        STXD
        LOAD    R3, FTS
        SEP     R3
        IRX
        LDXA
        PLO     R3
        LDX
        PHI     R3
        BR      FT1
FTS:    SEP     R4
        DW      NEXTPG
        SEP     R9
TRAMP:  GHI     RF              ; (P = RC) go to RF, as R3
        PHI     R3
        GLO     RF
        PLO     R3
        SEP     R3

; ---- the instruction loop
NEXT:   SEP     R9
        SHL
        LBDF    N80
        PHI     R0              ; two operands, each a byte: a number or a variable
        ANI     3EH
        PLO     R0
        SEP     R9
        PLO     RD
        GHI     R0
        SHL
        PHI     R0
        LBDF    N1V
        LDI     0
        PHI     R8
        GLO     RD
        PLO     R8
N1S:    SEP     R9
        PLO     RD
        GHI     R0
        SHL
        LBDF    N2V
        LDI     0
        PHI     R7
        GLO     RD
        PLO     R7
N2G:    LDI     2
        PHI     R0
N2T:    LOAD    RC, T2OP
DISP:   GLO     RC              ; RC -> a table: the routine for R0.0
        STR     R2
        GLO     R0
        ADD
        PLO     RC
        GHI     RC
        ADCI    0
        PHI     RC
        LDA     RC
        PHI     RF
        LDN     RC
        PLO     RF
        LOAD    RC, TRAMP
        SEP     RC
N1V:    GLO     RD
        SEP     R4
        DW      GETVAR
        GHI     RD
        PHI     R8
        GLO     RD
        PLO     R8
        LBR     N1S
N2V:    GLO     RD
        SEP     R4
        DW      GETVAR
        GHI     RD
        PHI     R7
        GLO     RD
        PLO     R7
        LBR     N2G
N80:    SHL
        LBDF    NC0
        PHI     R0              ; one operand (its type on top), or none
        ANI     3CH
        SHR
        PLO     R0
        GHI     R0
        ANI     0C0H
        LBZ     N8L
        XRI     0C0H
        LBZ     N8N
        XRI     80H
        LBZ     N8S
        SEP     R9
        SEP     R4
        DW      GETVAR
        GHI     RD
        PHI     R8
        GLO     RD
        LBR     N8T
N8L:    SEP     R9
N8S1:   PHI     R8
        SEP     R9
N8T:    PLO     R8
        LOAD    RC, T1OP
        LBR     DISP
N8S:    LDI     0
        LBR     N8S1
N8N:    LOAD    RC, T0OP
        LBR     DISP
NC0:    SHR                     ; a byte of types, up to 4 operands: into ARGS
        PLO     R0
        LOAD    R8, ARGS
        LDI     4
        PLO     R7
        SEP     R9
        PHI     R7
NV1:    GHI     R7
        SHL
        LBDF    NV2
        SHL
        PHI     R7
        LBDF    NVS
        SEP     R9
        LBR     NVW
NVS:    LDI     0
NVW:    STR     R8
        INC     R8
        SEP     R9
        STR     R8
        INC     R8
        LBR     NVN
NV2:    SHL
        PHI     R7
        LBDF    NVE
        SEP     R9
        SEP     R4
        DW      GETVAR
        GHI     RD
        STR     R8
        INC     R8
        GLO     RD
        STR     R8
        INC     R8
NVN:    DEC     R7
        GLO     R7
        LBNZ    NV1
NVE:    GLO     R7
        SDI     4
        PHI     R0
        LOAD    RC, ARGS
        LDA     RC
        PHI     R8
        LDA     RC
        PLO     R8
        LDA     RC
        PHI     R7
        LDN     RC
        PLO     R7
        LBR     N2T

; ---- the ends of the routines: STORE RD, BRT / BRF (branch if the condition was true / false), RETV RD
STORED: PLO     RD              ; (D: a byte)
        LDI     0
        PHI     RD
STORE:  SEP     R9
        SEP     R4
        DW      PUTVAR
        LBR     NEXT
BRF:    LDI     0
        LBR     BR0
BRT:    LDI     80H
BR0:    PLO     R7
        SEP     R9
        PLO     RD
        GLO     R7
        STR     R2
        GLO     RD
        XOR
        ANI     80H
        PHI     R7              ; 0: it is taken
        GLO     RD
        ANI     40H
        LBZ     BR2
        GHI     R7
        LBNZ    NEXT
        PHI     RD
        GLO     RD
        ANI     3FH
        PLO     RD
        LBR     BR3
BR2:    GLO     RD
        ANI     3FH
        XRI     20H
        SMI     20H
        PHI     RD
        SEP     R9
        PLO     RD
        GHI     R7
        LBNZ    NEXT
BR3:    GHI     RD
        LBNZ    BR4
        GLO     RD
        LBZ     RETV            ; 0, 1: return it
        XRI     1
        LBZ     RETV
BR4:    DEC     RD
        DEC     RD
        GLO     RD              ; RA + RD: in the same buffer?
        STR     R2
        GLO     RA
        ADD
        PLO     RA
        GHI     RD
        STR     R2
        GHI     RA
        ADC
        PHI     RA
        LOAD    RC, PCBUF
        LDN     RC
        STR     R2
        GHI     RA
        SM
        PLO     RE
        ANI     0FEH
        LBZ     NEXT
        GLO     RE              ; no: so many pages on or back
        ANI     1
        PHI     RF
        GLO     RA
        PLO     RF
        GLO     RE
        SHL
        GLO     RE
        SHRC
        STR     R2
        LOAD    RC, PCPG
        LDN     RC
        ADD
        SEP     R4
        DW      SETPC
        LBR     NEXT
RETT:   LDI     1
        LBR     RETB
RETF:   LDI     0
RETB:   PLO     RD
        LDI     0
        PHI     RD
RETV:   LOAD    RC, FPV
        LDA     RC
        PHI     RB
        LDN     RC
        PLO     RB
        DEC     RB
        LDN     RB
        STR     RC
        DEC     RC
        DEC     RB
        LDN     RB
        STR     RC
        DEC     RB
        LDN     RB
        PLO     R0              ; where the result goes
        DEC     RB
        LDN     RB
        PLO     RF
        DEC     RB
        LDN     RB
        PHI     RF
        DEC     RB
        LDN     RB
        SEP     R4
        DW      SETPC
        GLO     R0
        SEP     R4
        DW      PUTVAR
        LBR     NEXT

; ---- call
OCALL:  SEP     R9              ; where the result goes
        PLO     R0
        GHI     R8
        LBNZ    CA1
        GLO     R8
        LBNZ    CA1
        PHI     RD              ; routine 0: just 0
        PLO     RD
        GLO     R0
        SEP     R4
        DW      PUTVAR
        LBR     NEXT
CA1:    GHI     RB
        SMI     ZLIM
        LBDF    ESTACK
        LOAD    RC, PCPG
        LDA     RC
        STR     RB
        INC     RB
        LDN     RC              ; (PCBUF)
        STR     R2
        GHI     RA
        SM
        STR     RB
        INC     RB
        GLO     RA
        STR     RB
        INC     RB
        GLO     R0
        STR     RB
        INC     RB
        LOAD    RC, FPV
        LDA     RC
        STR     RB
        INC     RB
        LDN     RC
        STR     RB
        INC     RB
        GLO     RB
        STR     RC
        DEC     RC
        GHI     RB
        STR     RC
        GLO     R8              ; the routine: a packed address, page R8.1, offset 2 x R8.0
        SHL
        PLO     RF
        LDI     0
        SHLC
        PHI     RF
        GHI     R8
        SEP     R4
        DW      SETPC
        SEP     R9
        PLO     R7              ; its variables, with their first values
        PHI     R7
        LBZ     NEXT
CA2:    SEP     R9
        STR     RB
        INC     RB
        SEP     R9
        STR     RB
        INC     RB
        DEC     R7
        GLO     R7
        LBNZ    CA2
        GHI     R7              ; then the arguments: as many as there are of both
        PLO     R7
        GHI     R0
        SMI     1
        LBZ     NEXT
        PLO     R8
        LOAD    RC, FPV
        LDA     RC
        PHI     RF
        LDN     RC
        PLO     RF
        LOAD    RC, ARGS + 2
CA3:    LDA     RC
        STR     RF
        INC     RF
        LDA     RC
        STR     RF
        INC     RF
        DEC     R7
        GLO     R7
        LBZ     NEXT
        DEC     R8
        GLO     R8
        LBNZ    CA3
        LBR     NEXT

; ---- pages. GETPG: D = a page -> D = the high byte of its buffer. Uses RC.
GETPG:  PLO     RC
        LDI     HIGH(PT)
        PHI     RC
        LDN     RC
        LBZ     GPM
GPH:    PLO     RE
        ORI     1
        PLO     RC
        LDI     HIGH(BI)
        PHI     RC
        LDN     RC
        ORI     1
        STR     RC
        GLO     RE
        SEP     R5
GPM:    GHI     R7              ; not in memory
        STXD
        GLO     R7
        STXD
        GHI     R8
        STXD
        GLO     R8
        STXD
        GHI     RD
        STXD
        GLO     RD
        STXD
        GHI     RF
        STXD
        GLO     RF
        STXD
        GLO     RC
        STXD
        SEP     R4              ; (a key typed early)
        DW      RXPOLL
GPV:    LOAD    RF, HAND        ; a buffer to use: round and round, one used lately gets another chance
        LDN     RF
        ADI     2
        XRI     70H
        LBNZ    GPV1
        LDI     2
GPV1:   XRI     70H XOR BUFE
        LBNZ    GPV2
        LDI     HIGH(BUF1 XOR 7600H) ; (a18: HIGH takes in all of it. BUFE's)
GPV2:   XRI     BUFE
        STR     RF
        STR     R2
        LOAD    RD, PCBUF       ; never the program counter's
        LDN     RD
        XOR
        LBZ     GPV
        LDN     R2
        PHI     RF              ; RF = the buffer
        ORI     1
        PLO     RD
        LDI     HIGH(BI)
        PHI     RD
        LDN     RD
        SHR
        LBNF    GPV3
        SHL
        STR     RD
        LBR     GPV
GPV3:   LDI     0
        PLO     RF
        LDN     RD
        LBZ     GPR             ; empty
        ANI     80H
        PHI     RC              ; changed?
        DEC     RD
        LDN     RD              ; its page: gone
        PLO     RC
        GHI     RC
        PLO     RE
        LDI     HIGH(PT)
        PHI     RC
        LDI     0
        STR     RC
        GLO     RE
        LBZ     GPR
        LOAD    RD, DYNPG       ; (only the dynamic memory is ever written)
        LDN     RD
        STR     R2
        GLO     RC
        SM
        LBDF    GPR
        SEP     R4
        DW      PGLBA
        SEP     R4
        DW      KS_IDEWR
        LBDF    ECARD
GPR:    IRX                     ; read the page
        LDN     R2
        DEC     R2
        PLO     RC
        SEP     R4
        DW      PGLBA
        SEP     R4
        DW      KS_IDERD
        LBDF    ECARD
        IRX
        LDX
        PLO     RC
        LDI     HIGH(PT)
        PHI     RC
        GHI     RF
        STR     RC              ; PT: page -> buffer
        PLO     RD
        LDI     HIGH(BI)
        PHI     RD
        GLO     RC
        STR     RD              ; BI: buffer -> page
        INC     RD
        LDI     3
        STR     RD
        GHI     RF
        PLO     RE
        IRX
        LDXA
        PLO     RF
        LDXA
        PHI     RF
        LDXA
        PLO     RD
        LDXA
        PHI     RD
        LDXA
        PLO     R8
        LDXA
        PHI     R8
        LDXA
        PLO     R7
        LDX
        PHI     R7
        GLO     RE
        SEP     R5
; PGLBA: RC.0 = a page -> R8:R7 = its sector: in the work file if it is dynamic memory. RF, RC.0 kept.
PGLBA:  GHI     RF
        STXD
        LOAD    RF, DYNPG
        LDN     RF
        STR     R2
        GLO     RC
        SM
        LBDF    PL1
        LOAD    RF, WEXT
        LBR     PL2
PL1:    LOAD    RF, SEXT
PL2:    SEP     R4
        DW      EXLBA
        IRX
        LDX
        PHI     RF
        LDI     0
        PLO     RF
        SEP     R5
; EXLBA: RF -> a file's pieces (how many; each: its first page, 4 bytes = its sector less that page) -> R8:R7
EXLBA:  LDA     RF
        PHI     RC
EX1:    LDN     RF
        STR     R2
        GLO     RC
        SM
        LBNF    EX2
        INC     RF
        LDA     RF
        PHI     R8
        LDA     RF
        PLO     R8
        LDA     RF
        PHI     R7
        LDA     RF
        PLO     R7
        GHI     RC
        SMI     1
        PHI     RC
        LBNZ    EX1
EX2:    GLO     RC
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        GLO     R8
        ADCI    0
        PLO     R8
        GHI     R8
        ADCI    0
        PHI     R8
        SEP     R5
; SETPC: D = a page, RF = an offset in it (0-512): the program goes on there. NEXTPG: on the next page.
SETPC:  PLO     RE
        LOAD    RC, PCPG
        GLO     RE
        STR     RC
        SEP     R4
        DW      GETPG
        PLO     RE
        LOAD    RC, PCBUF
        GLO     RE
        STR     RC
        STR     R2
        GHI     RF
        ADD
        PHI     RA
        GLO     RF
        PLO     RA
        SEP     R5
NEXTPG: GHI     RF
        STXD
        GLO     RF
        STXD
        LDI     0
        PHI     RF
        PLO     RF
        LOAD    RC, PCPG
        LDN     RC
        ADI     1
        SEP     R4
        DW      SETPC
        IRX
        LDXA
        PLO     RF
        LDX
        PHI     RF
        SEP     R5

; ---- memory: RF = an address, moved on. GETB -> D; GETW -> RD; PUTB RD.0; PUTW RD. RC used.
GBM:    GHI     RF
        SHR
        SEP     R4
        DW      GETPG
GETB:   GHI     RF
        SHR                     ; DF: which half of the page
        PLO     RC
        LDI     HIGH(PT)
        PHI     RC
        LDN     RC
        LBZ     GBM
        PLO     RE
        ORI     1
        PLO     RC
        LDI     HIGH(BI)
        PHI     RC
        LDN     RC
        ORI     1
        STR     RC
        GLO     RE
        ADCI    0
        PHI     RC
        GLO     RF
        PLO     RC
        INC     RF
        LDN     RC
        SEP     R5
GWM:    GHI     RF
        SHR
        SEP     R4
        DW      GETPG
GETW:   GHI     RF
        SHR
        PLO     RC
        LDI     HIGH(PT)
        PHI     RC
        LDN     RC
        LBZ     GWM
        PLO     RE
        ORI     1
        PLO     RC
        LDI     HIGH(BI)
        PHI     RC
        LDN     RC
        ORI     1
        STR     RC
        GLO     RE
        ADCI    0
        PHI     RC
        GLO     RF
        PLO     RC
        LDA     RC
        PHI     RD
        INC     RF
        GLO     RF
        LBZ     GW2             ; (the low byte may be on the next page)
        LDN     RC
        PLO     RD
        INC     RF
        SEP     R5
GW2:    SEP     R4
        DW      GETB
        PLO     RD
        SEP     R5
PBM:    GHI     RF
        SHR
        SEP     R4
        DW      GETPG
PUTB:   GHI     RF
        SHR
        PLO     RC
        LDI     HIGH(PT)
        PHI     RC
        LDN     RC
        LBZ     PBM
        PLO     RE
        ORI     1
        PLO     RC
        LDI     HIGH(BI)
        PHI     RC
        LDN     RC
        ORI     81H
        STR     RC
        GLO     RE
        ADCI    0
        PHI     RC
        GLO     RF
        PLO     RC
        GLO     RD
        STR     RC
        INC     RF
        SEP     R5
PWM:    GHI     RF
        SHR
        SEP     R4
        DW      GETPG
PUTW:   GHI     RF
        SHR
        PLO     RC
        LDI     HIGH(PT)
        PHI     RC
        LDN     RC
        LBZ     PWM
        PLO     RE
        ORI     1
        PLO     RC
        LDI     HIGH(BI)
        PHI     RC
        LDN     RC
        ORI     81H
        STR     RC
        GLO     RE
        ADCI    0
        PHI     RC
        GLO     RF
        PLO     RC
        GHI     RD
        STR     RC
        INC     RC
        INC     RF
        GLO     RF
        LBZ     PUTB
        GLO     RD
        STR     RC
        INC     RF
        SEP     R5

; ---- variables: D = its number. GETVAR -> RD, PUTVAR RD (kept). 0 is the stack: PEEKV, POKEV read and change its top
;   in place. RC, RF used.
PEEKV:  LBNZ    GETVAR
        SEP     R4
        DW      GVPOP
        INC     RB
        INC     RB
        SEP     R5
GETVAR: LBZ     GVPOP
        SMI     16
        LBDF    GVG
        SEP     R4
        DW      LOCAL
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        SEP     R5
GVPOP:  DEC     RB
        LDN     RB
        PLO     RD
        DEC     RB
        LDN     RB
        PHI     RD
        SEP     R5
GVG:    SEP     R4
        DW      GLOBAL
        LBR     GETW
POKEV:  LBNZ    PUTVAR
        DEC     RB
        DEC     RB
PVPUSH: GHI     RD
        STR     RB
        INC     RB
        GLO     RD
        STR     RB
        INC     RB
        SEP     R5
PUTVAR: LBZ     PVPUSH
        SMI     16
        LBDF    PVG
        SEP     R4
        DW      LOCAL
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        SEP     R5
PVG:    SEP     R4
        DW      GLOBAL
        LBR     PUTW
LOCAL:  ADI     15              ; D = a local's number - 16 -> RF = where it is (FP + 2 x (its number - 1))
        SHL
        STR     R2
        LOAD    RC, FPV + 1
        LDN     RC
        ADD
        PLO     RF
        DEC     RC
        LDN     RC
        ADCI    0
        PHI     RF
        SEP     R5
GLOBAL: SHL                     ; D = a global's number, 0-239 -> RF = its address
        STR     R2
        LDI     0
        SHLC
        PLO     RE
        LOAD    RC, GLOBV + 1
        LDN     RC
        ADD
        PLO     RF
        DEC     RC
        GLO     RE
        STR     R2
        LDN     RC
        ADC
        PHI     RF
        SEP     R5

; ---- the arithmetic and the tests
OADD:   GLO     R7
        STR     R2
        GLO     R8
        ADD
        PLO     RD
        GHI     R7
        STR     R2
        GHI     R8
        ADC
        PHI     RD
        LBR     STORE
OSUB:   GLO     R7
        STR     R2
        GLO     R8
        SM
        PLO     RD
        GHI     R7
        STR     R2
        GHI     R8
        SMB
        PHI     RD
        LBR     STORE
OOR:    GLO     R7
        STR     R2
        GLO     R8
        OR
        PLO     RD
        GHI     R7
        STR     R2
        GHI     R8
        OR
        PHI     RD
        LBR     STORE
OAND:   GLO     R7
        STR     R2
        GLO     R8
        AND
        PLO     RD
        GHI     R7
        STR     R2
        GHI     R8
        AND
        PHI     RD
        LBR     STORE
ONOT:   GLO     R8
        XRI     0FFH
        PLO     RD
        GHI     R8
        XRI     0FFH
        PHI     RD
        LBR     STORE
OMUL:   SEP     R4
        DW      MUL
        LBR     STORE
ODIV:   SEP     R4
        DW      SDIV
        LBR     STORE
OMOD:   SEP     R4
        DW      SDIV
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        LBR     STORE
MUL:    LDI     0               ; RD = R8 x R7 (16 bits). R8, R7, RC used
        PHI     RD
        PLO     RD
MU1:    GHI     R7
        SHR
        PHI     R7
        GLO     R7
        SHRC
        PLO     R7
        LBNF    MU2
        GLO     R8
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     R8
        STR     R2
        GHI     RD
        ADC
        PHI     RD
MU2:    GLO     R8
        SHL
        PLO     R8
        GHI     R8
        SHLC
        PHI     R8
        GLO     R7
        LBNZ    MU1
        GHI     R7
        LBNZ    MU1
        SEP     R5
SDIV:   GHI     R8              ; RD = R8 / R7, RF = what is left (its sign R8's); towards 0
        STXD
        STR     R2
        GHI     R7
        XOR
        STXD                    ; (the answer's sign)
        GHI     R8
        SHL
        LBNF    SD1
        GLO     R8
        SDI     0
        PLO     R8
        GHI     R8
        SDBI    0
        PHI     R8
SD1:    GHI     R7
        SHL
        LBNF    SD2
        GLO     R7
        SDI     0
        PLO     R7
        GHI     R7
        SDBI    0
        PHI     R7
SD2:    SEP     R4
        DW      UDIV
        IRX
        LDXA
        SHL
        LBNF    SD3
        GLO     RD
        SDI     0
        PLO     RD
        GHI     RD
        SDBI    0
        PHI     RD
SD3:    LDX
        SHL
        LBNF    SD4
        GLO     RF
        SDI     0
        PLO     RF
        GHI     RF
        SDBI    0
        PHI     RF
SD4:    SEP     R5
UDIV:   GHI     R7              ; RD = R8 / R7, RF = what is left; no signs. RC used
        LBNZ    UD0
        GLO     R7
        LBZ     EDIV0
UD0:    GHI     R8
        PHI     RD
        GLO     R8
        PLO     RD
        LDI     0
        PHI     RF
        PLO     RF
        LDI     16
        PLO     RC
UD1:    GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     RF
        SHLC
        PLO     RF
        GHI     RF
        SHLC
        PHI     RF
        GLO     R7
        STR     R2
        GLO     RF
        SM
        PHI     RC
        GHI     R7
        STR     R2
        GHI     RF
        SMB
        LBNF    UD2
        PHI     RF
        GHI     RC
        PLO     RF
        INC     RD
UD2:    DEC     RC
        GLO     RC
        LBNZ    UD1
        SEP     R5
SCMP:   GLO     R7              ; DF = 1: R8 >= R7, with signs
        STR     R2
        GLO     R8
        SM
        GHI     R7
        XRI     80H
        STR     R2
        GHI     R8
        XRI     80H
        SMB
        SEP     R5
OJE:    GLO     R7
        STR     R2
        GLO     R8
        XOR
        LBNZ    JE2
        GHI     R7
        STR     R2
        GHI     R8
        XOR
        LBZ     BRT
JE2:    GHI     R0              ; the third and the fourth, if there are
        SMI     3
        LBNF    BRF
        LOAD    RC, ARGS + 4
JE3:    LDA     RC
        STR     R2
        GHI     R8
        XOR
        PLO     RE
        LDA     RC
        STR     R2
        GLO     R8
        XOR
        STR     R2
        GLO     RE
        OR
        LBZ     BRT
        GHI     R0
        SMI     1
        PHI     R0
        SMI     3
        LBDF    JE3
        LBR     BRF
ODECC:  GLO     R8
        SEP     R4
        DW      PEEKV
        DEC     RD
        LBR     OINC2
OINCC:  GLO     R8
        SEP     R4
        DW      PEEKV
        INC     RD
OINC2:  GLO     R8
        SEP     R4
        DW      POKEV
        GHI     RD
        PHI     R8
        GLO     RD
        PLO     R8
        GLO     R0              ; dec_chk: < ? inc_chk: > ?
        XRI     8
        LBNZ    OJG
OJL:    SEP     R4
        DW      SCMP
        LBNF    BRT
        LBR     BRF
OJG:    SEP     R4              ; R8 > R7: not R7 >= R8
        DW      SWAP
        LBR     OJL
SWAP:   GLO     R7
        PLO     RE
        GLO     R8
        PLO     R7
        GLO     RE
        PLO     R8
        GHI     R7
        PLO     RE
        GHI     R8
        PHI     R7
        GLO     RE
        PHI     R8
        SEP     R5
OTEST:  GLO     R7              ; all of R7's bits in R8?
        STR     R2
        GLO     R8
        AND
        XOR
        LBNZ    BRF
        GHI     R7
        STR     R2
        GHI     R8
        AND
        XOR
        LBNZ    BRF
        LBR     BRT
OJZ:    GLO     R8
        LBNZ    BRF
        GHI     R8
        LBNZ    BRF
        LBR     BRT
OINC:   GLO     R8
        SEP     R4
        DW      PEEKV
        INC     RD
        LBR     ODEC2
ODEC:   GLO     R8
        SEP     R4
        DW      PEEKV
        DEC     RD
ODEC2:  GLO     R8
        SEP     R4
        DW      POKEV
        LBR     NEXT
OSTORE: GHI     R7
        PHI     RD
        GLO     R7
        PLO     RD
        LBR     ODEC2
OLOAD:  GLO     R8
        SEP     R4
        DW      PEEKV
        LBR     STORE
OPUSH:  GHI     R8
        STR     RB
        INC     RB
        GLO     R8
        STR     RB
        INC     RB
        LBR     NEXT
OPULL:  SEP     R4
        DW      GVPOP
        GLO     R8
        SEP     R4
        DW      PUTVAR
        LBR     NEXT
OPOP:   DEC     RB
        DEC     RB
        LBR     NEXT
OJUMP:  GHI     R8
        PHI     RD
        GLO     R8
        PLO     RD
        LBR     BR4
ORET:   GHI     R8
        PHI     RD
        GLO     R8
        PLO     RD
        LBR     RETV
ORETP:  SEP     R4
        DW      GVPOP
        LBR     RETV

; ---- memory instructions
INDEXW: GLO     R7              ; RF = R8 + 2 x R7
        SHL
        PLO     R7
        GHI     R7
        SHLC
        PHI     R7
INDEXB: GLO     R7              ; RF = R8 + R7
        STR     R2
        GLO     R8
        ADD
        PLO     RF
        GHI     R7
        STR     R2
        GHI     R8
        ADC
        PHI     RF
        SEP     R5
OLOADW: SEP     R4
        DW      INDEXW
        SEP     R4
        DW      GETW
        LBR     STORE
OLOADB: SEP     R4
        DW      INDEXB
        SEP     R4
        DW      GETB
        LBR     STORED
OSTRW:  SEP     R4
        DW      INDEXW
        SEP     R4
        DW      ARG3
        SEP     R4
        DW      PUTW
        LBR     NEXT
OSTRB:  SEP     R4
        DW      INDEXB
        SEP     R4
        DW      ARG3
        SEP     R4
        DW      PUTB
        LBR     NEXT
ARG3:   LOAD    RC, ARGS + 4
        LDA     RC
        PHI     RD
        LDN     RC
        PLO     RD
        SEP     R5

; ---- objects. OBJn: D = an object -> RF = its entry + n (4 parent, 5 sibling, 6 child, 7 properties). RC used.
OBJ0:   PLO     RC
        LDI     0
        LBR     OBX
OBJ4:   PLO     RC
        LDI     4
        LBR     OBX
OBJ5:   PLO     RC
        LDI     5
        LBR     OBX
OBJ6:   PLO     RC
        LDI     6
        LBR     OBX
OBJ7:   PLO     RC
        LDI     7
OBX:    STR     R2              ; RF = 8 x RC.0
        LDI     0
        PHI     RF
        GLO     RC
        SHL
        PLO     RF
        GHI     RF
        SHLC
        PHI     RF
        GLO     RF
        SHL
        PLO     RF
        GHI     RF
        SHLC
        PHI     RF
        GLO     RF
        SHL
        PLO     RF
        GHI     RF
        SHLC
        PHI     RF
        GLO     RF              ; + n
        ADD
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        GLO     RC              ; + RC.0
        STR     R2
        GLO     RF
        ADD
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        LOAD    RC, OB53 + 1    ; + the table (less the 9 of object 0, plus 62 of defaults)
        LDN     RC
        STR     R2
        GLO     RF
        ADD
        PLO     RF
        DEC     RC
        LDN     RC
        STR     R2
        GHI     RF
        ADC
        PHI     RF
        SEP     R5
OJIN:   GLO     R8
        SEP     R4
        DW      OBJ4
        SEP     R4
        DW      GETB
        STR     R2
        GLO     R7
        XOR
        LBZ     BRT
        LBR     BRF
OPAR:   GLO     R8
        SEP     R4
        DW      OBJ4
        SEP     R4
        DW      GETB
        LBR     STORED
OSIB:   GLO     R8
        SEP     R4
        DW      OBJ5
        LBR     OCH2
OCHILD: GLO     R8
        SEP     R4
        DW      OBJ6
OCH2:   SEP     R4
        DW      GETB
        PLO     RD
        PLO     R8
        LDI     0
        PHI     RD
        SEP     R9
        SEP     R4
        DW      PUTVAR
        GLO     R8
        LBZ     BRF
        LBR     BRT
; ATTR: object R8.0, attribute R7.0 -> RF = where its byte is, R7.1 = its bit
ATTR:   GLO     R8
        SEP     R4
        DW      OBJ0
        GLO     R7
        SHR
        SHR
        SHR
        STR     R2
        GLO     RF
        ADD
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        LDI     80H
        PHI     R7
        GLO     R7
        ANI     7
        PLO     R7
AT1:    GLO     R7
        LBZ     AT2
        DEC     R7
        GHI     R7
        SHR
        PHI     R7
        LBR     AT1
AT2:    SEP     R5
OTATT:  SEP     R4
        DW      ATTR
        SEP     R4
        DW      GETB
        STR     R2
        GHI     R7
        AND
        LBZ     BRF
        LBR     BRT
OSATT:  SEP     R4
        DW      ATTR
        SEP     R4
        DW      GETB
        STR     R2
        GHI     R7
        OR
OSA2:   PLO     RD
        DEC     RF
        SEP     R4
        DW      PUTB
        LBR     NEXT
OCATT:  SEP     R4
        DW      ATTR
        SEP     R4
        DW      GETB
        STR     R2
        GHI     R7
        XRI     0FFH
        AND
        LBR     OSA2
; REMOVE: object R8.0 out of its parent. R8, R7 kept; TMP used
REMOVE: GLO     R8
        SEP     R4
        DW      OBJ5
        SEP     R4
        DW      GETB            ; its sibling
        STXD
        GLO     R8
        SEP     R4
        DW      OBJ4
        SEP     R4
        DW      GETB            ; its parent
        LBZ     RM9
        SEP     R4
        DW      OBJ6
RM1:    SEP     R4              ; the byte at RF: this object? else on along the siblings
        DW      GETB
        LBZ     RM8             ; (not there: a broken tree)
        PLO     RD
        STR     R2
        GLO     R8
        XOR
        LBZ     RM2
        GLO     RD
        SEP     R4
        DW      OBJ5
        LBR     RM1
RM2:    DEC     RF
        IRX
        LDN     R2
        DEC     R2
        PLO     RD
        SEP     R4
        DW      PUTB
RM8:    GLO     R8              ; parent and sibling 0
        SEP     R4
        DW      OBJ4
        LDI     0
        PHI     RD
        PLO     RD
        SEP     R4
        DW      PUTW
RM9:    IRX
        SEP     R5
OREM:   SEP     R4
        DW      REMOVE
        LBR     NEXT
OINS:   SEP     R4
        DW      REMOVE
        GLO     R7              ; the new parent's child becomes the sibling
        SEP     R4
        DW      OBJ6
        SEP     R4
        DW      GETB
        PLO     RD
        GLO     R7
        PHI     RD
        GLO     R8
        SEP     R4
        DW      OBJ4
        SEP     R4
        DW      PUTW            ; (parent, sibling)
        GLO     R7
        SEP     R4
        DW      OBJ6
        GLO     R8
        PLO     RD
        SEP     R4
        DW      PUTB
        LBR     NEXT
; PROPT: object R8.0 -> RF = its first property. FINDP: property R7.0 of it -> RF = its data, D = its bytes - 1;
;   DF = 1: it has none
PROPT:  GLO     R8
        SEP     R4
        DW      OBJ7
        SEP     R4
        DW      GETW
        GHI     RD
        PHI     RF
        GLO     RD
        PLO     RF
        SEP     R4
        DW      GETB            ; its name's words
        SHL
        PLO     RE
        LDI     0
        SHLC
        STR     R2
        GHI     RF
        ADD
        PHI     RF
        GLO     RE
        LBR     ADDRF
FINDP:  SEP     R4
        DW      PROPT
FP1:    SEP     R4
        DW      GETB
        LBZ     FP9
        PLO     RD
        ANI     1FH
        STR     R2
        GLO     R7
        SM                      ; wanted - this one
        LBZ     FP2
        LBDF    FP9             ; (they go down)
        GLO     RD
        SHR
        SHR
        SHR
        SHR
        SHR
        ADI     1
        SEP     R4
        DW      ADDRF
        LBR     FP1
FP2:    GLO     RD
        SHR
        SHR
        SHR
        SHR
        SHR
        PLO     RE
        LDI     0
        SHR
        GLO     RE
        SEP     R5
FP9:    SMI     0
        SEP     R5
ADDRF:  STR     R2              ; RF + D
        GLO     RF
        ADD
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        SEP     R5
OGPROP: SEP     R4
        DW      FINDP
        LBDF    GP2
        LBNZ    GP1
        SEP     R4
        DW      GETB
        LBR     STORED
GP1:    SEP     R4
        DW      GETW
        LBR     STORE
GP2:    LOAD    RC, OBJT        ; the default: the table's word R7 - 1
        LDA     RC
        PHI     RF
        LDN     RC
        PLO     RF
        GLO     R7
        SMI     1
        SHL
        SEP     R4
        DW      ADDRF
        LBR     GP1
OGPADR: SEP     R4
        DW      FINDP
        LDI     0
        LBDF    STORED
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        LBR     STORE
OGPNXT: GLO     R7
        LBNZ    GN1
        SEP     R4
        DW      PROPT
        LBR     GN2
GN1:    SEP     R4
        DW      FINDP
        LBDF    EPROP
        ADI     1
        SEP     R4
        DW      ADDRF
GN2:    SEP     R4
        DW      GETB
        ANI     1FH
        LBR     STORED
OGPLEN: GHI     R8
        PHI     RF
        STR     R2
        GLO     R8
        PLO     RF
        OR
        LBZ     STORED
        DEC     RF
        SEP     R4
        DW      GETB
        SHR
        SHR
        SHR
        SHR
        SHR
        ADI     1
        LBR     STORED
OPPROP: SEP     R4
        DW      FINDP
        LBDF    EPROP
        PLO     R7
        SEP     R4
        DW      ARG3
        GLO     R7
        LBZ     PP1
        SEP     R4
        DW      PUTW
        LBR     NEXT
PP1:    SEP     R4
        DW      PUTB
        LBR     NEXT

; ---- text. PRTXT: at the program counter, which goes past it. R7.0 the alphabet, R7.1 what comes next: 0 a
;   character, 1-3 an abbreviation's number, 4 5 the halves of a character by its code (R8.0). RD the word.
PRTXT:  LDI     0
        PHI     R7
        PLO     R7
PX1:    SEP     R9
        PHI     RD
        SEP     R9
        PLO     RD
        GHI     RD
        SHR
        SHR
        ANI     1FH
        SEP     R4
        DW      ZCH
        GLO     RD
        SHR
        SHR
        SHR
        SHR
        SHR
        STR     R2
        GHI     RD
        ANI     3
        SHL
        SHL
        SHL
        OR
        SEP     R4
        DW      ZCH
        GLO     RD
        ANI     1FH
        SEP     R4
        DW      ZCH
        GHI     RD
        ANI     80H
        LBZ     PX1
        SEP     R5
ZCH:    PHI     R8              ; one z-character. RD kept
        GHI     R7
        LBNZ    ZC5
        GHI     R8
        LBZ     ZCSP
        SMI     4
        LBNF    ZCAB
        SMI     2
        LBNF    ZCSH
        PHI     R8              ; (its number - 6)
        GLO     R7
        LBZ     ZCA0
        SMI     1
        LBZ     ZCA1
        GHI     R8
        LBZ     ZCES
        ADI     LOW(A2T)
        PLO     RF
        LDI     HIGH(A2T)
        ADCI    0
        PHI     RF
        LDI     0
        PLO     R7
        LDN     RF
        LBR     OUTC
ZCSP:   PLO     R7
        LDI     ' '
        LBR     OUTC
ZCA0:   GHI     R8
        ADI     'a'
        LBR     OUTC
ZCA1:   PLO     R7
        GHI     R8
        ADI     'A'
        LBR     OUTC
ZCAB:   GHI     R8
        PHI     R7
        LDI     0
        PLO     R7
        SEP     R5
ZCSH:   GHI     R8
        SMI     3
        PLO     R7
        SEP     R5
ZCES:   PLO     R7
        LDI     4
        PHI     R7
        SEP     R5
ZC5:    SMI     4
        LBZ     ZC6
        LBNF    ZC7
        LDI     0               ; the code's low half
        PHI     R7
        GHI     R8
        STR     R2
        GLO     R8
        OR
        LBZ     ZC9
        LBR     OUTC
ZC6:    GHI     R8              ; its high half
        SHL
        SHL
        SHL
        SHL
        SHL
        PLO     R8
        LDI     5
        PHI     R7
ZC9:    SEP     R5
ZC7:    ADI     3               ; an abbreviation: R7.1 - 1, 32 of each
        SHL
        SHL
        SHL
        SHL
        SHL
        STR     R2
        GHI     R8
        ADD
        SHL
        PLO     RE              ; (96 x 2 at most)
        GHI     RD
        STXD
        GLO     RD
        STXD
        LOAD    RC, ABBRV
        LDA     RC
        PHI     RF
        LDN     RC
        PLO     RF
        GLO     RE
        SEP     R4
        DW      ADDRF
        SEP     R4
        DW      GETW
        SEP     R4
        DW      PRPACK
        LDI     0
        PHI     R7
        PLO     R7
        IRX
        LDXA
        PLO     RD
        LDX
        PHI     RD
        SEP     R5
PRPACK: GLO     RD              ; the text at RD, a packed address
        SHL
        PLO     RF
        LDI     0
        SHLC
        PHI     RF
        GHI     RD
        LBR     PRAT
PRBYTE: GLO     RD              ; the text at RD, an address
        PLO     RF
        GHI     RD
        ANI     1
        PHI     RF
        GHI     RD
        SHR
PRAT:   PLO     RE              ; the text at page D, offset RF; the program counter kept
        LOAD    RC, PCPG
        LDA     RC
        STXD
        LDN     RC
        STR     R2
        GHI     RA
        SM
        STXD
        GLO     RA
        STXD
        GLO     RE
        SEP     R4
        DW      SETPC
        SEP     R4
        DW      PRTXT
        IRX
        LDXA
        PLO     RF
        LDXA
        PHI     RF
        LDX
        LBR     SETPC
; ---- the screen: row 1 the status line, rows 2 to 24 the text, which scrolls. Whole words go to the next line.
; OUTC: D to the text (13 a new line), or to the status line (OMODE = 1). RC, RF used, no other.
OUTC:   PHI     RF
        LOAD    RC, OMODE
        LDN     RC
        LBNZ    OUTS
        GHI     RF
        XRI     13
        LBZ     OUTNL
        XRI     13 XOR ' '
        LBZ     OUTSP
        LOAD    RC, WCNT        ; into the word
        LDN     RC
        PLO     RF
        ADI     1
        STR     RC
        GLO     RF
        ADI     LOW(WBUF)
        PLO     RC
        LDI     HIGH(WBUF)
        PHI     RC
        GHI     RF
        STR     RC
        GLO     RF
        XRI     78
        LBZ     FLUSH           ; (a word as long as a line)
        SEP     R5
OUTSP:  SEP     R4
        DW      FLUSH
        LOAD    RC, COL
        LDN     RC
        SMI     79
        LBDF    OU9             ; (the line's end: no space)
        ADI     80
        STR     RC
        LDI     ' '
        LBR     TXB
OUTS:   LOAD    RC, SLIM        ; the status line: to SLIM only
        LDA     RC
        STR     R2
        LDN     RC              ; (SCOL)
        XOR
        LBZ     OU9
        LDN     RC
        ADI     1
        STR     RC
        GHI     RF
        LBR     TXB
OU9:    SEP     R5
OUTNL:  SEP     R4
        DW      FLUSH
NLINE:  LDI     13
        SEP     R4
        DW      TXB
        LDI     10
        SEP     R4
        DW      TXB
        LOAD    RC, COL
        LDI     0
        STR     RC
        INC     RC              ; (LINES)
        LDN     RC
        ADI     1
        STR     RC
        XRI     22
        LBNZ    OU9
        SEP     R4              ; the screen is full of new text
        DW      TPIN
        DB      '[More]',0
        SEP     R4
        DW      GETK
        SEP     R4
        DW      TPIN
        DB      13,27,'[K',0
        LOAD    RC, LINES
        LDI     0
        STR     RC
        SEP     R5
; FLUSH: the word put together to the screen, on the next line if this one has no room (79 columns)
FLUSH:  LOAD    RC, COL
        LDN     RC
        STR     R2
        LOAD    RC, WCNT
        LDN     RC
        LBZ     OU9
        PLO     RF
        ADD
        SMI     80
        LBNF    FL1
        GLO     RF
        STXD
        SEP     R4
        DW      NLINE
        IRX
        LDX
        PLO     RF
FL1:    LOAD    RC, COL
        LDN     RC
        STR     R2
        GLO     RF
        ADD
        STR     RC
        LOAD    RC, WCNT
        LDI     0
        STR     RC
        LOAD    RC, WBUF
FL2:    LDA     RC
        SEP     R4
        DW      TXB
        DEC     RF
        GLO     RF
        LBNZ    FL2
        SEP     R5
; TXB: D to the screen, by the UART itself. No register is used; a key that comes is kept.
TXB:    STXD
TB1:    LDI     15H             ; the UART's status
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        ANI     01H
        LBZ     TB2
        LDN     R2              ; (the status goes along)
        SEP     R4
        DW      RXGOT
        LDI     15H             ; (the ring may be full, and the key there still)
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
TB2:    LDN     R2              ; free to send?
        ANI     20H
        LBZ     TB1
        LDI     10H
        STR     R2
        OUT     SELPORT
        OUT     DATPORT         ; (the character, under it)
        DEC     R2
        SEP     R5
; TPIN: the text after the call, to the screen as it is
TPIN:   LDA     R6
        LBZ     OU9
        SEP     R4
        DW      TXB
        LBR     TPIN
; OPIN: the text after the call, by OUTC
OPIN:   LDA     R6
        LBZ     OU9
        SEP     R4
        DW      OUTC
        LBR     OPIN
; RXPOLL: a key that has come goes into the ring (32), and those right behind it. Every register kept (D aside).
;   The UART holds ONE byte and an arrow key is three back to back (ESC [ A), 58 instructions each: once one is read the
;   next is waited for in a loop short enough to miss none. Bit 7 set: something before it was lost while the program
;   was busy (the UART's overrun bit; reading the status clears it, so a status read elsewhere is handed on: RXGOT).
;   The ring full: the key stays in the UART. An 8-bit character: dropped. (ttykey.inc says more)
RXPOLL: LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        ANI     01H
        LBZ     OU9
        LDN     R2
RXGOT:  PLO     RE              ; (D = the status just read, a byte there)
        GLO     RD
        STXD
        GHI     RD
        STXD
        GLO     RF
        STXD
        GHI     RF
        STXD
RXG1:   LOAD    RD, KTAIL       ; room in the ring?
        LDN     RD
        ADI     1
        ANI     1FH
        PLO     RF              ; RF.0 = the new tail
        STR     R2
        DEC     RD
        LDN     RD
        XOR
        LBZ     RXG5            ; full
        INC     RD
        LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        PHI     RF
        SHL
        LBDF    RXG7
        LDI     15H             ; the status again: the loss may have come between the two reads
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        GLO     RE
        OR
        ANI     02H
        LBZ     RXG2
        GHI     RF
        ORI     80H
        PHI     RF
RXG2:   GLO     RF
        STR     RD
        SMI     1
        ANI     1FH
        ORI     LOW(RING)
        PLO     RD
        LDI     HIGH(RING)
        PHI     RD
        GHI     RF
        STR     RD
RXG7:   LDI     10              ; the next one: about a character's time
        PLO     RD
RXG3:   LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        PLO     RE
        ANI     01H
        LBNZ    RXG1
        DEC     RD
        GLO     RD
        LBNZ    RXG3
RXG8:   IRX
        LDXA
        PHI     RF
        LDXA
        PLO     RF
        LDXA
        PHI     RD
        LDX
        PLO     RD
        SEP     R5
RXG5:   GLO     RE              ; full: the key stays in the UART; one lost there: the ring's newest is made 80H
        ANI     02H
        LBZ     RXG8
        GLO     RF
        SMI     2
        ANI     1FH
        ORI     LOW(RING)
        PLO     RD
        LDI     HIGH(RING)
        PHI     RD
        LDI     80H
        STR     RD
        LBR     RXG8
; POPK: DF = 1, D = the oldest key; DF = 0: none. RC used
POPK:   LOAD    RC, KHEAD
        LDA     RC
        STR     R2
        LDN     RC
        XOR
        LBZ     PO9
        DEC     RC
        LDN     R2
        ADI     1
        ANI     1FH
        STR     RC
        LDN     R2
        ORI     LOW(RING)
        PLO     RC
        LDI     HIGH(RING)
        PHI     RC
        SMI     0
        LDN     RC
        SEP     R5
PO9:    ADI     0
        SEP     R5
; GETK: D = a key (waits). GETKR: with its bit 7 (something lost before it). The random numbers go on while it waits
;   (not with -s). RC used
GETK:   SEP     R4
        DW      GETKR
        ANI     7FH
        SEP     R5
GETKR:   SEP     R4
        DW      POPK
        LBDF    OU9
        LOAD    RC, FIXED
        LDN     RC
        LBNZ    GK1
        LOAD    RC, RNDV + 1
        LDN     RC
        ADI     1
        STR     RC
        DEC     RC
        LDN     RC
        ADCI    0
        STR     RC
GK1:    SEP     R4
        DW      RXPOLL
        LBR     GETKR
; ESCW: the next key if it comes at once (about 60 ms): DF = 1
ESCW:   LDI     0
        PLO     RF
EW1:    SEP     R4
        DW      POPK
        LBDF    OU9
        SEP     R4
        DW      RXPOLL
        DEC     RF
        GLO     RF
        LBNZ    EW1
        SHR
        SEP     R5
; RKEY: D = a key: the arrows and so on as KUP to KDEL, Esc alone 1BH, another sequence 0. RC RF used (RF.1 = the character)
RKEY:   SEP     R4
        DW      GETKR
        PHI     RF
        SHL
        LBDF    RKL
RKA:    GHI     RF
        XRI     1BH
        LBZ     RK1
        GHI     RF
        SEP     R5
RK1:    SEP     R4
        DW      ESCW
        LBNF    RKE
        PHI     RF
        SHL
        LBDF    RKL
        GHI     RF
        XRI     '['
        LBZ     RK2
        XRI     '[' XOR 'O'
        LBNZ    RK0
RK2:    SEP     R4
        DW      ESCW
        LBNF    RK0
        PHI     RF
        SHL
        LBDF    RKL
        GHI     RF
        SMI     40H
        LBDF    RKT             ; a letter
RK3:    SEP     R4              ; digits: to the end
        DW      ESCW
        LBNF    RK0
        STR     R2
        SHL
        LBDF    RK4
        LDN     R2
        SMI     40H
        LBNF    RK3
; RKT: RF.1 in KEYT -> D (0: not there)
RKT:    LOAD    RC, KEYT
RK6:    LDA     RC
        LBZ     OU9
        STR     R2
        GHI     RF
        XOR
        LBZ     RK7
        INC     RC
        LBR     RK6
RK7:    LDN     RC
        SEP     R5
RKE:    LDI     1BH
        SEP     R5
RK0:    LDI     0
        SEP     R5
RK4:    LDN     R2
        PHI     RF
; RKL: RF.1 = a character with something lost before it (ttykey.inc's RKL): [ - an ESC [ whose ESC is gone; KEYT's letters -
;   that key; ~ - nothing; a digit or ; with more behind it - a longer key from there on; 0 - the ring was full, the next
;   is such a character; any other is itself.
RKL:    GHI     RF
        ANI     7FH
        PHI     RF
        LBNZ    RKL0
        SEP     R4
        DW      ESCW
        LBNF    RK0
        PHI     RF
        LBR     RKL
RKL0:   XRI     '['
        LBZ     RK2
        XRI     '[' XOR '~'
        LBZ     RK0
        GHI     RF
        SMI     '0'
        LBNF    RKA
        SMI     12
        LBDF    RKL1
        LOAD    RC, KHEAD       ; (more in the ring?)
        LDA     RC
        STR     R2
        LDN     RC
        XOR
        LBZ     RKA
        LBR     RK3
RKL1:   SEP     R4
        DW      RKT
        LBZ     RKA
        SEP     R5
KEYT:   DB      'A',KUP,'B',KDN,'C',KRT,'D',KLT,'H',KHOME,'F',KEND,'1',KHOME,'7',KHOME,'4',KEND,'8',KEND,'3',KDEL,0
; STATUS: the status line: the room, and the score and moves or the time; then the cursor back
STATUS: SEP     R4
        DW      SLBEG
        LDI     16              ; the room: an object
        SEP     R4
        DW      GETVAR
        GLO     RD
        LBZ     ST1
        PLO     R8
        SEP     R4
        DW      PRNAME
ST1:    LDI     55
        SEP     R4
        DW      SLPAD
        LOAD    RC, SLIM
        LDI     80
        STR     RC
        LOAD    RF, 1
        SEP     R4
        DW      GETB
        ANI     2
        LBNZ    ST5
        SEP     R4
        DW      OPIN
        DB      'Score: ',0
        LDI     17
        SEP     R4
        DW      GETVAR
        SEP     R4
        DW      PRNUM
        SEP     R4
        DW      OPIN
        DB      '  Moves: ',0
        LDI     18
        SEP     R4
        DW      GETVAR
        SEP     R4
        DW      PRNUM
        LBR     SLEND
ST5:    SEP     R4
        DW      OPIN
        DB      'Time: ',0
        LDI     17
        SEP     R4
        DW      GETVAR
        GLO     RD
        SMI     12
        LBDF    ST6
        GLO     RD
ST6:    LBNZ    ST7
        LDI     12
ST7:    PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      PRNUM
        LDI     ':'
        SEP     R4
        DW      OUTC
        LDI     18
        SEP     R4
        DW      GETVAR
        GLO     RD
        SMI     10
        LBDF    ST8
        LDI     '0'
        SEP     R4
        DW      OUTC
ST8:    SEP     R4
        DW      PRNUM
        LDI     17
        SEP     R4
        DW      GETVAR
        GLO     RD
        SMI     12
        LDI     'a'
        LBNF    ST9
        LDI     'p'
ST9:    PHI     RD
        LDI     ' '
        SEP     R4
        DW      OUTC
        GHI     RD
        SEP     R4
        DW      OUTC
        LDI     'm'
        SEP     R4
        DW      OUTC
SLEND:  LDI     80              ; its end: spaces to column 80, then the cursor back in the text (CURS)
        SEP     R4
        DW      SLPAD
        LOAD    RC, OMODE
        LDI     0
        STR     RC
        SEP     R4
        DW      TPIN
        DB      27,'[m',0
        LOAD    RC, COL
        LDN     RC
CURS:   ADI     1               ; the cursor to row 24, column D + 1
        STXD
        SEP     R4
        DW      TPIN
        DB      27,'[24;',0
        IRX
        LDX
        LDI     0
        PHI     RF
        LDN     R2
CU1:    SMI     10
        LBNF    CU2
        PLO     RF
        GHI     RF
        ADI     1
        PHI     RF
        GLO     RF
        LBR     CU1
CU2:    ADI     '0' + 10
        PLO     RF
        GHI     RF
        ADI     '0'
        SEP     R4
        DW      TXB
        GLO     RF
        SEP     R4
        DW      TXB
        LDI     'H'
        LBR     TXB
SLBEG:  SEP     R4
        DW      TPIN
        DB      27,'[1;1H',27,'[7m',0
        LOAD    RC, OMODE
        LDI     1
        STR     RC
        INC     RC              ; (SLIM)
        LDI     54
        STR     RC
        INC     RC              ; (SCOL)
        LDI     0
        STR     RC
        LDI     ' '
        LBR     OUTC
SLPAD:  STR     R2              ; spaces to column D
        LOAD    RC, SCOL
        LDN     RC
        SM
        LBDF    OU9
        LDN     R2
        STXD
        LDN     RC
        ADI     1
        STR     RC
        LDI     ' '
        SEP     R4
        DW      TXB
        IRX
        LDX
        LBR     SLPAD
OPRINT: SEP     R4
        DW      PRTXT
        LBR     NEXT
OPRRET: SEP     R4
        DW      PRTXT
        SEP     R4
        DW      OUTNL
        LBR     RETT
ONL:    SEP     R4
        DW      OUTNL
        LBR     NEXT
OSHOW:  SEP     R4
        DW      FLUSH
        SEP     R4
        DW      STATUS
        LBR     NEXT
OPRADR: SEP     R4
        DW      R8RD
        SEP     R4
        DW      PRBYTE
        LBR     NEXT
OPRPAD: SEP     R4
        DW      R8RD
        SEP     R4
        DW      PRPACK
        LBR     NEXT
OPROBJ: SEP     R4
        DW      PRNAME
        LBR     NEXT
PRNAME: GLO     R8              ; object R8.0's name
        SEP     R4
        DW      OBJ7
        SEP     R4
        DW      GETW
        INC     RD
        LBR     PRBYTE
OPRCH:  GLO     R8
        LBZ     NEXT
        SEP     R4
        DW      OUTC
        LBR     NEXT
OPRNUM: SEP     R4
        DW      R8RD
        SEP     R4
        DW      PRNUM
        LBR     NEXT
PRNUM:  GHI     RD              ; RD, with its sign
        SHL
        LBNF    PN1
        LDI     '-'
        SEP     R4
        DW      OUTC
        GLO     RD
        SDI     0
        PLO     RD
        GHI     RD
        SDBI    0
        PHI     RD
PN1:   LDI     0
        STXD                    ; (the end)
        GHI     RD
        PHI     R8
        GLO     RD
        PLO     R8
PD1:    LDI     0
        PHI     R7
        LDI     10
        PLO     R7
        SEP     R4
        DW      UDIV
        GLO     RF
        ADI     '0'
        STXD
        GHI     RD
        PHI     R8
        STR     R2
        GLO     RD
        PLO     R8
        OR
        LBNZ    PD1
PD2:    IRX
        LDN     R2
        LBZ     PD3
        SEP     R4
        DW      OUTC
        LBR     PD2
PD3:    SEP     R5
R8RD:   GHI     R8
        PHI     RD
        GLO     R8
        PLO     RD
        SEP     R5
; ---- random: n > 0: 1 to n; else the seed
ORAND:  GHI     R8
        SHL
        LBDF    RN2
        GHI     R8
        LBNZ    RN1
        GLO     R8
        LBZ     RN2
RN1:    GHI     R8
        STXD
        GLO     R8
        STXD
        LOAD    RC, RNDV        ; x = 25173 x + 13849
        LDA     RC
        PHI     R8
        LDN     RC
        PLO     R8
        LOAD    R7, 25173
        SEP     R4
        DW      MUL
        LOAD    RC, RNDV + 1
        GLO     RD
        ADI     LOW(13849)
        STR     RC
        PHI     R8              ; (its bytes changed round: the low ones are the least random)
        DEC     RC
        GHI     RD
        ADCI    HIGH(13849)
        STR     RC
        PLO     R8
        IRX
        LDXA
        PLO     R7
        LDX
        PHI     R7
        SEP     R4
        DW      UDIV
        INC     RF
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        LBR     STORE
RN2:    GLO     R8              ; (0: by chance again, as it is)
        LBNZ    RN3
        GHI     R8
        LBZ     STORED
RN3:    LOAD    RC, RNDV
        GHI     R8
        STR     RC
        INC     RC
        GLO     R8
        STR     RC
        LDI     0
        LBR     STORED

; ---- reading a line: R8 = where the text goes, R7 = where the words go
OREAD:  LOAD    RC, TBUF
        GHI     R8
        STR     RC
        INC     RC
        GLO     R8
        STR     RC
        INC     RC
        GHI     R7              ; (PBUF)
        STR     RC
        INC     RC
        GLO     R7
        STR     RC
        GHI     R8
        PHI     RF
        GLO     R8
        PLO     RF
        SEP     R4
        DW      GETB            ; its room
        SMI     1
        STXD
        SEP     R4
        DW      FLUSH
        SEP     R4
        DW      STATUS
        LOAD    RC, COL         ; a prompt past column 60: on a new line
        LDN     RC
        SMI     61
        LBNF    RL00
        SEP     R4
        DW      NLINE
RL00:   LOAD    RC, COL
        LDN     RC
        SDI     78
        IRX
        SM                      ; the room on the row - the story's
        LBNF    RL01
        LDI     0
RL01:   ADD
        PHI     R8              ; R8.1 = the most characters, R8.0 = how many
        SEP     R4
        DW      LEDIT
        LOAD    RC, LINES       ; (what comes now is new: 0 after this new line)
        LDI     0FFH
        STR     RC
        SEP     R4
        DW      NLINE
        LOAD    RC, TBUF        ; into the story's memory, with a 0
        LDA     RC
        PHI     RF
        LDN     RC
        PLO     RF
        INC     RF
        LOAD    R8, KS_LINE
RL3:    LDN     R8
        PLO     RD
        SMI     'A'             ; (small letters)
        LBNF    RL4
        SMI     26
        LBDF    RL4
        GLO     RD
        ADI     20H
        PLO     RD
RL4:    GLO     RD              ; (in KS_LINE too: the words are looked up from there)
        STR     R8
        SEP     R4
        DW      PUTB
        LDA     R8
        LBNZ    RL3
        LBR     TOKENS
; LEDIT: a line at the cursor -> KS_LINE, with a 0; R8.1 = the most. R8.0 = its length, R7.0 = the cursor's place in
;   it, R7.1 = which line typed before (0: none), RD.0 = the key
LEDIT:  LDI     0
        PLO     R8
        PLO     R7
        PHI     R7
LE1:    SEP     R4
        DW      RKEY
        PLO     RD
        SHL
        LBDF    LEK
        GLO     RD
        SMI     ' '
        LBNF    LEC
        XRI     127 - ' '
        LBZ     LEBS
        GHI     R8              ; a character: put in here
        STR     R2
        GLO     R8
        XOR
        LBZ     LE1             ; (no room)
        SEP     R4
        DW      LEND
LI1:    GLO     R7
        ADI     LOW(KS_LINE)
        STR     R2
        GLO     RF
        XOR
        LBZ     LI2
        DEC     RF
        LDA     RF
        STR     RF
        DEC     RF
        LBR     LI1
LI2:    GLO     RD
        STR     RF
        INC     R8
        SEP     R4
        DW      LTAIL
        INC     R7
        GLO     RD
        LBR     LEBK
LEC:    GLO     RD              ; a control key
        XRI     13
        LBZ     LEND1
        XRI     13 XOR 8
        LBZ     LEBS
        XRI     8 XOR 1BH
        LBZ     LEESC
        XRI     1BH XOR 1       ; ^A ^E ^D ^U
        LBZ     LEHOM
        XRI     1 XOR 5
        LBZ     LEEND
        XRI     5 XOR 4
        LBZ     LEDEL
        XRI     4 XOR 21
        LBNZ    LE1
        PHI     R7
        LBR     LEH5
LEK:    GLO     RD
        XRI     KUP
        LBZ     LEUP
        XRI     KUP XOR KDN
        LBZ     LEDN
        XRI     KDN XOR KRT
        LBZ     LERT
        XRI     KRT XOR KLT
        LBZ     LELT
        XRI     KLT XOR KHOME
        LBZ     LEHOM
        XRI     KHOME XOR KEND
        LBZ     LEEND
        XRI     KEND XOR KDEL
        LBNZ    LE1
LEDEL:  GLO     R7              ; the character under the cursor out
        STR     R2
        GLO     R8
        XOR
        LBZ     LE1
        GLO     R7
        PLO     RF
        LDI     HIGH(KS_LINE)
        PHI     RF
LD1:    GLO     R8              ; (KS_LINE is at a page's start)
        STR     R2
        GLO     RF
        XOR
        LBZ     LD2
        INC     RF
        LDN     RF
        DEC     RF
        STR     RF
        INC     RF
        LBR     LD1
LD2:    DEC     R8
        SEP     R4
        DW      LTAIL
        LDI     ' '
        SEP     R4
        DW      TXB
        LDI     8
        SEP     R4
        DW      TXB
LEBK:   GLO     R7              ; the cursor back from the end to its place
        STR     R2
        GLO     R8
        SM
        PLO     RF
LB1:    GLO     RF
        LBZ     LE1
        LDI     8
        SEP     R4
        DW      TXB
        DEC     RF
        LBR     LB1
LEBS:   GLO     R7
        LBZ     LE1
        DEC     R7
        LDI     8
        SEP     R4
        DW      TXB
        LBR     LEDEL
LELT:   GLO     R7
        LBZ     LE1
        DEC     R7
        LDI     8
LEO:    SEP     R4
        DW      TXB
        LBR     LE1
LERT:   GLO     R7
        STR     R2
        GLO     R8
        XOR
        LBZ     LE1
        GLO     R7
        PLO     RF
        LDI     HIGH(KS_LINE)
        PHI     RF
        INC     R7
        LDN     RF
        LBR     LEO
LEHOM:  SEP     R4
        DW      LHOME
        LBR     LE1
LEEND:  SEP     R4
        DW      LTAIL
        GLO     R8
        PLO     R7
        LBR     LE1
LHOME:  GLO     R7
        LBZ     OU9
        DEC     R7
        LDI     8
        SEP     R4
        DW      TXB
        LBR     LHOME
; LTAIL: the line from the cursor's place to its end, to the screen. RF used. LEND: RF -> its end
LTAIL:  GLO     R7
        PLO     RF
        LDI     HIGH(KS_LINE)
        PHI     RF
LT1:    GLO     R8
        STR     R2
        GLO     RF
        XOR
        LBZ     OU9
        LDA     RF
        SEP     R4
        DW      TXB
        LBR     LT1
LEND:   GLO     R8
        PLO     RF
        LDI     HIGH(KS_LINE)
        PHI     RF
        SEP     R5
LEUP:   GHI     R7              ; the lines typed before
        ADI     1
        LBR     LEH1
LEDN:   GHI     R7
        LBZ     LE1
        SMI     1
        LBZ     LEH4
LEH1:   PHI     RD              ; RD.1 = the one wanted
        PLO     RD
        LOAD    RF, HISTB
LEH2:   LDN     RF              ; (none: a 0 at its start, or the end)
        LBZ     LE1
        DEC     RD
        GLO     RD
        LBZ     LEH3
        SEP     R4
        DW      HNEXT
        LBNF    LEH2
        LBR     LE1
LEH3:   GHI     RF
        STXD
        GLO     RF
        STXD
        SEP     R4
        DW      LCLR
        IRX
        LDXA
        PLO     RF
        LDX
        PHI     RF
        GHI     RD
        PHI     R7
        LOAD    RC, KS_LINE
LEH31:  GHI     R8
        STR     R2
        GLO     R8
        XOR
        LBZ     LEH32
        LDA     RF
        LBZ     LEH32
        STR     RC
        INC     RC
        INC     R8
        LBR     LEH31
LEH32:  SEP     R4
        DW      LTAIL
        GLO     R8
        PLO     R7
        LBR     LE1
LEH4:   PHI     R7
LEH5:   SEP     R4
        DW      LCLR
        LBR     LE1
LCLR:   SEP     R4              ; the line rubbed out
        DW      LHOME
        SEP     R4
        DW      TPIN
        DB      27,'[K',0
        LDI     0
        PLO     R8
        SEP     R5
; HNEXT: RF past a 0: the next line kept. DF = 1: the end of them
HNEXT:  LDA     RF
        LBNZ    HNEXT
        GLO     RF
        SMI     LOW(HISTE)
        GHI     RF
        SMBI    HIGH(HISTE)
        SEP     R5
LEESC:  LOAD    RC, SRFLG       ; Esc: (at a file's name: no name, no more)
        LDN     RC
        LBZ     LEE1
        GLO     RD
        SEP     R5
LEE1:   SEP     R4              ; Esc: leave? asked on the status line
        DW      SLBEG
        LOAD    RC, SLIM
        LDI     80
        STR     RC
        SEP     R4
        DW      OPIN
        DB      'Leave the game?  Y: yes   any other key: play on',0
        SEP     R4
        DW      SLEND
        SEP     R4
        DW      GETK
        ORI     20H
        XRI     'y'
        LBZ     OQUIT
        GHI     R8              ; the status line again, and the cursor
        STXD
        GLO     R8
        STXD
        GHI     R7
        STXD
        GLO     R7
        STXD
        SEP     R4
        DW      STATUS
        IRX
        LDXA
        PLO     R7
        LDXA
        PHI     R7
        LDXA
        PLO     R8
        LDX
        PHI     R8
        LOAD    RC, COL
        LDN     RC
        STR     R2
        GLO     R7
        ADD
        SEP     R4
        DW      CURS
        LBR     LE1
LEND1:  SEP     R4              ; Enter: a 0; kept as the last typed, if it is not that already
        DW      LEND
        LDI     0
        STR     RF
        GLO     R8
        LBZ     OU9
        LOAD    RC, SRFLG       ; (a file's name is not kept)
        LDN     RC
        LBNZ    OU9
        LOAD    RC, KS_LINE
        LOAD    RF, HISTB
LK71:   LDN     RF
        STR     R2
        LDA     RC
        XOR
        LBNZ    LK72
        LDA     RF
        LBNZ    LK71
        SEP     R5
LK72:   GLO     R8              ; the others moved up by its length + 1
        ADI     1
        PLO     RD
        LOAD    RF, HISTE - 1
        GLO     RD
        STR     R2
        LDI     LOW(HISTE - 1)
        SM
        PLO     RC
        LDI     HIGH(HISTE - 1)
        SMBI    0
        PHI     RC
        LDI     HISTE - HISTB   ; how many to move
        SM
        PLO     RD
LK73:   LDN     RC
        STR     RF
        DEC     RC
        DEC     RF
        DEC     RD
        GLO     RD
        LBNZ    LK73
        LOAD    RC, KS_LINE     ; this one in front
        LOAD    RF, HISTB
LK74:   LDA     RC
        STR     RF
        INC     RF
        LBNZ    LK74
        LOAD    RF, HISTE - 1   ; the last one cut short: out
LK75:   LDN     RF
        LBZ     OU9
        LDI     0
        STR     RF
        DEC     RF
        LBR     LK75
; the words: R8 -> the line, WORDP -> the next word's 4 bytes, NWORD, MXWORD
TOKENS: LOAD    RC, PBUF
        LDA     RC
        PHI     RF
        LDN     RC
        PLO     RF
        SEP     R4
        DW      GETB
        PLO     RE
        LOAD    RC, MXWORD
        GLO     RE
        STR     RC
        INC     RC
        LDI     0               ; NWORD
        STR     RC
        INC     RC
        INC     RF
        GHI     RF              ; WORDP
        STR     RC
        INC     RC
        GLO     RF
        STR     RC
        LOAD    R8, KS_LINE
TK1:    LDN     R8
        LBZ     TK9
        XRI     ' '
        LBNZ    TK2
        INC     R8
        LBR     TK1
TK2:    GHI     R8              ; a word: R8 its start, R7.0 its length
        STXD
        GLO     R8
        STXD
        LDI     0
        PLO     R7
        SEP     R4
        DW      ISSEP
        LBNF    TK3
        INC     R8              ; a separator: a word by itself
        INC     R7
        LBR     TK4
TK3:    INC     R8
        INC     R7
        LDN     R8
        LBZ     TK4
        XRI     ' '
        LBZ     TK4
        SEP     R4
        DW      ISSEP
        LBNF    TK3
TK4:    LOAD    RC, MXWORD      ; room for it?
        LDA     RC
        STR     R2
        LDN     RC
        SM
        LBDF    TK8
        LDN     RC
        ADI     1
        STR     RC
        GHI     R8              ; (on after it, later)
        PHI     RD
        GLO     R8
        PLO     RD
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
        GHI     RD
        STXD
        GLO     RD
        STXD
        GLO     R7              ; its length and where it starts (from 1)
        STXD
        GLO     R8
        SMI     LOW(KS_LINE - 1)
        STXD
        SEP     R4
        DW      ENCODE
        SEP     R4
        DW      LOOKUP          ; RD = its place in the dictionary, or 0
        LOAD    RC, WORDP
        LDA     RC
        PHI     RF
        LDN     RC
        PLO     RF
        SEP     R4
        DW      PUTW
        IRX
        LDXA
        PLO     RD
        LDX
        PHI     RD
        SEP     R4
        DW      PUTW
        LOAD    RC, WORDP
        GHI     RF
        STR     RC
        INC     RC
        GLO     RF
        STR     RC
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
        LBR     TK1
TK8:    IRX                     ; (too many words: the rest are not seen)
        IRX
TK9:    LOAD    RC, PBUF
        LDA     RC
        PHI     RF
        LDN     RC
        PLO     RF
        INC     RF
        LOAD    RC, NWORD
        LDN     RC
        PLO     RD
        SEP     R4
        DW      PUTB
        LBR     NEXT
ISSEP:  LOAD    RC, SEPS        ; the character at R8 a separator: DF = 1
IS1:    LDA     RC
        LBZ     IS2
        STR     R2
        LDN     R8
        XOR
        LBNZ    IS1
        SMI     0
        SEP     R5
IS2:    SHR
        SEP     R5
; ENCODE: the word at R8, R7.0 long -> ENC, 4 bytes: 6 z-characters
ENCODE: LOAD    RF, ZB          ; (6, and the 3 more a last one may give)
        LDI     6
        PLO     RC
EN1:    LDI     5
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        LBNZ    EN1
        LOAD    RF, ZB
EN2:    GLO     R7
        LBZ     EN8
        DEC     R7
        GLO     RF
        XRI     LOW(ZB + 6)     ; (6, or up to 9)
        LBZ     EN8
        XRI     LOW(ZB + 6) XOR LOW(ZB + 7)
        LBZ     EN8
        XRI     LOW(ZB + 7) XOR LOW(ZB + 8)
        LBZ     EN8
        XRI     LOW(ZB + 8) XOR LOW(ZB + 9)
        LBZ     EN8
        LDA     R8
        PHI     R7
        SMI     'a'
        LBNF    EN3
        SMI     26
        LBDF    EN3
        ADI     32
        STR     RF
        INC     RF
        LBR     EN2
EN3:    LDI     5               ; from the second shift's: 5, then its place
        STR     RF
        INC     RF
        LOAD    RC, A2T + 2
EN4:    LDN     RC
        LBZ     EN5
        STR     R2
        GHI     R7
        XOR
        LBZ     EN6
        INC     RC
        LBR     EN4
EN6:    GLO     RC
        SMI     LOW(A2T - 6)
        STR     RF
        INC     RF
        LBR     EN2
EN5:    LDI     6               ; any other: 5 6 and its code in two halves
        STR     RF
        INC     RF
        GHI     R7
        SHR
        SHR
        SHR
        SHR
        SHR
        STR     RF
        INC     RF
        GHI     R7
        ANI     1FH
        STR     RF
        INC     RF
        LBR     EN2
EN8:    LOAD    RF, ZB          ; three to a word
        LOAD    RC, ENC
        SEP     R4
        DW      PACK3
        SEP     R4
        DW      PACK3
        DEC     RC
        DEC     RC
        LDN     RC
        ORI     80H
        STR     RC
        SEP     R5
PACK3:  LDA     RF              ; aaaaabb bbbccccc
        SHL
        SHL
        STR     R2
        LDN     RF
        SHR
        SHR
        SHR
        OR
        STR     RC
        INC     RC
        LDA     RF
        SHL
        SHL
        SHL
        SHL
        SHL
        STR     R2
        LDA     RF
        OR
        STR     RC
        INC     RC
        SEP     R5
; LOOKUP: ENC in the dictionary -> RD = its entry, or 0. The entries are in order: halves (DLO to DHI, not DHI)
LOOKUP: LOAD    RC, DLO
        LDI     0
        STR     RC
        INC     RC
        STR     RC
        INC     RC
        LOAD    RF, DCOUNT
        LDA     RF
        STR     RC
        INC     RC
        LDN     RF
        STR     RC
LK1:    LOAD    RC, DLO + 1     ; R8 = the middle
        LDN     RC
        STR     R2
        INC     RC
        INC     RC              ; (DHI + 1)
        LDN     RC
        ADD
        PLO     R8
        DEC     RC
        DEC     RC
        DEC     RC
        LDN     RC
        STR     R2
        INC     RC
        INC     RC
        LDN     RC
        ADC
        SHR
        PHI     R8
        GLO     R8
        SHRC
        PLO     R8
        LOAD    RC, DLO         ; DLO = DHI: not there
        LDA     RC
        STR     R2
        INC     RC
        LDN     RC
        XOR
        LBNZ    LK2
        DEC     RC
        LDN     RC
        STR     R2
        INC     RC
        INC     RC
        LDN     RC
        XOR
        LBNZ    LK2
        PHI     RD
        PLO     RD
        SEP     R5
LK2:    GHI     R8              ; its entry
        STXD
        GLO     R8
        STXD
        LOAD    RC, DESZ
        LDN     RC
        PLO     R7
        LDI     0
        PHI     R7
        SEP     R4
        DW      MUL
        LOAD    RC, DBASE + 1
        LDN     RC
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        PLO     RF
        DEC     RC
        LDN     RC
        STR     R2
        GHI     RD
        ADC
        PHI     RD
        PHI     RF
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
        LOAD    R7, ENC
LK3:    SEP     R4
        DW      GETB
        STR     R2
        LDA     R7
        SM                      ; ours - its
        LBNZ    LK4
        GLO     R7
        XRI     LOW(ENC + 4)
        LBNZ    LK3
        SEP     R5              ; all four the same
LK4:    LBNF    LK5
        INC     R8              ; later: DLO = the middle + 1
        LOAD    RC, DLO
        LBR     LK6
LK5:    LOAD    RC, DHI
LK6:    GHI     R8
        STR     RC
        INC     RC
        GLO     R8
        STR     RC
        LBR     LK1

; ---- save and restore. The file's name is asked for here; the work itself is in a part of the program that is kept in
;   the work file, after the story's changing pages, and comes into the first buffers for it (SROV).
OSAVE:  LDI     1
        LBR     SR0
OREST:  LDI     2
SR0:    PLO     RD
        LOAD    RC, SRFLG
        GLO     RD
        STR     RC
        INC     RC              ; where the program is (its branch), and the stack's end
        LOAD    RF, PCPG
        LDA     RF
        STR     RC
        INC     RC
        LDN     RF              ; (PCBUF)
        STR     R2
        GHI     RA
        SM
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
        SEP     R4
        DW      FLUSH
        LOAD    RC, COL
        LDN     RC
        LBZ     SR1
        SEP     R4
        DW      NLINE
SR1:    GLO     RD
        XRI     1
        LBNZ    SR2
        SEP     R4
        DW      OPIN
        DB      'Save to file [',0
        LBR     SR3
SR2:    SEP     R4
        DW      OPIN
        DB      'Restore from file [',0
SR3:    LOAD    R8, SNAME
        LDI     8
        PLO     R7
SR4:    LDA     R8
        XRI     ' '
        LBZ     SR5
        XRI     ' '
        SEP     R4
        DW      OUTC
        DEC     R7
        GLO     R7
        LBNZ    SR4
SR5:    SEP     R4
        DW      OPIN
        DB      ']: ',0
        LDI     40
        PHI     R8
        SEP     R4
        DW      LEDIT
        LOAD    RC, LINES
        LDI     0FFH
        STR     RC
        SEP     R4
        DW      NLINE
        GLO     RD
        XRI     1BH             ; Esc: not saved
        LBZ     SRX
        LOAD    RF, BUF1        ; every changed page to the work file
SR6:    GHI     RF
        ORI     1
        PLO     RD
        LDI     HIGH(BI)
        PHI     RD
        LDN     RD
        ANI     80H
        LBZ     SR7
        DEC     RD
        LDN     RD
        PLO     RC
        LOAD    RD, DYNPG
        LDN     RD
        STR     R2
        GLO     RC
        SM
        LBDF    SR7
        LDI     0
        PLO     RF
        SEP     R4
        DW      PGLBA
        SEP     R4
        DW      KS_IDEWR
        LBDF    ECARD
SR7:    GHI     RF
        ADI     2
        PHI     RF
        XRI     70H
        LBNZ    SR8
        LDI     72H
        PHI     RF
SR8:    GHI     RF
        XRI     BUFE
        LBNZ    SR6
        SEP     R4
        DW      CLRPG
        LDI     0               ; the part itself
        PLO     RB
SR9:    SEP     R4
        DW      OVADR
        SEP     R4
        DW      KS_IDERD
        LBDF    ECARD
        INC     RB
        GLO     RB
        XRI     OVN
        LBNZ    SR9
        LBR     SROV
SRX:    LDI     0
; SRDONE: D = 1: it worked, 0: not. On with the story, from SRPC and SRSP
SRDONE: STXD
        LOAD    R9, FETCH
        LOAD    RC, SRFLG
        LDI     0
        STR     RC
        INC     RC
        LDA     RC
        STR     R2              ; (the page)
        DEC     R2
        LDA     RC
        PHI     RF
        LDA     RC
        PLO     RF
        LDA     RC
        PHI     RB
        LDN     RC
        PLO     RB
        IRX
        LDX
        SEP     R4
        DW      SETPC
        IRX
        LDX
        LBZ     BRF
        LBR     BRT
; OVADR: RB.0 = a sector of the part -> R8:R7 where it is in the work file, RF where it goes
OVADR:  LOAD    RC, DYNPG
        LDN     RC
        STR     R2
        GLO     RB
        ADD
        PLO     RC
        LOAD    RF, WEXT
        SEP     R4
        DW      EXLBA
        GLO     RB
        SHL
        STR     R2
        LDI     HIGH(BUF1)
        ADD
        PHI     RF
        LDI     0
        PLO     RF
        SEP     R5
OVERI:  LBR     BRT

; ---- the ends
OQUIT:  SEP     R4
        DW      OUTNL
DONE:   SEP     R4              ; the whole screen scrolls again
        DW      TPIN
        DB      27,'[r',27,'[24;1H',13,10,0
        LOAD    RC, KS_FATCUR   ; the kernel's own buffers were used: nothing in them now
        LDI     0FFH
        STR     RC
        INC     RC
        STR     RC
        LBR     K_MAIN
ESTACK: LOAD    RF, MSTACK
        LBR     FATAL
EDIV0:  LOAD    RF, MDIV0
        LBR     FATAL
EPROP:  LOAD    RF, MPROP
        LBR     FATAL
ECARD:  LOAD    RF, MCARD
        LBR     FATAL
OBAD:   LOAD    RF, MBAD
FATAL:  LOAD    RC, OMODE
        LDI     0
        STR     RC
        GHI     RF
        PHI     R8
        GLO     RF
        PLO     R8
        SEP     R4
        DW      OUTNL
        LDI     'Z'
        SEP     R4
        DW      TXB
        LDI     ':'
        SEP     R4
        DW      TXB
        LDI     ' '
        SEP     R4
        DW      TXB
FA1:    LDA     R8
        LBZ     FA2
        SEP     R4
        DW      TXB
        LBR     FA1
FA2:
        LOAD    RC, K_STAT
        LDI     1
        STR     RC
        LBR     DONE
MSTACK: DB      'the stack is full.',0
MDIV0:  DB      'divided by 0.',0
MPROP:  DB      'no such property.',0
MCARD:  DB      'the card failed.',0
MBAD:   DB      'an instruction that is not version 3.',0

; ---- the tables
A2T:    DB      0,13,'0123456789.,!?_#',27H,'"/',5CH,'-:()',0
T2OP:   DW      OBAD, OJE, OJL, OJG, ODECC, OINCC, OJIN, OTEST, OOR, OAND, OTATT, OSATT, OCATT, OSTORE, OINS, OLOADW
        DW      OLOADB, OGPROP, OGPADR, OGPNXT, OADD, OSUB, OMUL, ODIV, OMOD, OBAD, OBAD, OBAD, OBAD, OBAD, OBAD, OBAD
        DW      OCALL, OSTRW, OSTRB, OPPROP, OREAD, OPRCH, OPRNUM, ORAND, OPUSH, OPULL, NEXT, NEXT, OBAD, OBAD, OBAD, OBAD
        DW      OBAD, OBAD, OBAD, NEXT, NEXT, NEXT, OBAD, OBAD, OBAD, OBAD, OBAD, OBAD, OBAD, OBAD, OBAD, OBAD
T1OP:   DW      OJZ, OSIB, OCHILD, OPAR, OGPLEN, OINC, ODEC, OPRADR, OBAD, OREM, OPROBJ, ORET, OJUMP, OPRPAD, OLOAD, ONOT
T0OP:   DW      RETT, RETF, OPRINT, OPRRET, NEXT, OSAVE, OREST, RESTRT, ORETP, OPOP, OQUIT, ONL, OSHOW, OVERI, OBAD, OBAD

; ---- the variables
PCPG:   DB      0               ; the program counter's page
PCBUF:  DB      0               ;  and its buffer (these two together)
HAND:   DB      0               ; the last buffer given out
DYNPG:  DB      0               ; the dynamic memory's pages
FPV:    DW      0
GLOBV:  DW      0
OBJT:   DW      0
OB53:   DW      0
ABBRV:  DW      0
RNDV:   DW      0
STPC:   DW      0
ARGS:   DS      8
TBUF:   DW      0
PBUF:   DW      0
MXWORD: DB      0
NWORD:  DB      0
WORDP:  DW      0
DESZ:   DB      0
DCOUNT: DW      0
DBASE:  DW      0
DLO:    DW      0
DHI:    DW      0
ENC:    DS      4
ZB:     DS      10
SEPS:   DS      17
OMODE:  DB      0               ; 1: OUTC writes the status line (these three together)
SLIM:   DB      0               ;  up to this column
SCOL:   DB      0
WCNT:   DB      0               ; the word's letters so far
COL:    DB      0               ; the text's column (with LINES)
LINES:  DB      0               ; new lines since the last line typed or [More]
KHEAD:  DB      0               ; the ring's (these two together)
KTAIL:  DB      0
FIXED:  DB      0               ; 1: -s, the same random numbers every time
SRFLG:  DB      0               ; 1 saving, 2 restoring (these together, SRPC's page, its offset, SRSP)
SRPC:   DS      3
SRSP:   DW      0
SNAME:  DB      '        '      ; the save file's name (and its folder's cluster), first the story's
SDIR:   DW      0
SEXT:   DS      1 + 5 * NEXTMX
WEXT:   DS      1 + 5 * NEXTMX

; ---- INIT: the start (its room is the first buffers' afterwards)
RESTRT: SEP     R4              ; restart: the changed pages thrown away, the dynamic memory copied again
        DW      COPYD
GO:     SEP     R4
        DW      CLRPG
        LBR     GO3
CLRPG:  LOAD    RC, PT          ; no pages in memory
GO1:    LDI     0
        STR     RC
        INC     RC
        GLO     RC
        LBNZ    GO1
        LOAD    RC, BI + 40H
GO2:    LDI     0
        STR     RC
        INC     RC
        GLO     RC
        XRI     BUFE
        LBNZ    GO2
        LOAD    RC, PCBUF
        LDI     0
        STR     RC
        INC     RC
        LDI     BUFE - 2
        STR     RC              ; (HAND)
        SEP     R5
GO3:    LOAD    RB, ZSTK
        LOAD    RC, FPV
        GHI     RB
        STR     RC
        INC     RC
        GLO     RB
        STR     RC
        LOAD    R9, FETCH
        LOAD    RF, 1           ; the header: a status line, no split screen
        SEP     R4
        DW      GETB
        ANI     0CFH
        PLO     RD
        DEC     RF
        SEP     R4
        DW      PUTB
        LOAD    RC, STPC
        LDA     RC
        PHI     RD
        LDN     RC
        PLO     RF
        GHI     RD
        ANI     1
        PHI     RF
        GHI     RD
        SHR
        SEP     R4
        DW      SETPC
        LBR     NEXT
; COPYD: the dynamic memory's pages from the story into the work file
COPYD:  LDI     0
        PLO     RB
CD1:    GLO     RB
        PLO     RC
        LOAD    RF, SEXT
        SEP     R4
        DW      EXLBA
        LOAD    RF, 7200H
        SEP     R4
        DW      KS_IDERD
        LBDF    ECARD
        GLO     RB
        PLO     RC
        LOAD    RF, WEXT
        SEP     R4
        DW      EXLBA
        LOAD    RF, 7200H
        SEP     R4
        DW      KS_IDEWR
        LBDF    ECARD
        INC     RB
        LOAD    RC, DYNPG
        LDN     RC
        STR     R2
        GLO     RB
        XOR
        LBNZ    CD1
        SEP     R5
ZEND:                           ; the buffers start at the next even page
BUF1    EQU     (ZEND + 1FFH) AND 0FE00H
        DS      BUF1 - ZEND
; ---- SROV: SAVE and RESTORE (INIT puts this part into the work file; it runs in the first buffers)
;   A .SAV file: a sector: 'ZSV1', the story's release, serial number and checksum, SRPC, SRSP, FPV; the Z-machine's stack
;   (2 sectors); the changing pages. The kernel may use its buffers: no page of the story is in memory.
IDL     EQU     4 + 10          ; the bytes that must be the same
SROV:   LOAD    RD, KS_FATCUR   ; the kernel's FAT buffer held a page
        LDI     0FFH
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, SDIR        ; the folder: the last one used, first the story's
        LOAD    RF, KS_WDIR
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        LOAD    RF, KS_LINE     ; Enter alone: the name in [ ]
        LDN     RF
        LBZ     SV5
        LDI     0
        PLO     R7
SV1:    LDA     RF
        LBZ     SV3
        XRI     '*'
        LBZ     SVNAM
        XRI     '*' XOR '?'
        LBZ     SVNAM
        XRI     '?' XOR '/'
        LBNZ    SV1
        INC     R7              ; (a folder in it)
        LBR     SV1
SV3:    GLO     R7
        STXD
        LOAD    RF, KS_LINE
        LOAD    RD, SNM
        SEP     R4
        DW      K_PARSE
        IRX
        LBDF    SVNAM
        LDN     R2
        LBZ     SV4
        LOAD    RF, KS_WDIR     ; its folder, from now on
        LOAD    RD, SDIR
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
SV4:    LOAD    RF, SDIR
        LOAD    RD, KS_WDIR
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
        LOAD    RF, SNM         ; the name kept (its ending is .SAV, whatever was typed)
        LOAD    RD, SNAME
        LDI     8
        PLO     RC
SV41:   LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    SV41
SV5:    LOAD    RF, SNAME
        LOAD    RD, SNM
        LDI     8
        PLO     RC
SV51:   LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    SV51
        LDI     'S'             ; (K_PARSE put the typed ending there: never any but .SAV)
        STR     RD
        INC     RD
        LDI     'A'
        STR     RD
        INC     RD
        LDI     'V'
        STR     RD
        LOAD    RD, SNM         ; there?
        SEP     R4
        DW      KS_FINDN
        LOAD    RC, SRFLG
        LDN     RC
        XRI     1
        LBNZ    RS1
; ---- save
        LBDF    SV7
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     11H
        LBNZ    SVPRO
        SEP     R4
        DW      OPIN
        DB      'That file is there. Write over it (Y/N)? ',0
        SEP     R4
        DW      FLUSH
        SEP     R4
        DW      GETK
        PLO     RD
        SMI     ' '
        LBNF    SV6
        GLO     RD
        SEP     R4
        DW      OUTC
SV6:    SEP     R4
        DW      OUTNL
        GLO     RD
        ORI     20H
        XRI     'y'
        LBNZ    SRX
SV7:    LOAD    RD, DYNPG       ; its room, with anything in it
        LDN     RD
        ADI     3
        SHL
        PHI     RC
        LDI     0
        PLO     RC
        LOAD    RA, 0
        LOAD    RD, SNM
        SEP     R4
        DW      K_SAVER
        LBDF    SVCAN
        LOAD    RD, SNM
        SEP     R4
        DW      KS_FINDN
        LBDF    ECARD
        SEP     R4
        DW      SVEXT
        LBDF    SVPCS
        LDI     0               ; the changing pages
        PLO     RB
SV8:    SEP     R4
        DW      WPAGE
        SEP     R4
        DW      KS_IDERD
        LBDF    ECARD
        SEP     R4
        DW      SPAGE
        SEP     R4
        DW      KS_IDEWR
        LBDF    ECARD
        INC     RB
        LOAD    RC, DYNPG
        LDN     RC
        STR     R2
        GLO     RB
        XOR
        LBNZ    SV8
        LDI     1               ; the stack
        SEP     R4
        DW      SVSEC
        LOAD    RF, ZSTK
        SEP     R4
        DW      KS_IDEWR
        LBDF    ECARD
        LDI     2
        SEP     R4
        DW      SVSEC
        LOAD    RF, ZSTK + 200H
        SEP     R4
        DW      KS_IDEWR
        LBDF    ECARD
        SEP     R4              ; its first sector last: only a whole file has one
        DW      HEADR
        LDI     0
        SEP     R4
        DW      SVSEC
        LOAD    RF, 7400H
        SEP     R4
        DW      KS_IDEWR
        LBDF    ECARD
        LDI     1
        LBR     SRDONE
; ---- restore
RS1:    LBDF    RSNO
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    RSNO
        LOAD    RD, KS_DSIZE    ; its size: (DYNPG + 3) x 512
        LDA     RD
        LBNZ    RSBAD
        LDA     RD
        LBNZ    RSBAD
        LOAD    RC, DYNPG
        LDN     RC
        ADI     3
        SHL
        STR     R2
        LDA     RD
        XOR
        LBNZ    RSBAD
        LDN     RD
        LBNZ    RSBAD
        SEP     R4
        DW      SVEXT
        LBDF    SVPCS
        SEP     R4              ; of this story?
        DW      HEADR
        LDI     0
        SEP     R4
        DW      SVSEC
        LOAD    RF, 6C00H
        SEP     R4
        DW      KS_IDERD
        LBDF    ECARD
        LOAD    RD, 7400H
        LDI     IDL
        PLO     RC
RS2:    LDA     RD
        STR     R2
        LDA     RF
        XOR
        LBNZ    RSBAD
        DEC     RC
        GLO     RC
        LBNZ    RS2
        LOAD    RD, SRPC        ; where it was: SRPC, SRSP, FPV
        LDI     5
        PLO     RC
RS3:    LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    RS3
        LOAD    RD, FPV
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
        LDI     1
        SEP     R4
        DW      SVSEC
        LOAD    RF, ZSTK
        SEP     R4
        DW      KS_IDERD
        LBDF    ECARD
        LDI     2
        SEP     R4
        DW      SVSEC
        LOAD    RF, ZSTK + 200H
        SEP     R4
        DW      KS_IDERD
        LBDF    ECARD
        LDI     0
        PLO     RB
RS4:    SEP     R4
        DW      SPAGE
        SEP     R4
        DW      KS_IDERD
        LBDF    ECARD
        SEP     R4
        DW      WPAGE
        SEP     R4
        DW      KS_IDEWR
        LBDF    ECARD
        INC     RB
        LOAD    RC, DYNPG
        LDN     RC
        STR     R2
        GLO     RB
        XOR
        LBNZ    RS4
        LDI     1
        LBR     SRDONE
; WPAGE, SPAGE: page RB.0 in the work file, in the save file -> R8:R7; RF = the buffer
WPAGE:  GLO     RB
        PLO     RC
        LOAD    RF, WEXT
SP1:    SEP     R4
        DW      EXLBA
        LOAD    RF, 7400H
        SEP     R5
SPAGE:  GLO     RB
        ADI     3
SVSEC:  PLO     RC              ; sector D of the save file
        LOAD    RF, 7200H
        LBR     SP1
SVEXT:  LOAD    RD, DYNPG       ; the save file's pieces, at $7200
        LDN     RD
        ADI     3
        PLO     R8
        LDI     0
        PHI     R8
        LOAD    RF, 7200H
        LBR     EXTENT
; HEADR: this story's first sector of a save file, at $7400
HEADR:  LDI     0
        PLO     RB
        SEP     R4
        DW      WPAGE
        LOAD    RF, 6C00H
        SEP     R4
        DW      KS_IDERD
        LBDF    ECARD
        LOAD    RF, 7400H
        LDI     'Z'
        STR     RF
        INC     RF
        LDI     'S'
        STR     RF
        INC     RF
        LDI     'V'
        STR     RF
        INC     RF
        LDI     '1'
        STR     RF
        INC     RF
        LOAD    RD, 6C02H       ; the release
        LDI     2
        SEP     R4
        DW      HDCP
        LOAD    RD, 6C12H       ; the serial number
        LDI     6
        SEP     R4
        DW      HDCP
        LOAD    RD, 6C1CH       ; the checksum
        LDI     2
        SEP     R4
        DW      HDCP
        LOAD    RD, SRPC
        LDI     5
        SEP     R4
        DW      HDCP
        LOAD    RD, FPV
        LDI     2
HDCP:   PLO     RC
HD1:    LDA     RD
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        LBNZ    HD1
        SEP     R5
SVNAM:  SEP     R4
        DW      OPIN
        DB      'Not a file name, or no such folder.',13,0
        LBR     SRX
SVPRO:  SEP     R4
        DW      OPIN
        DB      'That file is protected.',13,0
        LBR     SRX
SVCAN:  SEP     R4
        DW      OPIN
        DB      'No room on the card.',13,0
        LBR     SRX
SVPCS:  SEP     R4
        DW      OPIN
        DB      'The free room on the card is in too many pieces.',13,0
        LBR     SRX
RSNO:   SEP     R4
        DW      OPIN
        DB      'No such file.',13,0
        LBR     SRX
RSBAD:  SEP     R4
        DW      OPIN
        DB      'That is not a saved game of this story.',13,0
        LBR     SRX
; EXTENT: the file just found (KS_DCLUS), R8 pages of it -> its pieces at RF. DF = 1: too many
EXTENT: GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA              ; RA -> how many
        LDI     0
        STR     RA
        PHI     R9
        PLO     R9              ; R9 = the page
        LOAD    RD, KS_DCLUS
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        INC     RF
XT1:    LDN     RA              ; a new piece, at cluster RC
        XRI     NEXTMX
        LBZ     XT8
        LDN     RA
        ADI     1
        STR     RA
        GLO     R9
        STR     RF
        INC     RF
        GHI     RF
        STXD
        GLO     RF
        STXD
        GHI     RC
        STXD
        GLO     RC
        STXD
        GHI     R8
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      KS_CL2LBA
        GLO     R9              ; its sector less its first page
        STR     R2
        GLO     R7
        SM
        PLO     R7
        GHI     R7
        SMBI    0
        PHI     R7
        GLO     R8
        SMBI    0
        PLO     R8
        GHI     R8
        SMBI    0
        PLO     RE
        LOAD    RD, XLBA
        GLO     RE
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        INC     RD
        GHI     R7
        STR     RD
        INC     RD
        GLO     R7
        STR     RD
        IRX
        LDXA
        PLO     R8
        LDXA
        PHI     R8
        LDXA
        PLO     RC
        LDXA
        PHI     RC
        LDXA
        PLO     RF
        LDX
        PHI     RF
        LOAD    RD, XLBA
        LDA     RD
        STR     RF
        INC     RF
        LDA     RD
        STR     RF
        INC     RF
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        INC     RF
XT2:    LOAD    RD, KS_SPC      ; on a cluster: all its pages done?
        LDN     RD
        STR     R2
        GLO     R9
        ADD
        PLO     R9
        GHI     R9
        ADCI    0
        PHI     R9
        GLO     R8
        STR     R2
        GLO     R9
        SM
        GHI     R8
        STR     R2
        GHI     R9
        SMB
        LBDF    XT9
        GHI     RC              ; the next cluster: the one after this?
        STXD
        GLO     RC
        STXD
        GHI     RF
        STXD
        GLO     RF
        STXD
        GHI     R8              ; (FATNEXT uses R8 and R7 when it reads another sector of the FAT)
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      KS_FATNEXT
        LBDF    ECARD
        IRX
        LDXA
        PLO     R8
        LDXA
        PHI     R8
        LDXA
        PLO     RF
        LDXA
        PHI     RF
        LDXA
        PLO     RD
        LDX
        PHI     RD
        INC     RD
        GLO     RD
        STR     R2
        GLO     RC
        XOR
        LBNZ    XT3
        GHI     RD
        STR     R2
        GHI     RC
        XOR
        LBZ     XT2
XT3:    GHI     RC              ; (the chain's end before the file's: the last page may be past it)
        XRI     0FFH
        LBNZ    XT1
        GLO     RC
        SMI     0F0H
        LBNF    XT1
XT9:    LDI     0
        SHR
        SEP     R5
XT8:    SMI     0
        SEP     R5
XLBA:   DS      4
SNM:    DS      11
SROE:
OVN     EQU     (SROE - SROV + 1FFH) / 200H

INIT:   LOAD    RD, 032DH       ; built for this kernel?
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USAGE
        LOAD    RD, K_RDIR
        LDN     RD
        LBNZ    USAGE
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, NAME
        SEP     R4
        DW      K_PARSE
        LBDF    USAGE
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     IN0
        XRI     '-'             ; -s HEX: that seed, and nothing by chance (for tests)
        LBNZ    USAGE
        INC     RF
        LDA     RF
        ORI     20H
        XRI     's'
        LBNZ    USAGE
        SEP     R4
        DW      K_SKIPSP
        SEP     R4
        DW      K_HEXARG
        LBDF    USAGE
        LOAD    RC, RNDV
        GHI     RD
        STR     RC
        INC     RC
        GLO     RD
        STR     RC
        LOAD    RC, FIXED
        LDI     1
        STR     RC
IN0:    LOAD    RD, NAME + 8    ; no ending: .Z3
        LDN     RD
        XRI     ' '
        LBNZ    IN1
        LDI     'Z'
        STR     RD
        INC     RD
        LDI     '3'
        STR     RD
IN1:    LOAD    RD, NAME
        SEP     R4
        DW      KS_FINDN
        LBDF    NOFILE
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    NOFILE
        LOAD    RF, SEXT
        LOAD    RD, KS_DSIZE    ; its pages: bytes / 512, rounded up (at most 255)
        LDA     RD
        LBNZ    BADSIZ
        LDN     RD
        SMI     2
        LBDF    BADSIZ
        LDA     RD
        SHR                     ; (DF = 65536s)
        LDA     RD
        SHRC
        PLO     R8              ; bytes / 512
        LDN     RD              ; (the rest is ignored: it is rounded up below)
        INC     R8
        LDI     0
        PHI     R8
        SEP     R4
        DW      EXTENT
        LBDF    PIECES
        LOAD    RD, KS_WDIR     ; saved games: beside the story, by its name
        LOAD    RF, SDIR
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        LOAD    RD, NAME
        LOAD    RF, SNAME
        LDI     8
        PLO     RC
IN11:   LDA     RD
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        LBNZ    IN11
        LOAD    RC, 0           ; page 0: the header, at $7200
        LOAD    RF, SEXT
        SEP     R4
        DW      EXLBA
        LOAD    RF, 7200H
        SEP     R4
        DW      KS_IDERD
        LBDF    ECARD
        LDN     RF
        XRI     3
        LBNZ    BADVER
        SEP     R4
        DW      K_PIN
        DB      'Getting the story ready ...',0DH,0AH,0
        LOAD    RF, 7206H       ; the first instruction
        LOAD    RD, STPC
        SEP     R4
        DW      MOVE2
        SEP     R4              ; 8: the dictionary (for now in DBASE)
        DW      MOVE2B
        LOAD    RF, 720AH       ; the objects
        LOAD    RD, OBJT
        SEP     R4
        DW      MOVE2
        DEC     RD
        LDN     RD
        ADI     53
        PLO     RC
        DEC     RD
        LDN     RD
        ADCI    0
        INC     RD
        INC     RD
        STR     RD              ; (OB53)
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, GLOBV
        SEP     R4
        DW      MOVE2
        LDA     RF              ; the static memory: pages before it, rounded up
        PHI     RD
        LDA     RF
        LBZ     IN2
        LDI     1
IN2:    PLO     RC
        GHI     RD
        SHR
        PLO     RD
        LDI     0
        SHLC
        STR     R2
        GLO     RC
        OR
        LBZ     IN3
        INC     RD
IN3:    GLO     RD
        PLO     RC
        LOAD    RD, DYNPG
        GLO     RC
        STR     RD
        LOAD    RF, 7218H
        LOAD    RD, ABBRV
        SEP     R4
        DW      MOVE2
        LOAD    RD, KS_WDIR     ; the work file, in the root: made with anything in it (COPYD fills it)
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, DYNPG       ; (and SAVE and RESTORE's own sectors)
        LDN     RD
        SMI     120
        LBDF    BADSIZ
        ADI     120 + OVN
        SHL
        PHI     RC
        LDI     0
        PLO     RC
        LOAD    RA, 0
        LOAD    RD, WNAME
        SEP     R4
        DW      K_SAVER
        LBDF    NOWORK
        LOAD    RD, WNAME
        SEP     R4
        DW      KS_FINDN
        LBDF    NOWORK
        LOAD    RD, DYNPG
        LDN     RD
        ADI     OVN
        PLO     R8
        LDI     0
        PHI     R8
        LOAD    RF, WEXT
        SEP     R4
        DW      EXTENT
        LBDF    PIECES
        SEP     R4
        DW      COPYD
        LDI     0
        PLO     RB
IN5:    SEP     R4
        DW      OVADR
        SEP     R4
        DW      KS_IDEWR
        LBDF    ECARD
        INC     RB
        GLO     RB
        XRI     OVN
        LBNZ    IN5
        LBR     INDICT
; MOVE2: two bytes at RF -> RD. MOVE2B: -> DBASE
MOVE2B: LOAD    RD, DBASE
MOVE2:  LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        INC     RD
        SEP     R5
; INDICT: the dictionary: its separators, how long an entry is, how many, where they start. Read page by page.
INDICT: LOAD    RC, PT          ; (as GO does, for GETB)
ID1:    LDI     0
        STR     RC
        INC     RC
        GLO     RC
        LBNZ    ID1
        LOAD    RC, BI + 40H
ID2:    LDI     0
        STR     RC
        INC     RC
        GLO     RC
        XRI     BUFE
        LBNZ    ID2
        LOAD    RC, PCBUF       ; only the buffer at $7400: INIT is still where the first ones go
        LDI     72H
        STR     RC
        INC     RC
        LDI     72H
        STR     RC
        LOAD    RD, DBASE
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R4
        DW      GETB1
        PLO     R8
        LOAD    R7, SEPS
ID3:    GLO     R8
        LBZ     ID4
        DEC     R8
        SEP     R4
        DW      GETB1
        STR     R7
        INC     R7
        LBR     ID3
ID4:    LDI     0
        STR     R7
        SEP     R4
        DW      GETB1
        PLO     RE
        LOAD    RD, DESZ
        GLO     RE
        STR     RD
        INC     RD              ; DCOUNT
        SEP     R4
        DW      GETB1
        STR     RD
        INC     RD
        SEP     R4
        DW      GETB1
        STR     RD
        INC     RD              ; DBASE
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RF, HISTB       ; no lines typed yet
ID5:    LDI     0
        STR     RF
        INC     RF
        GLO     RF
        XRI     LOW(HISTE)
        LBNZ    ID5
        SEP     R4
        DW      TPIN
        DB      27,'[m',27,'[2J',27,'[2;24r',27,'[24;1H',0
        LBR     GO
GETB1:  LOAD    RC, HAND        ; a byte, always by way of the buffer at $7400
        LDI     72H
        STR     RC
        LBR     GETB

USAGE:  SEP     R4
        DW      K_PIN
        DB      'Usage:  ZPLAY name        plays a text adventure, a version 3 story file (.Z3)',0DH,0AH,0
        LBR     BADEND
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        LBR     BADEND
NOFILE: SEP     R4
        DW      K_PIN
        DB      'ZPLAY: no such story file.',0DH,0AH,0
        LBR     BADEND
BADSIZ: SEP     R4
        DW      K_PIN
        DB      'ZPLAY: too big for a version 3 story.',0DH,0AH,0
        LBR     BADEND
BADVER: LDN     RF
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PIN
        DB      'ZPLAY: only version 3 stories (.Z3); this file starts with ',0
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PCRLF
        LBR     BADEND
PIECES: SEP     R4
        DW      K_PIN
        DB      'ZPLAY: the story (or /_ZWORK.DAT) is in too many pieces on the card. COPY it to a new name.',0DH,0AH,0
        LBR     BADEND
NOWORK: SEP     R4
        DW      K_PIN
        DB      'ZPLAY: no room on the card for its work file, /_ZWORK.DAT.',0DH,0AH,0
BADEND: LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     K_MAIN
WNAME:  DB      '_ZWORK  DAT'
NAME:   DS      11
PEND    EQU     $
        END
