; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; Its output: see COPYING.EXCEPTION.
; cc.asm - CC.PRG: CC name - a tiny C on LTOS, compiled to 1802 code: NAME.C (".C" if no extension is
; typed) -> NAME.ASM; then ASM NAME makes NAME.PRG, an LTOS program. The language is SC's (SC/tsc.py) with u8
; arrays, print(a u8 array), fopen / fgetc; the .ASM is SC/tsn.py's line for line (that is the reference:
; verify_cc.py checks it). One pass as the source is read (a sector at a time); the .ASM goes to the card a sector
; at a time as it is made (XFER's writer: the old file stays until the new one is all there, nothing is saved if
; there is a mistake). The strings, first values and variables are kept till the end: they come after the
; runtime's parts the program uses, copied from /BIN/CC.LIB (its HEAD part first of all).
;
; The code is written as the lines of text it makes: EM takes the codes after its call - an op (its number: 1-23
; take an operand, 21H-31H none), then the operand's code (a register 2-15, or A_ ..: REGA, REGB, T(K), a number,
; a text, ARG (a label or number), HIGH(ARG), LOW(ARG), L(LBL1), L(LBL2), REGS); 3CH / 3DH the op in OPV / OPV2;
; 3EH / 3FH the label line L(LBL1): / L(LBL2):; 0 the end. R7-RA are kept by EM and the output (not by NEXT).
;
; Memory: the code from $3000; the names SYMT-$65FF (24 bytes each); the strings and first values DATS-$69FF;
; the variables BSSS-$6BFF; CC's own variables $7000 (LTOS's command line: CC copies it to SBUF first); the output
; sector $7700; a string $7900; names $7A00; loops $7AA0; signs $7AE0; a line $7B00.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

SYMT    EQU     6080H           ; the names: 0-15 the name (0s after), 16 the kind (c v a b f), 17-18 the value
SYMTOP  EQU     6600H           ;  (c) or the label's number; 19 a function's parameters (v: 1 = a parameter, its
SYMSZ   EQU     24              ;  label numbered only), 20 1 = gives a value, 21-22 its first parameter's number
DATS    EQU     6600H           ; the strings ([4] n, 0, the length, the bytes) and first values ([5] n, the name, 0,
DATE    EQU     6A00H           ;  the value)
BSSS    EQU     6A00H           ; the variables ([5 6 7] n, the name, 0, the bytes)
BSSE    EQU     6C00H
OUTB    EQU     7700H           ; the .ASM's next sector
SBUF    EQU     7900H           ; a string (255)
NBUF    EQU     7A00H           ; the name being worked with (16, 0s after)
TBUF    EQU     7A10H           ; the token's name (16, 0s after)
CXBUF   EQU     7A20H           ; NBUF kept while a constant's name is looked for (16)
FNAMEB  EQU     7A30H           ; a function's name (16)
OPTXT   EQU     7A40H           ; "x expected" (16)
DBUF    EQU     7A50H           ; a number's digits (6)
EMPTY   EQU     7A5FH           ; "" (a parameter's label has no name)
SRCT    EQU     7A60H           ; the source's name (64)
LOOPS   EQU     7AA0H           ; break label (2), continue label (2) - 16 deep ($7AA0-$7ADF)
PNAMES  EQU     7B80H           ; the parameters' names (8 x 16)
SGNS    EQU     7AE0H           ; SGNS + k: 1 if T(k) holds an int (k 0-6)
PSGN    EQU     7AE8H           ; PSGN + n: 1 if parameter n is an int (8)
LBUF    EQU     7B00H           ; a line of CC.LIB (127)
NTEMP   EQU     6               ; working registers R7-RC
TEOF    EQU     0               ; token kinds
TNUM    EQU     1
TID     EQU     2
TSTR    EQU     3
TOP     EQU     4
KU16    EQU     1               ; keywords (KW of a name)
KVOID   EQU     2
KCONST  EQU     3
KIF     EQU     4
KELSE   EQU     5
KWHILE  EQU     6
KFOR    EQU     7
KBREAK  EQU     8
KCONT   EQU     9
KRET    EQU     10
KU8     EQU     11
KINT    EQU     12              ; int: a signed u16
KEXT    EQU     13              ; extern: a routine in an 1802 file, copied in
BPRINT  EQU     14              ; the builtins (names, not keywords)
BPRINTU EQU     15
BPUTC   EQU     16
BGETC   EQU     17
BHALT   EQU     18
BQ      EQU     19
BEF     EQU     20
BWAITEF EQU     21
BRTC    EQU     22
BFOPEN  EQU     23
BFGETC  EQU     24
BFGETS  EQU     25
BKEY    EQU     26              ; key(): the key waiting, or 0
BPRINTI EQU     27              ; printi(e): a signed number
BARGS   EQU     28              ; args(b): the command line into b
BRUN    EQU     29              ; run("cmd") / run(b): the line run as if typed (no coming back)
O_EQ    EQU     80H             ; two-character operators (in the order of OPS2)
O_NE    EQU     81H
O_LE    EQU     82H
O_GE    EQU     83H
O_AND   EQU     84H
O_OR    EQU     85H
O_INC   EQU     86H
O_DEC   EQU     87H
O_SHL   EQU     90H
O_SHR   EQU     91H
GLO_    EQU     1               ; EM's ops (1-23 take an operand)
GHI_    EQU     2
PLO_    EQU     3
PHI_    EQU     4
STR_    EQU     5
LDN_    EQU     6
LDA_    EQU     7
INC_    EQU     8
DEC_    EQU     9
SEP_    EQU     10
SEX_    EQU     11
LDI_    EQU     12
ADI_    EQU     13
ADCI_   EQU     14
SDI_    EQU     15
SDBI_   EQU     16
XRI_    EQU     17
LBR_    EQU     18
DW_     EQU     19
LBDF_   EQU     20              ; (the four jumps: XOR 1 is the other way)
LBNF_   EQU     21
LBZ_    EQU     22
LBNZ_   EQU     23
SMI_    EQU     24
SMBI_   EQU     25
ANI_    EQU     26
ORI_    EQU     27
IRX_    EQU     21H
LDX_    EQU     22H
LDXA_   EQU     23H
STXD_   EQU     24H
OR_     EQU     25H
AND_    EQU     26H
XOR_    EQU     27H
ADD_    EQU     28H
ADC_    EQU     29H
SM_     EQU     2AH
SMB_    EQU     2BH
SHL_    EQU     2CH
SHLC_   EQU     2DH
SHR_    EQU     2EH
SHRC_   EQU     2FH
SEQ_    EQU     30H
REQ_    EQU     31H
EOPV    EQU     3CH
EOPV2   EQU     3DH
EL1     EQU     3EH
EL2     EQU     3FH
A_A     EQU     10H             ; operands: REGA
A_B     EQU     11H             ;  REGB
A_R     EQU     12H             ;  T(K) = R(6 + K)
A_N     EQU     13H             ;  the number in the next byte
A_T     EQU     14H             ;  the text after it (0-ended)
A_ARG   EQU     15H             ;  ARG
A_HI    EQU     16H             ;  HIGH(ARG)
A_LO    EQU     17H             ;  LOW(ARG)
A_L1    EQU     18H             ;  L(LBL1)
A_L2    EQU     19H             ;  L(LBL2)
A_S     EQU     1AH             ;  REGS
U_PUTS  EQU     0002H           ; the runtime's parts (USED, WANT: in CC.LIB's order, HEAD bit 0)
U_PUTC  EQU     0004H
U_GETC  EQU     0008H
U_PRTU  EQU     0010H
U_MUL   EQU     0020H
U_DIV   EQU     0040H
U_MOD   EQU     0080H
U_DM    EQU     0100H
U_BLINK EQU     0200H
U_RTC   EQU     0400H
U_FILE  EQU     0800H
U_FGETS EQU     1000H
U_EF    EQU     2000H
U_INT   EQU     4000H           ; printi, signed / % (with PRINTU and DM)
U_ARGS  EQU     8000H           ; args (with FILE: its kernel check and names)
S_FILE  EQU     11              ; (FILE's part number: the kernel's names after it)

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:1.1',0
START:  LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, SBUF        ; the line first (the variables are where it is: LTOS's LINE, $7000)
ST00:   LDA     RF
        STR     RD
        INC     RD
        BNZ     ST00
        LOAD    RD, VARS        ; the variables 0
        LOAD    RC, VEND - VARS
ST0:    LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     ST0
        GHI     RC
        BNZ     ST0
        LOAD    RD, EMPTY
        LDI     0
        STR     RD
        LOAD    RF, SBUF
        SEP     R4              ; the name
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        XRI     '-'             ; -g: for DBG
        BNZ     AR0
        INC     RF
        LDA     RF
        ANI     0DFH
        XRI     'G'
        LBNZ    USE
        LOAD    RD, GFLAG
        LDI     1
        STR     RD
        SEP     R4
        DW      K_SKIPSP
AR0:    LOAD    RD, SRCT
        LDI     63
        PLO     RC
AR1:    LDN     RF
        BZ      AR2
        XRI     ' '
        BZ      AR2
        LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBZ     USE
        BR      AR1
AR2:    LDI     0
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBNZ    USE
        LOAD    RF, SRCT        ; no extension: .C; the output: .ASM
        SEP     R4
        DW      HASEXT
        BNF     AR3
        LOAD    RA, SSC
        SEP     R4
        DW      APPEND
AR3:    LOAD    RF, SRCT
        LOAD    RD, OUTT
AR4:    LDA     RF
        STR     RD
        INC     RD
        BNZ     AR4
        LOAD    RF, OUTT
        SEP     R4
        DW      HASEXT
        LDI     0
        STR     RA
        LOAD    RF, OUTT
        LOAD    RA, SASM
        SEP     R4
        DW      APPEND
        LOAD    RF, OUTT        ; a name for it?
        LOAD    RD, ON11
        SEP     R4
        DW      K_PARSE
        LBDF    BADOUT
        SEP     R4              ; the source there?
        DW      OPENSRC
        SEP     R4              ; the .ASM's entry
        DW      WSETUP
        LOAD    RD, WANT + 1    ; CC.LIB's HEAD
        LDI     1
        STR     RD
        SEP     R4
        DW      COPYLIB
        SEP     R4              ; -g: DBG's 'CDBG' and where its names are
        DW      GSIG
        SEP     R4              ; the source, from its start
        DW      OPENSRC
        LOAD    RD, LINE + 1
        LDI     1
        STR     RD
        LOAD    RD, SYME
        LDI     HIGH(SYMT)
        STR     RD
        INC     RD
        LDI     LOW(SYMT)
        STR     RD
        LOAD    RD, DATP
        LDI     HIGH(DATS)
        STR     RD
        INC     RD
        LDI     LOW(DATS)
        STR     RD
        LOAD    RD, BSSP
        LDI     HIGH(BSSS)
        STR     RD
        INC     RD
        LDI     LOW(BSSS)
        STR     RD
        SEP     R4              ; the first two characters, the first token
        DW      NEXTCH
        SEP     R4
        DW      NEXTCH
        SEP     R4
        DW      NEXT
        SEP     R4
        DW      PROGRAM
        LOAD    RD, USED        ; the runtime's parts used (/ and % need DM)
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        ANI     LOW(U_DIV + U_MOD)
        BZ      ST2
        GHI     RC
        ORI     HIGH(U_DM)
        PHI     RC
ST2:    LOAD    RD, WANT
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R4
        DW      COPYLIB
        SEP     R4
        DW      COPYX
        SEP     R4
        DW      DATAOUT
        SEP     R4              ; -g: the program's names
        DW      GTAB
        SEP     R4
        DW      BSSOUT
        LBR     WFIN
USE:    SEP     R4
        DW      K_PIN
        DB      'Usage: CC [-g] name   (name.C -> name.ASM, then ASM name: HELP CC)',0DH,0AH,0
FAILST: SEP     R4              ; nothing saved: the clusters taken given back
        DW      WFREE
        LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     K_MAIN
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
NOSRC:  SEP     R4
        DW      K_PIN
        DB      'CC: there is no ',0
        LOAD    RF, SRCT
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PCRLF
        LBR      FAILST
BADOUT: SEP     R4
        DW      K_PIN
        DB      'CC: not a name for the output: ',0
        LOAD    RF, OUTT
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PCRLF
        LBR     FAILST
NOLIB:  SEP     R4
        DW      K_PIN
        DB      'CC: no CC.LIB in /LIB, /BIN or / - nothing saved.',0DH,0AH,0
        LBR     FAILST
SSC:    DB      '.C',0
SASM:   DB      '.ASM',0
LLIB:   DB      '/LIB/CC.LIB',0
SLIB:   DB      '/BIN/CC.LIB',0
; OPENSRC: the source (SRCT) open at its start (none, or a folder: NOSRC)
OPENSRC: LOAD   RF, SRCT
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        LBDF    NOSRC
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBDF    NOSRC
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    NOSRC
OPEN2:  SEP     R4
        DW      KS_FOPEN
        LOAD    RD, SREM        ; nothing read yet
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        SEP     R5
; OPENLIB: CC.LIB open at its start: /LIB/CC.LIB, else /BIN/CC.LIB, else /CC.LIB (an older SYSRX put it in the root)
OPENLIB: LOAD   RF, LLIB
        SEP     R4
        DW      OPENL
        BNF     OPEN2
        LOAD    RF, SLIB
        SEP     R4
        DW      OPENL
        BNF     OPEN2
        LOAD    RF, SLIB + 4
        SEP     R4
        DW      OPENL
        BNF     OPEN2
        BR      NOLIB
OPENL:  LOAD    RD, FN11        ; RF -> a name: DF = 0 if it is a file there (found)
        SEP     R4
        DW      K_PARSE
        BDF     OL9
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        BDF     OL9
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        BNZ     OL9
        SHR                     ; (D = 0: DF = 0)
        SEP     R5
OL9:    LDI     1
        SHR
        SEP     R5

; ==== from SC.PRG (sc.asm): the names of files, mistakes, reading the source, the tokens, the names
HASEXT: LDI     0
        PHI     RA
HX1:    LDN     RF
        BZ      HX9
        XRI     '/'
        BNZ     HX2
        LDI     0
        PHI     RA
HX2:    LDN     RF
        XRI     '.'
        BNZ     HX3
        GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
HX3:    INC     RF
        BR      HX1
HX9:    GHI     RA
        BZ      HX8
        LDI     0
        SHR
        SEP     R5
HX8:    LDI     1
        SHR
        SEP     R5
; APPEND: the text at RA after the one at RF
APPEND: LDN     RF
        BZ      AP1
        INC     RF
        BR      APPEND
AP1:    LDA     RA
        STR     RF
        INC     RF
        BNZ     AP1
        SEP     R5
; PSTR: RF -> 0-ended text, out
PSTR:   LDA     RF
        BZ      PS9
        SEP     R4
        DW      K_OUT
        BR      PSTR
PS9:    SEP     R5

; ==== mistakes: "NAME.C line n: what", $? 1, nothing saved
; ERRM: mistake n (the byte after the call): line n of CC.LIB's last part (after ";@ERRS"), a % in it the name
;       (NBUF) - the texts are not in CC.PRG (room).  ERRX: the text at RF.
ERRM:   LDN     R6
        STXD                    ; [n]
        SEP     R4
        DW      ERRHD
        SEP     R4
        DW      OPENLIB
EM1:    SEP     R4              ; "@ER" (";@ERRS")
        DW      GETB
        BDF     ERRT9
        XRI     '@'
        BNZ     EM1
        SEP     R4
        DW      GETB
        XRI     'E'
        BNZ     EM1
        SEP     R4
        DW      GETB
        XRI     'R'
        BNZ     EM1
EM2:    SEP     R4              ; to its line's end, then n - 1 lines more
        DW      GETB
        BDF     ERRT9
        XRI     0AH
        BNZ     EM2
        IRX
        LDX
        SMI     1
        STXD
        BNZ     EM2
EM3:    SEP     R4              ; the line out (CR left out)
        DW      GETB
        BDF     ERRT9
        XRI     0AH
        BZ      ERRT9
        XRI     0AH XOR 0DH
        BZ      EM3
        XRI     0DH XOR '%'
        BNZ     EM4
        LOAD    RF, NBUF
        SEP     R4
        DW      PSTR
        BR      EM3
EM4:    XRI     '%'
        SEP     R4
        DW      K_OUT
        BR      EM3
ERRT1:  GHI     R6              ; (ERRX) the text at R6
        PHI     RF
        GLO     R6
        PLO     RF
        SEP     R4
        DW      PSTR
ERRT9:  SEP     R4
        DW      K_PCRLF
        LBR     FAILST
ERRX:   GHI     RF              ; (keep it while the header goes out)
        PHI     R6
        GLO     RF
        PLO     R6
        SEP     R4
        DW      ERRHD
        BR      ERRT1
ERRHD:  LOAD    RF, SRCT        ; "NAME.C line n: "
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ' line ',0
        LOAD    RD, LINE
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RD
        GHI     RF
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ': ',0
        SEP     R5

; ==== reading the source: NEXTCH - CUR = NXT, NXT = the next character (CR and CR LF are LF; 0 the end)
NEXTCH: LOAD    RD, NXT
        LDN     RD
        PLO     RE
        LOAD    RD, CUR
        GLO     RE
        STR     RD
NC1:    SEP     R4
        DW      GETB
        LBDF    NCEOF
        PLO     RE
        XRI     0DH
        BNZ     NC2
        LOAD    RD, CRF         ; CR: LF, and an LF after it left out
        LDI     1
        STR     RD
        LDI     0AH
        BR     NC4
NC2:    GLO     RE
        XRI     0AH
        BNZ    NC3
        LOAD    RD, CRF
        LDN     RD
        BZ     NC3
        LDI     0
        STR     RD
        LBR     NC1
NC3:    LOAD    RD, CRF
        LDI     0
        STR     RD
        GLO     RE
NC4:    PLO     RE
        LOAD    RD, NXT
        GLO     RE
        STR     RD
        SEP     R5
NCEOF:  LDI     0
        BR      NC4
; GETB: the file's next byte -> D, DF = 0; DF = 1 at its end
GETB:   LOAD    RD, SREM
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
GB1:    GHI     RC
        BNZ     GB2
        GLO     RC
        BNZ     GB2
        GLO     R7              ; (the kernel's read uses R7-RB: kept)
        STXD
        GHI     R7
        STXD
        GLO     R8
        STXD
        GHI     R8
        STXD
        GLO     R9
        STXD
        GHI     R9
        STXD
        GLO     RA
        STXD
        GHI     RA
        STXD
        GLO     RB
        STXD
        GHI     RB
        STXD
        SEP     R4
        DW      KS_FREAD
        IRX
        LDXA
        PHI     RB
        LDXA
        PLO     RB
        LDXA
        PHI     RA
        LDXA
        PLO     RA
        LDXA
        PHI     R9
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
        BDF     GB9
        LOAD    RD, SPTR
        LDI     HIGH(KS_DATBUF)
        STR     RD
        INC     RD
        LDI     LOW(KS_DATBUF)
        STR     RD
        BR      GB1
GB9:    LDI     1
        SHR
        SEP     R5
GB2:    DEC     RC
        LOAD    RD, SREM
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, SPTR
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LDA     RC
        PLO     RE
        GLO     RC
        STR     RD
        DEC     RD
        GHI     RC
        STR     RD
        LDI     0
        SHR
        GLO     RE
        SEP     R5
INCLINE: LOAD   RD, LINE + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        SEP     R5
; CURIS: D = a character: DF = 0 if CUR is it
CURIS:  PLO     RE
        LOAD    RD, CUR
        LDN     RD
        STR     R2
        GLO     RE
        XOR
        BZ      CI9
        LDI     1
        SHR
        SEP     R5
CI9:    SHR
        SEP     R5

; ==== the tokens: NEXT -> TKIND, TVAL, TOPC (an operator), KW (a name's keyword), NBUF, SBUF/SLEN
NEXT:   LOAD    RD, CUR         ; spaces, new lines, comments
        LDN     RD
        LBZ     NXEOF
        XRI     0AH
        BNZ     NX1
        SEP     R4
        DW      INCLINE
        BR      NXSKIP
NX1:    LDN     RD
        XRI     ' '
        BZ      NXSKIP
        LDN     RD
        XRI     09H
        BNZ     NX2
NXSKIP: SEP     R4
        DW      NEXTCH
        BR      NEXT
NX2:    LDN     RD
        XRI     '/'
        LBNZ    NX4
        LOAD    RD, NXT
        LDN     RD
        XRI     '/'
        BNZ     NX3
NX2A:   SEP     R4              ; // to the line's end
        DW      NEXTCH
        LOAD    RD, CUR
        LDN     RD
        LBZ      NEXT
        XRI     0AH
        BNZ     NX2A
        LBR      NEXT
NX3:    LDN     RD
        XRI     '*'
        BNZ    NX4
        SEP     R4              ; /* to */
        DW      NEXTCH
        SEP     R4
        DW      NEXTCH
NX3A:   LOAD    RD, CUR
        LDN     RD
        BNZ     NX3B
        SEP     R4
        DW      ERRM
        DB      1               ; a /* with no */
NX3B:   XRI     '*'
        BNZ     NX3C
        LOAD    RD, NXT
        LDN     RD
        XRI     '/'
        BNZ     NX3C
        SEP     R4
        DW      NEXTCH
        SEP     R4
        DW      NEXTCH
        LBR     NEXT
NX3C:   LOAD    RD, CUR
        LDN     RD
        XRI     0AH
        BNZ     NX3D
        SEP     R4
        DW      INCLINE
NX3D:   SEP     R4
        DW      NEXTCH
        BR      NX3A
NXEOF:  LDI     TEOF
        BR      SETK
NX4:    LOAD    RD, CUR         ; a number?
        LDN     RD
        SMI     '0'
        BNF     NX5
        SMI     10
        BDF     NX5
        LBR     LXNUM
NX5:    LDN     RD
        XRI     27H
        LBZ     LXCHR
        LDN     RD
        XRI     22H
        LBZ     LXSTR
        LDN     RD
        SEP     R4
        DW      ISLET
        LBNF    LXID
        LOAD    RA, OPS2        ; two characters?
        LDI     80H
        PLO     RB
NX6:    LDN     RA
        BZ      NX7
        LOAD    RD, CUR
        LDA     RA
        STR     R2
        LDN     RD
        XOR
        BNZ     NX6A
        LOAD    RD, NXT
        LDN     RA
        STR     R2
        LDN     RD
        XOR
        BNZ     NX6A
        SEP     R4
        DW      NEXTCH
        SEP     R4
        DW      NEXTCH
        GLO     RB
        BR      SETOP
NX6A:   INC     RA
        INC     RB
        BR      NX6
NX7:    LOAD    RA, OPS1        ; one
NX7A:   LDA     RA
        BZ      NXBAD
        STR     R2
        LOAD    RD, CUR
        LDN     RD
        XOR
        BNZ     NX7A
        LDN     RD
        PLO     RB
        SEP     R4
        DW      NEXTCH
        GLO     RB
SETOP:  PLO     RE              ; D = the operator's code
        LOAD    RD, TOPC
        GLO     RE
        STR     RD
        LDI     TOP
SETK:   PLO     RE
        LOAD    RD, TKIND
        GLO     RE
        STR     RD
        SEP     R5
NXBAD:  SEP     R4
        DW      ERRM
        DB      2               ; not a character of Stellar C
OPS2:   DB      '==!=<=>=&&||++--+=-=*=/=%=&=|=^=<<>>',0
OPS1:   DB      '+-*/%&|^~!<>=(){}[];,',0
; ISLET: D a letter or _ ? DF = 0
ISLET:  PLO     RE
        XRI     '_'
        BZ      IL9
        GLO     RE
        ANI     0DFH
        SMI     'A'
        BNF     IL8
        SMI     26
        BNF     IL9
IL8:    LDI     1
        SHR
        SEP     R5
IL9:    LDI     0
        SHR
        SEP     R5
; a number: 123 or 0x1F (over 65535: a mistake)
LXNUM:  LDI     0
        PHI     R8
        PLO     R8
        PLO     R9              ; R9.0: over 16 bits
        LDN     RD
        XRI     '0'
        BNZ     LN1
        LOAD    RD, NXT
        LDN     RD
        ANI     0DFH
        XRI     'X'
        BZ      LXHEX
LN1:    LOAD    RD, CUR         ; decimal: x 10 + the digit
        LDN     RD
        SMI     '0'
        BNF     LN9
        SMI     10
        BDF     LN9
        LDN     RD
        SMI     '0'
        PLO     RE
        GLO     R8              ; R8 x 2 -> R7
        SHL
        PLO     R7
        GHI     R8
        SHLC
        PHI     R7
        BNF     LN2
        INC     R9
LN2:    GLO     R7              ; x 8 -> R8
        SHL
        PLO     R8
        GHI     R7
        SHLC
        PHI     R8
        BNF     LN3
        INC     R9
LN3:    GLO     R8
        SHL
        PLO     R8
        GHI     R8
        SHLC
        PHI     R8
        BNF     LN4
        INC     R9
LN4:    GLO     R7              ; x 8 + x 2
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        GHI     R7
        STR     R2
        GHI     R8
        ADC
        PHI     R8
        BNF     LN5
        INC     R9
LN5:    GLO     RE
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        GHI     R8
        ADCI    0
        PHI     R8
        BNF     LN6
        INC     R9
LN6:    SEP     R4
        DW      NEXTCH
        BR      LN1
LN9:    GLO     R9
        BZ      LNOK
LNBIG:  SEP     R4
        DW      ERRM
        DB      3               ; a number over 65535
LNOK:   LOAD    RD, TVAL
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        LDI     TNUM
        LBR     SETK
LXHEX:  SEP     R4              ; 0x: digits
        DW      NEXTCH
        SEP     R4
        DW      NEXTCH
        LDI     0
        PLO     R7              ; R7.0: digits
LH1:    LOAD    RD, CUR
        LDN     RD
        SEP     R4
        DW      HEXD
        BDF     LH9
        PLO     RE
        GHI     R8              ; a digit would push one out of 16 bits?
        ANI     0F0H
        BZ      LH2
        INC     R9
LH2:    LDI     4
        PLO     RB
LH3:    GLO     R8
        SHL
        PLO     R8
        GHI     R8
        SHLC
        PHI     R8
        DEC     RB
        GLO     RB
        BNZ     LH3
        GLO     RE
        STR     R2
        GLO     R8
        OR
        PLO     R8
        INC     R7
        SEP     R4
        DW      NEXTCH
        BR      LH1
LH9:    GLO     R7
        BNZ     LN9
        SEP     R4
        DW      ERRM
        DB      4               ; 0x with no digits
; HEXD: D a hex digit -> its value, DF = 0
HEXD:   PLO     RE
        SMI     '0'
        LBNF     HDN
        SMI     10
        LBNF     HD1
        GLO     RE
        ANI     0DFH
        SMI     'A'
        BNF     HDN
        SMI     6
        BDF     HDN
        ADI     16
        LSKP
HD1:    ADI     10
        PLO     RE
        LDI     0
        SHR
        GLO     RE
        SEP     R5
HDN:    LDI     1
        SHR
        SEP     R5
; 'c'
LXCHR:  SEP     R4
        DW      NEXTCH
        LOAD    RD, CUR
        LDN     RD
        BZ      LCBAD
        XRI     27H
        BZ      LCBAD
        XRI     2DH             ; (27H ^ 0AH)
        BZ      LCBAD
        SEP     R4
        DW      ESCAPE
        PLO     R8
        LDI     0
        PHI     R8
        LDI     27H
        SEP     R4
        DW      CURIS
        BNF     LC2
        SEP     R4
        DW      ERRM
        DB      5               ; no closing '
LC2:    SEP     R4
        DW      NEXTCH
        LBR     LNOK
LCBAD:  SEP     R4
        DW      ERRM
        DB      6               ; not a character
; "text"
LXSTR:  SEP     R4
        DW      NEXTCH
        LOAD    RD, SLEN
        LDI     0
        STR     RD
LS1:    LOAD    RD, CUR
        LDN     RD
        XRI     22H
        BZ      LS9
        LDN     RD
        BZ      LSOPEN
        XRI     0AH
        BZ      LSOPEN
        SEP     R4
        DW      ESCAPE
        PLO     RE
        LOAD    RD, SLEN
        LDN     RD
        PLO     RA
        ADI     1
        BZ      LSBIG
        STR     RD
        LDI     HIGH(SBUF)
        PHI     RA
        GLO     RE
        STR     RA
        BR      LS1
LS9:    SEP     R4
        DW      NEXTCH
        LDI     TSTR
        LBR     SETK
LSOPEN: SEP     R4
        DW      ERRM
        DB      7               ; no closing "
LSBIG:  SEP     R4
        DW      ERRM
        DB      8               ; a string over 254 characters
; ESCAPE: a character of a 'c' or "text" (\n \r \t \b \e \0 \\ \' \") -> D
ESCAPE: LOAD    RD, CUR
        LDN     RD
        PLO     R9
        SEP     R4
        DW      NEXTCH
        GLO     R9
        XRI     5CH
        BZ      ES1
        GLO     R9
        SEP     R5
ES1:    LOAD    RD, CUR
        LDN     RD
        PLO     R9
        SEP     R4
        DW      NEXTCH
        LOAD    RA, ESCT
ES2:    LDA     RA
        BZ      ES9
        STR     R2
        GLO     R9
        XOR
        BZ      ES3
        INC     RA
        BR      ES2
ES3:    LDN     RA
        SEP     R5
ES9:    SEP     R4
        DW      ERRM
        DB      9               ; not an escape
ESCT:   DB      'n',0AH,'r',0DH,'t',09H,'b',08H,'e',1BH,'0',0,5CH,5CH,27H,27H,22H,22H,0
; a name: up to 15 letters, digits and _ -> NBUF (0s after); KW its keyword (0: none)
LXID:   LOAD    RD, TBUF
        LDI     16
        PLO     RC
LI0:    LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     LI0
        LDI     0
        PLO     RB
LI1:    LOAD    RD, CUR
        LDN     RD
        SEP     R4
        DW      ISLET
        LBNF     LI2
        LDN     RD
        SMI     '0'
        LBNF     LI5
        SMI     10
        LBDF     LI5
LI2:    GLO     RB
        XRI     15
        BNZ     LI3
        SEP     R4
        DW      ERRM
        DB      10               ; a name over 15 letters
LI3:    GLO     RB
        ADI     LOW(TBUF)
        PLO     RA
        LDI     HIGH(TBUF)
        PHI     RA
        LDN     RD
        STR     RA
        INC     RB
        SEP     R4
        DW      NEXTCH
        LBR      LI1
LI5:    LOAD    RD, KW          ; a keyword?
        LDI     0
        STR     RD
        LOAD    RA, KWT
        LDI     1
        PLO     RB
LI6:    LDN     RA
        BZ      LI9
        SEP     R4
        DW      NAMEQ           ; the 0-ended text at RA = NBUF? (RA past it)
        BDF     LI7
        LOAD    RD, KW
        GLO     RB
        STR     RD
        BR      LI9
LI7:    INC     RB
        BR      LI6
LI9:    LDI     TID
        LBR     SETK
KWT:    DB      'u16',0,'void',0,'const',0,'if',0,'else',0,'while',0,'for',0,'break',0,'continue',0,'return',0
        DB      'u8',0,'int',0,'extern',0,'print',0,'printu',0,'putc',0,'getc',0,'halt',0,'q',0,'ef',0,'waitef',0,'rtc',0
        DB      'fopen',0,'fgetc',0,'fgets',0,'key',0,'printi',0,'args',0,'run',0,0
; NAMEQ: the 0-ended text at RA = TBUF? DF = 0; RA ends past its 0 either way
NAMEQ:  LOAD    RD, TBUF
        LDI     0
        PLO     RE
NQ1:    LDA     RA
        STR     R2
        LDA     RD
        XOR
        BZ      NQ2
        LDI     1
        PLO     RE
NQ2:    LDN     R2
        BNZ     NQ1
        GLO     RE
        SHR
        SEP     R5

; ---- token tests: ISOP / TAKEOP / NEEDOP (D = the operator's code), ISKW / TAKEKW (D = the keyword)
ISOP:   PLO     RE              ; DF = 0 if the token is it
        LOAD    RD, TKIND
        LDN     RD
        XRI     TOP
        BNZ     NO
        LOAD    RD, TOPC
        LDN     RD
        STR     R2
        GLO     RE
        XOR
        BNZ     NO
YES:    LDI     0
        SHR
        SEP     R5
NO:     LDI     1
        SHR
        SEP     R5
ISKW:   PLO     RE
        LOAD    RD, TKIND
        LDN     RD
        XRI     TID
        BNZ     NO
        LOAD    RD, KW
        LDN     RD
        STR     R2
        GLO     RE
        XOR
        BNZ    NO
        BR     YES
TAKEOP: SEP     R4
        DW      ISOP
        BDF    NO
TK1:    SEP     R4
        DW      NEXT
        BR     YES
TAKEKW: SEP     R4
        DW      ISKW
        BDF    NO
        BR      TK1
NEEDOP: PLO     R9              ; "x expected"
        SEP     R4
        DW      TAKEOP
        BNF     NE9
        LOAD    RF, OPTXT
        GLO     R9
        SEP     R4
        DW      OPNAME          ; -> "x expected" at OPTXT
        LOAD    RF, OPTXT
        LBR     ERRX
NE9:    SEP     R5
NEEDKW: SEP     R4              ; (only u16 or int: a parameter)
        DW      TAKETY
        BNF     NE9
        SEP     R4
        DW      ERRM
        DB      11               ; u16 or int expected
; TAKETY: u16 or int taken? DF = 0 if so; ISINT = 1 for int, else 0
TAKETY: LDI     KINT
        SEP     R4
        DW      TAKEKW
        LDI     1
        BNF     TY1
        LDI     KU16
        SEP     R4
        DW      TAKEKW
        LDI     0
TY1:    PLO     RE
        LOAD    RD, ISINT
        GLO     RE
        STR     RD
        SEP     R5
; OPNAME: D = an operator's code -> "its text expected" at RF
OPNAME: PLO     RE
        ANI     80H
        BZ      ON1
        GLO     RE              ; two characters: from OPS2
        ANI     1FH
        SHL
        ADI     LOW(OPS2)
        PLO     RA
        LDI     HIGH(OPS2)
        ADCI    0
        PHI     RA
        LDA     RA
        STR     RF
        INC     RF
        LDN     RA
        BR      ON2
ON1:    GLO     RE
ON2:    STR     RF
        INC     RF
        LOAD    RA, SEXP
        LBR     AP1
SEXP:   DB      ' expected',0
; NAME: the token a name (not a keyword) -> NBUF (NKW its builtin's number, if one); on to the next token
NAME:   LOAD    RD, TKIND
        LDN     RD
        XRI     TID
        BNZ     NM9
        LOAD    RD, KW
        LDN     RD
        BZ      NM1
        SMI     BPRINT
        BNF     NM9
NM1:    LOAD    RD, KW
        LDN     RD
        PLO     RE
        LOAD    RD, NKW
        GLO     RE
        STR     RD
        SEP     R4
        DW      TBNAME
        LBR     NEXT
NM9:    SEP     R4
        DW      ERRM
        DB      12               ; a name expected
; TBNAME: NBUF = TBUF
TBNAME: LOAD    RA, TBUF
        LOAD    RD, NBUF
        LDI     16
        PLO     RC
TB1:    LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     TB1
        SEP     R5

; ==== names
; FIND: NBUF -> RA = its entry (the last one of that name), DF = 0; DF = 1 none
FIND:   LOAD    RD, SYME
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
FD1:    GHI     RA
        XRI     HIGH(SYMT)
        BNZ     FD2
        GLO     RA
        XRI     LOW(SYMT)
        LBZ     NO
FD2:    GLO     RA
        SMI     SYMSZ
        PLO     RA
        GHI     RA
        SMBI    0
        PHI     RA
        SEP     R4
        DW      SYMEQ
        LBDF     FD1
        SEP     R5
; SYMEQ: the entry at RA's name = NBUF? DF = 0 (RA kept)
SYMEQ:  GHI     RA
        PHI     RC
        GLO     RA
        PLO     RC
        LOAD    RD, NBUF
        LDI     16
        PLO     RB
SQ1:    LDA     RC
        STR     R2
        LDA     RD
        XOR
        LBNZ    NO
        DEC     RB
        GLO     RB
        BNZ    SQ1
        LBR     YES
; ADD: NBUF a new name, D its kind, RC its value -> RA its entry (defined twice in this function, or among the
;      globals: a mistake)
ADD:    PLO     R9
        GHI     RC
        PHI     R8
        GLO     RC
        PLO     R8
        LOAD    RD, FN          ; from NGLOB in a function, else from the start
        LDA     RD
        BZ      AD0
        LOAD    RD, NGLOB
        BR      AD0A
AD0:    LOAD    RA, SYMT
        BR      AD1
AD0A:   LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
AD1:    LOAD    RD, SYME
        LDA     RD
        STR     R2
        GHI     RA
        XOR
        BNZ     AD2
        LDN     RD
        STR     R2
        GLO     RA
        XOR
        BZ      AD3
AD2:    SEP     R4
        DW      SYMEQ
        BDF     AD2A
        SEP     R4
        DW      ERRM
        DB      13               ; % defined twice
AD2A:   GLO     RA
        ADI     SYMSZ
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        BR      AD1
AD3:    GLO     RA              ; room? (RA + 24 <= SYMTOP)
        SMI     LOW(SYMTOP - SYMSZ)
        GHI     RA
        SMBI    HIGH(SYMTOP - SYMSZ)
        BNF     AD4
        BZ      AD3A
        BR      AD3B
AD3A:   GLO     RA
        XRI     LOW(SYMTOP - SYMSZ)
        BZ      AD4
AD3B:
        SEP     R4
        DW      ERRM
        DB      14               ; too many names
AD4:    LOAD    RD, NBUF
        LDI     16
        PLO     RB
AD5:    LDA     RD
        STR     RA
        INC     RA
        DEC     RB
        GLO     RB
        BNZ     AD5
        GLO     R9              ; kind, value, 0s
        STR     RA
        INC     RA
        GHI     R8
        STR     RA
        INC     RA
        GLO     R8
        STR     RA
        INC     RA
        LDI     4
        PLO     RB
AD6:    LDI     0
        STR     RA
        INC     RA
        DEC     RB
        GLO     RB
        BNZ     AD6
        LOAD    RD, ISINT       ; 23: 1 = an int
        LDN     RD
        STR     RA
        INC     RA
        LOAD    RD, SYME
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        GLO     RA
        SMI     SYMSZ
        PLO     RA
        GHI     RA
        SMBI    0
        PHI     RA
        SEP     R5
; CEXPR: a constant: [-] a number, a character, a constant's name -> RC
CEXPR:  LDI     '-'
        SEP     R4
        DW      TAKEOP
        LDI     0
        BDF     CX0
        LDI     1
CX0:    PLO     R9
        GLO     R9
        STXD
        LOAD    RD, TKIND
        LDN     RD
        XRI     TNUM
        BNZ     CX2
        LOAD    RD, TVAL
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LBR     CX5
CX2:    LDN     RD
        XRI     TID
        LBNZ    CX9
        LOAD    RA, NBUF        ; (NBUF kept: it may be the name being declared)
        LOAD    RD, CXBUF
        LDI     16
        PLO     RC
CX2A:   LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     CX2A
        SEP     R4
        DW      TBNAME
        SEP     R4
        DW      FIND
        BDF    CX3
        GLO     RA
        ADI     16
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        LDA     RA
        XRI     'c'
        BNZ     CX3
        LDA     RA
        PHI     RC
        LDN     RA
        PLO     RC
        LOAD    RA, CXBUF       ; NBUF back
        LOAD    RD, NBUF
        LDI     16
        PLO     RB
CX4:    LDA     RA
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        BNZ     CX4
CX5:    GHI     RC
        STXD
        GLO     RC
        STXD
        SEP     R4
        DW      NEXT
        IRX
        LDXA
        PLO     RC
        LDXA
        PHI     RC
        LDX
        BZ      CX6
        GLO     RC              ; - : 0 - it
        SDI     0
        PLO     RC
        GHI     RC
        SDBI    0
        PHI     RC
CX6:    SEP     R5
CX3:    SEP     R4
        DW      ERRM
        DB      15               ; % is not a constant
CX9:    SEP     R4
        DW      ERRM
        DB      16               ; a constant expected


; ==== CC.LIB: COPYLIB - its parts in WANT (bit n: the n-th part) copied out; the HEAD pass ends at the part
;      after HEAD. The kernel's names (KSOUT) come after FILE. A CR is left out.
COPYLIB: SEP    R4
        DW      OPENLIB
        LOAD    RD, CPY
        LDI     0
        STR     RD
        INC     RD              ; (SECI: none yet)
        LDI     0FFH
        STR     RD
CL1:    LOAD    RA, LBUF        ; a line
CL2:    SEP     R4
        DW      GETB
        LBDF    CLEOF
        PLO     RE
        XRI     0DH
        BZ      CL2
        GLO     RE
        XRI     0AH
        BZ      CL3
        GLO     RE
        STR     RA
        GLO     RA
        XRI     LOW(LBUF + 126)
        BZ      CL2
        INC     RA
        BR      CL2
CL3:    LDI     0
        STR     RA
        LOAD    RA, LBUF
        LDA     RA
        XRI     ';'
        LBNZ    CL5
        LDA     RA
        XRI     '@'
        LBNZ    CL5
        SEP     R4              ; a part starts: the one before ends
        DW      CLEND
        LDN     RA              ; ";@+NAME": the file goes on in NAME (an extern file too big for one)
        XRI     '+'
        BNZ     CL3B
        INC     RA
        LOAD    RD, EXTN
CL3C:   LDA     RA
        STR     RD
        INC     RD
        BNZ     CL3C
        LBR     XC1
CL3B:   LOAD    RD, SECI        ; the HEAD pass: done
        LDN     RD
        BNZ     CL3A
        LOAD    RD, CPY
        LDN     RD
        BZ      CL3A
        SEP     R5
CL3A:   LOAD    RB, SECT        ; which part? RB -> the names, R9.0 its number
        LDI     0
        PLO     R9
CL4:    LDN     RB
        BZ      CL4X            ; (not one: 0FFH)
        LOAD    RA, LBUF + 2
CL4A:   LDN     RB
        STR     R2
        LDA     RA
        XOR
        BNZ     CL4B
        LDA     RB
        BNZ     CL4A
        BR      CL4C            ; the same (to the 0)
CL4B:   LDA     RB              ; past this name
        BNZ     CL4B
        INC     R9
        BR      CL4
CL4X:   LDI     0FFH
        PLO     R9
CL4C:   LOAD    RD, SECI
        GLO     R9
        STR     RD
        LOAD    RD, WANT        ; CPY = WANT's bit R9.0
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GLO     R9
        XRI     0FFH
        BZ      CL4E
CL4D:   GLO     R9
        BZ      CL4F
        GHI     RC
        SHR
        PHI     RC
        GLO     RC
        SHRC
        PLO     RC
        DEC     R9
        BR      CL4D
CL4E:   LDI     0
        PLO     RC
CL4F:   GLO     RC
        ANI     1
        PLO     RE
        LOAD    RD, CPY
        GLO     RE
        STR     RD
        LBR     CL1
CL5:    LOAD    RD, CPY         ; a line of a part: out if it is wanted
        LDN     RD
        LBZ     CL1
        LOAD    RB, LBUF
        SEP     R4
        DW      PTSOUT
        LDI     0AH
        SEP     R4
        DW      OUTC
        LBR     CL1
; PTSOUT: RB -> text, out, a Tab as spaces to the next 8th column (CC.LIB is kept short with them)
PTSOUT: LDA     RB
        LBZ     PSO9
        XRI     09H
        BZ      PT1
        DEC     RB
        LDA     RB
        SEP     R4
        DW      OUTC
        BR      PTSOUT
PT1:    LDI     ' '
        SEP     R4
        DW      OUTC
        LOAD    RD, COL
        LDN     RD
        ANI     7
        BNZ     PT1
        BR      PTSOUT
CLEOF:  BR      CLEND
; COPYX: the extern file (EXTN), if there is one: /LIB/name, else the name as given - copied whole, up to a line
;        starting ";@" (as a part of CC.LIB is)
COPYX:  LOAD    RD, EXTN
        LDN     RD
        BNZ     XC1
        SEP     R5
XC1:    LOAD    RD, SBUF        ; "/LIB/" + the name
        LOAD    RA, LLIB
        LDI     5
        PLO     RC
XC2:    LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     XC2
        LOAD    RA, EXTN
XC3:    LDA     RA
        STR     RD
        INC     RD
        BNZ     XC3
        LOAD    RF, SBUF
        SEP     R4
        DW      OPENL
        BNF     XC5
        LOAD    RF, EXTN
        SEP     R4
        DW      OPENL
        BNF     XC5
        SEP     R4
        DW      ERRM
        DB      52
XC5:    SEP     R4
        DW      OPEN2
        LOAD    RD, CPY         ; every line (SECI 1: not the HEAD pass, not FILE)
        LDI     1
        STR     RD
        INC     RD
        STR     RD
        LBR     CL1
; CLEND: a part ends: after FILE (copied), the kernel's names
CLEND:  LOAD    RD, SECI
        LDN     RD
        XRI     S_FILE
        LBNZ     CE9
        LOAD    RD, CPY
        LDN     RD
        LBZ      CE9
        LOAD    RA, KSTAB       ; "KS_FINDN  EQU     01D85H"
CE1:    LDN     RA
        LBZ      CE9
        GHI     RA
        PHI     RB
        GLO     RA
        PLO     RB
        SEP     R4
        DW      PSOUT
        GHI     RB
        PHI     RA
        GLO     RB
        PLO     RA
        LDI     9
        SEP     R4
        DW      PADTO
        SEP     R4
        DW      POUTI
        DB      ' EQU     0',0
        LDA     RA
        PHI     RC
        LDA     RA
        PLO     RC
        SEP     R4
        DW      PHEX4
        SEP     R4
        DW      POUTI
        DB      'H',0AH,0
        LBR      CE1
CE9:    SEP     R5
SECT:   DB      'HEAD',0,'PUTS',0,'PUTC',0,'GETC',0,'PRINTU',0,'MUL',0,'DIV',0,'MOD',0,'DM',0,'BLINK',0,'RTC',0
        DB      'FILE',0,'FGETS',0,'EF',0,'INT',0,'ARGS',0,0
KSTAB:  DB      'KS_MNTCHK',0
        DW      KS_MNTCHK
        DB      'KS_FINDN',0
        DW      KS_FINDN
        DB      'KS_DATTR',0
        DW      KS_DATTR
        DB      'KS_FOPEN',0
        DW      KS_FOPEN
        DB      'KS_FREAD',0
        DW      KS_FREAD
        DB      'KS_DATBUF',0
        DW      KS_DATBUF
        DB      'KS_STAMPV',0
        DW      KS_STAMPV
        DB      'KS_ARGP',0
        DW      KS_ARGP
        DB      'KS_RCLOSE',0
        DW      KS_RCLOSE
        DB      'KS_LINE',0
        DW      KS_LINE
        DB      0

; ==== the output: OUTC (D -> the .ASM; RD RF RE.0 used), PSOUT (RB -> text), POUTI (the text after the call),
;      PDEC (RC in decimal; RB-RF), PHEX4 (RC in hex), PADTO (D: spaces to that column; RC.0)
OUTC:   PLO     RE
        LOAD    RD, COL
        GLO     RE
        XRI     0AH
        BNZ     OC0
        STR     RD              ; (0)
        LOAD    RD, NLINES + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        BR      OC1
OC0:    LDN     RD
        ADI     1
        STR     RD
OC1:    LOAD    RD, OUTN
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        GLO     RE
        STR     RF
        INC     RF
        GLO     RF
        STR     RD
        DEC     RD
        GHI     RF
        STR     RD
        XRI     HIGH(OUTB + 512)
        BZ      OC2
        SEP     R5
OC2:    GLO     R7              ; a sector full: out (R7-RC kept)
        STXD
        GHI     R7
        STXD
        GLO     R8
        STXD
        GHI     R8
        STXD
        GLO     R9
        STXD
        GHI     R9
        STXD
        GLO     RA
        STXD
        GHI     RA
        STXD
        GLO     RB
        STXD
        GHI     RB
        STXD
        GLO     RC
        STXD
        GHI     RC
        STXD
        SEP     R4
        DW      WRBLK
        LBDF    WFULL
        LOAD    RD, NSEC + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LOAD    RD, OUTN
        LDI     HIGH(OUTB)
        STR     RD
        INC     RD
        LDI     LOW(OUTB)
        STR     RD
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
        PHI     RA
        LDXA
        PLO     RA
        LDXA
        PHI     R9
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
        SEP     R5
PSOUT:  LDA     RB
        BZ      PSO9
        SEP     R4
        DW      OUTC
        BR      PSOUT
PSO9:   SEP     R5
POUTI:  LDA     R6
        BZ      PSO9
        SEP     R4
        DW      OUTC
        BR      POUTI
PDEC:   LOAD    RF, DBUF
        LOAD    RB, PTEN
PD1:    LDA     RB              ; the power -> RD (0: the end)
        PHI     RD
        LDA     RB
        PLO     RD
        GHI     RD
        BNZ     PD2
        GLO     RD
        BZ      PD8
PD2:    LDI     '0'
        STR     RF
PD3:    GLO     RD              ; RC - the power: no borrow -> the digit one more
        STR     R2
        GLO     RC
        SM
        PLO     RE
        GHI     RD
        STR     R2
        GHI     RC
        SMB
        BNF     PD4
        PHI     RC
        GLO     RE
        PLO     RC
        LDN     RF
        ADI     1
        STR     RF
        BR      PD3
PD4:    LDN     RF              ; a 0 before any other digit: left out (not the last)
        XRI     '0'
        BNZ     PD5
        GLO     RF
        XRI     LOW(DBUF)
        BNZ     PD5
        GLO     RD
        XRI     1
        BNZ     PD1
PD5:    INC     RF
        BR      PD1
PD8:    STR     RF              ; (0)
        LOAD    RB, DBUF
        BR      PSOUT
PTEN:   DW      10000, 1000, 100, 10, 1, 0
PHEX4:  GHI     RC
        SEP     R4
        DW      PHEX2
        GLO     RC
PHEX2:  STXD
        SHR
        SHR
        SHR
        SHR
        SEP     R4
        DW      PHEX1
        IRX
        LDX
PHEX1:  ANI     0FH
        ADI     LOW(HEXT)
        PLO     RB
        LDI     HIGH(HEXT)
        ADCI    0
        PHI     RB
        LDN     RB
        LBR     OUTC
HEXT:   DB      '0123456789ABCDEF'
PADTO:  PLO     RC
PA1:    LOAD    RD, COL
        LDN     RD
        STR     R2
        GLO     RC
        SM
        LBZ      PA9
        LBNF     PA9
        LDI     ' '
        SEP     R4
        DW      OUTC
        LBR      PA1
PA9:    SEP     R5

; ==== EM: the lines for the codes after the call (see the top)
EM:     LDA     R6
        BZ     EM9
        PLO     RE
        SMI     EOPV
        BDF    EMC
        GLO     RE
EMO:    PLO     RE              ; an op
        ANI     20H
        BNZ    EMO2
        LDA     R6              ; its operand's code
        PLO     RB
        LOAD    RD, EARG
        GLO     RB
        STR     RD
        XRI     A_N
        BNZ    EMO1
        LDA     R6              ; a number after it
        PLO     RB
        LOAD    RD, EARGN
        GLO     RB
        STR     RD
        BR      EMO2
EMO1:   GLO     RB
        XRI     A_T
        BNZ     EMO2
        LOAD    RD, EARGP       ; a text after it
        GHI     R6
        STR     RD
        INC     RD
        GLO     R6
        STR     RD
EMO1A:  LDA     R6
        BNZ     EMO1A
EMO2:   GLO     RE
        SEP     R4
        DW      OPLINE
        BR     EM
EMC:    BNZ     EMC1            ; 3C 3D: the op in OPV, OPV2
        LOAD    RD, OPV
        LDN     RD
        BR     EMO
EMC1:   SMI     1
        BNZ     EMC2
        LOAD    RD, OPV2
        LDN     RD
        BR     EMO
EMC2:   SMI     1               ; 3E 3F: a label line
        BNZ     EMC3
        LOAD    RD, LBL1
        BR      EMC4
EMC3:   LOAD    RD, LBL2
EMC4:   LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      PLABN
        BR     EM
EM9:    SEP     R5
; OPLINE: D = an op: "        NAME" (padded, then its operand: EARG ...), a new line (OPTAB: 1-27, 21H- at 28)
OPLINE: PLO     RE
        LOAD    RD, EOPC
        GLO     RE
        STR     RD
        SEP     R4
        DW      POUTI
        DB      '        ',0
        LOAD    RD, EOPC        ; its name: OPTAB + 5 x (1-27, or 21H-31H less 5)
        LDN     RD
        PLO     RE
        ANI     20H
        BZ      OL1
        GLO     RE
        SMI     5
        PLO     RE
OL1:    GLO     RE
        SHL
        SHL
        STR     R2
        GLO     RE
        ADD
        ADI     LOW(OPTAB)
        PLO     RB
        LDI     HIGH(OPTAB)
        ADCI    0
        PHI     RB
        SEP     R4
        DW      PSOUT
        LOAD    RD, EOPC
        LDN     RD
        ANI     20H
        BNZ     OL8
        LDI     15
        SEP     R4
        DW      PADTO
        LDI     ' '
        SEP     R4
        DW      OUTC
        LOAD    RD, EARG
        LDN     RD
        SEP     R4
        DW      PARG
OL8:    LDI     0AH
        LBR     OUTC
OPTAB:  DB      0,0,0,0,0,  'GLO',0,0,  'GHI',0,0,  'PLO',0,0,  'PHI',0,0,  'STR',0,0,  'LDN',0,0,  'LDA',0,0
        DB      'INC',0,0,  'DEC',0,0,  'SEP',0,0,  'SEX',0,0,  'LDI',0,0,  'ADI',0,0,  'ADCI',0, 'SDI',0,0
        DB      'SDBI',0,   'XRI',0,0,  'LBR',0,0,  'DW',0,0,0, 'LBDF',0,   'LBNF',0,   'LBZ',0,0,  'LBNZ',0
        DB      'SMI',0,0,  'SMBI',0,   'ANI',0,0,  'ORI',0,0
        DB      'IRX',0,0,  'LDX',0,0,  'LDXA',0,   'STXD',0,   'OR',0,0,0, 'AND',0,0,  'XOR',0,0,  'ADD',0,0
        DB      'ADC',0,0,  'SM',0,0,0, 'SMB',0,0,  'SHL',0,0,  'SHLC',0,   'SHR',0,0,  'SHRC',0,   'SEQ',0,0
        DB      'REQ',0,0
; PARG: D = an operand's code -> its text
PARG:   PLO     RE
        SMI     A_A
        BDF     PG1
        GLO     RE
PREG:   STXD                    ; D = a register: R2 .. RF
        LDI     'R'
        SEP     R4
        DW      OUTC
        IRX
        LDX
        LBR     PHEX1
PG1:    BNZ     PG2
        LOAD    RD, REGA
        LDN     RD
        BR      PREG
PG2:    SMI     1
        BNZ     PG3
        LOAD    RD, REGB
        LDN     RD
        BR      PREG
PG3:    SMI     1
        BNZ     PG4
        LOAD    RD, K
        LDN     RD
        ADI     6
        BR      PREG
PG4:    SMI     1
        BNZ     PG5
        LOAD    RD, EARGN
        LDN     RD
        PLO     RC
        LDI     0
        PHI     RC
        LBR     PDEC
PG5:    SMI     1
        BNZ     PG6
        LOAD    RD, EARGP
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        LBR     PSOUT
PG6:    SMI     1
        BZ     PDESC
        SMI     1
        BNZ    PG7
        SEP     R4
        DW      POUTI
        DB      'HIGH(',0
        BR      PG7A
PG7:    SMI     1
        BNZ     PG8
        SEP     R4
        DW      POUTI
        DB      'LOW(',0
PG7A:   SEP     R4
        DW      PDESC
        LDI     ')'
        LBR     OUTC
PG8:    SMI     1
        BNZ    PG9
        LOAD    RD, LBL1
        BR      PG8A
PG9:    SMI     1
        BNZ     PG10
        LOAD    RD, LBL2
PG8A:   LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        BR      PLBL
PG10:   LOAD    RD, REGS
        LDN     RD
        LBR     PREG
; PDESC: ARG's text: ARGK 2 a number; 3-7 L S V A B and ARGN (5-7: then _ and the text at ARGP); 8 F_ and
;        the text; 9 the text
PDESC:  LOAD    RD, ARGK
        LDN     RD
        XRI     8
        BZ      PDF
        LDN     RD
        XRI     9
        BZ      PDT
        LDN     RD
        XRI     2
        BZ      PDN
        LDN     RD
        ADI     LOW(PFX - 3)
        PLO     RB
        LDI     HIGH(PFX - 3)
        ADCI    0
        PHI     RB
        LDN     RB
        SEP     R4
        DW      OUTC
        SEP     R4
        DW      PDN
        LOAD    RD, ARGK
        LDN     RD
        SMI     5
        BNF     PDE9
        LDI     '_'
        SEP     R4
        DW      OUTC
PDT:    LOAD    RD, ARGP
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        LBR     PSOUT
PDF:    SEP     R4
        DW      POUTI
        DB      'F_',0
        BR      PDT
PDN:    LOAD    RD, ARGN
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LBR     PDEC
PDE9:   SEP     R5
PFX:    DB      'LSVAB'
; PLABN: "Ln:" and a new line (RC = n).  PLBL: "Ln"
PLABN:  SEP     R4
        DW      PLBL
        SEP     R4
        DW      POUTI
        DB      ':',0AH,0
        SEP     R5
PLBL:   LDI     'L'
        SEP     R4
        DW      OUTC
        LBR     PDEC

; ==== ARG: SETARGE (RA = a name's entry: its label or value), SETARGT (the text after the call), SETARGN (RC a
;      number), SETARGS (RC: Sn)
SETARGE: GLO    RA
        ADI     16
        PLO     RC
        GHI     RA
        ADCI    0
        PHI     RC
        LDA     RC              ; the kind
        PLO     RE
        LOAD    RD, ARGN
        LDA     RC
        STR     RD
        INC     RD
        LDA     RC
        STR     RD
        LOAD    RD, ARGP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        GLO     RE
        XRI     'v'
        LBNZ     SAE2
        LDN     RC              ; a parameter: its label numbered only
        LBZ      SAE1
        LOAD    RD, ARGP
        LDI     HIGH(EMPTY)
        STR     RD
        INC     RD
        LDI     LOW(EMPTY)
        STR     RD
SAE1:   LDI     5
        BR     SETK2
SAE2:   GLO     RE
        XRI     'a'
        BNZ     SAE3
        LDI     6
        BR     SETK2
SAE3:   GLO     RE
        XRI     'b'
        BNZ     SAE4
        LDI     7
        BR     SETK2
SAE4:   GLO     RE
        XRI     'f'
        BNZ     SAE5
        LDI     8
        BR     SETK2
SAE5:   LDI     2
SETK2:  PLO     RE
        LOAD    RD, ARGK
        GLO     RE
        STR     RD
        SEP     R5
SETARGT: LOAD   RD, ARGP
        GHI     R6
        STR     RD
        INC     RD
        GLO     R6
        STR     RD
STT1:   LDA     R6
        BNZ     STT1
        LDI     9
        BR     SETK2
SETARGN: LDI    2
SETAN:  PLO     RE
        LOAD    RD, ARGN
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        GLO     RE
        BR     SETK2
SETARGS: LDI    4
        BR      SETAN
; SETARGV: ARG = Vn_ (RC = n: a parameter's label)
SETARGV: LOAD   RD, ARGP
        LDI     HIGH(EMPTY)
        STR     RD
        INC     RD
        LDI     LOW(EMPTY)
        STR     RD
        LDI     5
        BR      SETAN
; CALLT: "SEP R4 / DW name" for the name after the call.  CALLA: for ARG
CALLT:  LOAD    RD, ARGP
        GHI     R6
        STR     RD
        INC     RD
        GLO     R6
        STR     RD
CT1:    LDA     R6
        BNZ     CT1
        LOAD    RD, ARGK
        LDI     9
        STR     RD
CALLA:  SEP     R4
        DW      EM
        DB      SEP_,4,DW_,A_ARG,0
        SEP     R5
; USE: USED |= the word after the call
USES:   LOAD    RD, USED
        LDA     R6
        STR     R2
        LDN     RD
        OR
        STR     RD
        INC     RD
        LDA     R6
        STR     R2
        LDN     RD
        OR
        STR     RD
        SEP     R5
; PEEK: D = the byte n (after the call) up the stack, as the caller sees it (1 = the last pushed). PEEKW: RC = the
;       word whose low byte is there (pushed high, then low)
PEEK:   LDA     R6
        SEP     R4
        DW      PKADR
        LDN     RD
        SEP     R5
PEEKW:  LDA     R6
        SEP     R4
        DW      PKADR
        LDA     RD
        PLO     RC
        LDN     RD
        PHI     RC
        SEP     R5
PKADR:  ADI     4               ; D = n -> RD = its place (here R2 is the caller's less 4: two calls deep)
        STR     R2
        GLO     R2
        ADD
        PLO     RD
        GHI     R2
        ADCI    0
        PHI     RD
        SEP     R5

; ==== labels and registers
; NEWL: RC = a new label's number
NEWL:   LOAD    RD, NL + 1
        LDN     RD
        ADI     1
        STR     RD
        PLO     RC
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        PHI     RC
        SEP     R5
; NEWLAB: a new label, placed here -> RC
NEWLAB: SEP     R4
        DW      NEWL
        GHI     RC
        STXD
        GLO     RC
        STXD
        SEP     R4
        DW      PLABN
        IRX
        LDXA
        PLO     RC
        LDX
        PHI     RC
        SEP     R5
; SETL1 / SETL2: LBL1 / LBL2 = RC
SETL1:  LOAD    RD, LBL1
        BR      SL0
SETL2:  LOAD    RD, LBL2
SL0:    GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R5
; LBRC: "LBR Ln" (RC = n)
LBRC:   SEP     R4
        DW      SETL1
        SEP     R4
        DW      EM
        DB      LBR_,A_L1,0
        SEP     R5
; SETRA / SETRB / SETRS: REGA / REGB / REGS = D.  SETRAK: REGA = T(K)
SETRAK: LOAD    RD, K
        LDN     RD
        ADI     6
SETRA:  PLO     RE
        LOAD    RD, REGA
        BR      SR0
SETRB:  PLO     RE
        LOAD    RD, REGB
        BR      SR0
SETRS:  PLO     RE
        LOAD    RD, REGS
SR0:    GLO     RE
        STR     RD
        SEP     R5
; PUSH: K one more (6 at most)
PUSH:   LOAD    RD, K
        LDN     RD
        XRI     NTEMP
        BNZ     PU1
        SEP     R4
        DW      ERRM
        DB      17               ; the expression is too deep
PU1:    LDN     RD
        ADI     1
        STR     RD
        SEP     R4
        DW      SGNK
        LDI     0
        STR     RD
        SEP     R5
; SGNK: RD = SGNS + K, D = its byte (1: T(K) holds an int)
SGNK:   LOAD    RD, K
        LDN     RD
        ADI     LOW(SGNS)
        PLO     RD
        LDI     HIGH(SGNS)
        PHI     RD
        LDN     RD
        SEP     R5
; SETSG: T(K)'s sign = the entry RA's (its byte 23)
SETSG:  SEP     R4
        DW      ENTB
        DB      23
        STXD                    ; (a call uses RE.0: kept on the stack)
        SEP     R4
        DW      SGNK
        IRX
        LDX
        STR     RD
        SEP     R5
; SGOR: T(K - 1)'s sign |= T(K)'s (a binary operator: an int either side makes it an int)
SGOR:   SEP     R4
        DW      SGNK
        DEC     RD
        SEX     RD
        OR
        STR     RD
        SEX     R2
        SEP     R5
; FLIPN: ARGN's top bit the other way (a signed comparison with a number)
FLIPN:  LOAD    RD, ARGN
        LDN     RD
        XRI     80H
        STR     RD
        SEP     R5
DECK:   LOAD    RD, K
        LDN     RD
        SMI     1
        STR     RD
        SEP     R5
GETK:   LOAD    RD, K
        LDN     RD
        SEP     R5
; DECKNW: K one less if the value is not wanted (BWANT 0)
DECKNW: LOAD    RD, BWANT
        LDN     RD
        BZ      DECK
        SEP     R5
; PUSHRD: a new register = RD (a routine's value).  PUSHRD0: = RD.0
PUSHRD: SEP     R4
        DW      PUSH
        SEP     R4
        DW      EM
        DB      GHI_,13,PHI_,A_R,GLO_,13,PLO_,A_R,0
        SEP     R5
PUSHRD0: SEP    R4
        DW      PUSH
        SEP     R4
        DW      EM
        DB      GLO_,13,PLO_,A_R,LDI_,A_N,0,PHI_,A_R,0
        SEP     R5
; LDIR: T(K) = ARG (LDI HIGH / PHI / LDI LOW / PLO).  LDIRF: RF = ARG
LDIR:   SEP     R4
        DW      EM
        DB      LDI_,A_HI,PHI_,A_R,LDI_,A_LO,PLO_,A_R,0
        SEP     R5
LDIRF:  SEP     R4
        DW      EM
        DB      LDI_,A_HI,PHI_,15,LDI_,A_LO,PLO_,15,0
        SEP     R5
; LDV: REGA = the variable ARG.  STV: the variable ARG = REGA
LDV:    SEP     R4
        DW      LDIRF
        SEP     R4
        DW      EM
        DB      LDA_,15,PHI_,A_A,LDN_,15,PLO_,A_A,0
        SEP     R5
STV:    SEP     R4
        DW      LDIRF
        SEP     R4
        DW      EM
        DB      GHI_,A_A,STR_,15,INC_,15,GLO_,A_A,STR_,15,0
        SEP     R5
; SAVEREGS: D = n: R7 .. R(6 + n) onto the stack.  RESTREGS: back (n = D)
SAVEREGS: PLO   R9
        LDI     1
        PHI     R9
SV1:    GHI     R9
        STR     R2
        GLO     R9
        SM
        BNF     SV9
        GHI     R9
        ADI     6
        SEP     R4
        DW      SETRS
        SEP     R4
        DW      EM
        DB      GLO_,A_S,STXD_,GHI_,A_S,STXD_,0
        GHI     R9
        ADI     1
        PHI     R9
        BR      SV1
SV9:    SEP     R5
RESTREGS: LBZ   RS9
        PLO     R9
        SEP     R4
        DW      EM
        DB      IRX_,0
RS1:    GLO     R9
        ADI     6
        SEP     R4
        DW      SETRS
        SEP     R4
        DW      EM
        DB      LDXA_,PHI_,A_S,0
        GLO     R9
        XRI     1
        BZ     RS2
        SEP     R4
        DW      EM
        DB      LDXA_,0
        BR     RS3
RS2:    SEP     R4
        DW      EM
        DB      LDX_,0
RS3:    SEP     R4
        DW      EM
        DB      PLO_,A_S,0
        DEC     R9
        GLO     R9
        BNZ    RS1
RS9:    SEP     R5
; SAVEK / RESTK: SAVEREGS / RESTREGS of K
SAVEK:  SEP     R4
        DW      GETK
        LBR     SAVEREGS
RESTK:  SEP     R4
        DW      GETK
        LBR     RESTREGS

; ==== the flag (FLAG: 0 none, else the jump taken when it is true: LBDF_ LBNF_ LBZ_ LBNZ_)
; VALUE: the flag's answer a number in T(K): 1 true, 0 false
VALUE:  LOAD    RD, FLAG
        LDN     RD
        BZ      VA9
        PLO     R7
        LDI     0
        STR     RD
        LOAD    RD, OPV
        GLO     R7
        STR     RD
        SEP     R4
        DW      NEWL
        SEP     R4
        DW      SETL1
        SEP     R4
        DW      NEWL
        SEP     R4
        DW      SETL2
        SEP     R4
        DW      EM
        DB      EOPV,A_L1,LDI_,A_N,0,LBR_,A_L2,EL1,LDI_,A_N,1,EL2,PLO_,A_R,LDI_,A_N,0,PHI_,A_R,0
VA9:    SEP     R5
; TEST: T(K) (or the flag) -> D = a jump taken when it is true; T(K) freed
TEST:   LOAD    RD, FLAG
        LDN     RD
        PLO     R7
        LDI     0
        STR     RD
        GLO     R7
        BNZ     TE2
        SEP     R4
        DW      EM
        DB      GLO_,A_R,STR_,2,GHI_,A_R,OR_,0
        LDI     LBNZ_
        PLO     R7
TE2:    SEP     R4
        DW      DECK
        GLO     R7
        SEP     R5
; JUMPT / JUMPF: D = the jump of a TEST: to label RC when it is true / false
JUMPF:  XRI     1
JUMPT:  PLO     R7
        SEP     R4
        DW      SETL1
        LOAD    RD, OPV
        GLO     R7
        STR     RD
        SEP     R4
        DW      EM
        DB      EOPV,A_L1,0
        SEP     R5
; JUMPW: D = the jump of a TEST, R8.0 = 1 when true (else false), RC the label
JUMPW:  PLO     R7
        GLO     R8
        BZ      JW1
        GLO     R7
        BR      JUMPT
JW1:    GLO     R7
        BR      JUMPF
; TOJUMP: a jump if the condition is false -> RC = its label (placed later)
TOJUMP: SEP     R4
        DW      TEST
        PLO     R8
        SEP     R4
        DW      NEWL
        GHI     RC
        PHI     R9
        GLO     RC
        PLO     R9
        GLO     R8
        SEP     R4
        DW      JUMPF
        GHI     R9
        PHI     RC
        GLO     R9
        PLO     RC
        SEP     R5

; ==== the strings, first values and variables: kept till the end
; DPUT / BPUT: D -> the next byte of the data / the variables (RD RF RE used)
DPUT:   PLO     RE
        LOAD    RD, DATP
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        GLO     RE
        STR     RF
        INC     RF
        GLO     RF
        STR     RD
        DEC     RD
        GHI     RF
        STR     RD
        XRI     HIGH(DATE)
        BZ      DPF
        SEP     R5
DPF:    SEP     R4
        DW      ERRM
        DB      18               ; too much text and first values (1 KB)
BPUT:   PLO     RE
        LOAD    RD, BSSP
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        GLO     RE
        STR     RF
        INC     RF
        GLO     RF
        STR     RD
        DEC     RD
        GHI     RF
        STR     RD
        XRI     HIGH(BSSE)
        BZ      BPF
        SEP     R5
BPF:    SEP     R4
        DW      ERRM
        DB      19               ; too many variables (512 bytes of their names)
; NEWN: NSTR one more -> RC
NEWN:   LOAD    RD, NSTR + 1
        LDN     RD
        ADI     1
        STR     RD
        PLO     RC
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        PHI     RC
        SEP     R5
; BREC: a variable's place: D its kind (5 V, 6 A, 7 B), RB -> its name, R9 its bytes -> RC = its number
BREC:   PLO     R8
        SEP     R4
        DW      NEWN
        GLO     R8
        SEP     R4
        DW      BPUT
        GHI     RC
        SEP     R4
        DW      BPUT
        GLO     RC
        SEP     R4
        DW      BPUT
BR1:    LDA     RB
        PLO     R8
        SEP     R4
        DW      BPUT
        GLO     R8
        BNZ    BR1
        GHI     R9
        SEP     R4
        DW      BPUT
        GLO     R9
        LBR     BPUT
; VAR: a u16 variable: RB -> its name (EMPTY: a parameter), R9.0 = 1 with RC its first value (else 0) -> RC = n
VAR:    GLO     R9
        BNZ     VR1
        LDI     0
        PHI     R9
        LDI     2
        PLO     R9
        LDI     5
        BR     BREC
VR1:    GHI     RC              ; (the value)
        PHI     R9
        GLO     RC
        PLO     R9
        SEP     R4
        DW      NEWN
        LDI     5
        SEP     R4
        DW      DPUT
        GHI     RC
        SEP     R4
        DW      DPUT
        GLO     RC
        SEP     R4
        DW      DPUT
VR2:    LDA     RB
        PLO     R8
        SEP     R4
        DW      DPUT
        GLO     R8
        BNZ     VR2
        GHI     R9
        SEP     R4
        DW      DPUT
        GLO     R9
        LBR     DPUT
; STRING: the string token (SBUF, SLEN) -> ARG = its label (Sn)
STRING: SEP     R4
        DW      NEWN
        SEP     R4
        DW      SETARGS
        LDI     4
        SEP     R4
        DW      DPUT
        GHI     RC
        SEP     R4
        DW      DPUT
        GLO     RC
        SEP     R4
        DW      DPUT
        LDI     0
        SEP     R4
        DW      DPUT
        LOAD    RB, SLEN
        LDN     RB
        PLO     R8
        SEP     R4
        DW      DPUT
        LOAD    RB, SBUF
STR1:   GLO     R8
        BZ      STR9
        LDA     RB
        SEP     R4
        DW      DPUT
        DEC     R8
        BR      STR1
STR9:   SEP     R5
; RECHD: RA -> a record: ARG = its label (kind, n, the name at RA), RA past the name; out "label:" padded to 7
RECHD:  LOAD    RD, ARGK
        LDA     RA
        STR     RD
        LOAD    RD, ARGN
        LDA     RA
        STR     RD
        INC     RD
        LDA     RA
        STR     RD
        LOAD    RD, ARGP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
RH1:    LDA     RA
        BNZ     RH1
        SEP     R4
        DW      PDESC
        LDI     ':'
        SEP     R4
        DW      OUTC
        LDI     7
        LBR     PADTO
; DATAOUT: the strings (DB, 16 to a line) and first values (DW)
DATAOUT: LOAD   RA, DATS
DO1:    LOAD    RD, DATP        ; RA < DATP?
        LDA     RD
        STR     R2
        GHI     RA
        XOR
        BNZ     DO2
        LDN     RD
        STR     R2
        GLO     RA
        XOR
        LBZ     DO9
DO2:    LDN     RA              ; (its kind)
        PLO     R7
        SEP     R4
        DW      RECHD
        GLO     R7
        XRI     4
        BZ      DO3
        SEP     R4
        DW      POUTI
        DB      ' DW      ',0
        LDA     RA
        PHI     RC
        LDA     RA
        PLO     RC
        SEP     R4
        DW      PDEC
        LBR     DO8
DO3:    SEP     R4
        DW      POUTI
        DB      ' DB      ',0
        LDA     RA              ; R7.0 the length, R8.0 the byte's number
        PLO     R7
        LDI     0
        PLO     R8
DO4:    GLO     R8
        BZ     DO6
        ANI     0FH
        BNZ    DO5
        SEP     R4
        DW      POUTI
        DB      0AH,'        DB      ',0
        BR      DO6
DO5:    LDI     ','
        SEP     R4
        DW      OUTC
DO6:    GLO     R8              ; the byte, or the 0 after them
        STR     R2
        GLO     R7
        SM
        BZ      DO7
        LDA     RA
        LSKP
DO7:    LDI     0
        PLO     RC
        LDI     0
        PHI     RC
        SEP     R4
        DW      PDEC
        GLO     R8
        STR     R2
        GLO     R7
        XOR
        BZ      DO8
        INC     R8
        BR     DO4
DO8:    LDI     0AH
        SEP     R4
        DW      OUTC
        LBR     DO1
DO9:    SEP     R5
; BSSOUT: "_BSS:", the variables (DS), FILE's, "_BEND:", "END"
BSSOUT: SEP     R4
        DW      POUTI
        DB      '_BSS:',0AH,0
        LOAD    RA, BSSS
BO1:    LOAD    RD, BSSP
        LDA     RD
        STR     R2
        GHI     RA
        XOR
        BNZ     BO2
        LDN     RD
        STR     R2
        GLO     RA
        XOR
        BZ      BO9
BO2:    SEP     R4
        DW      RECHD
        SEP     R4
        DW      POUTI
        DB      ' DS      ',0
        LDA     RA
        PHI     RC
        LDA     RA
        PLO     RC
        SEP     R4
        DW      PDEC
        LDI     0AH
        SEP     R4
        DW      OUTC
        BR      BO1
BO9:    LOAD    RD, USED
        LDN     RD
        ANI     HIGH(U_FILE)
        BZ      BO10
        SEP     R4
        DW      POUTI
        DB      '_FCNT:  DS      2',0AH,'_FPTR:  DS      2',0AH,'_FEOF:  DS      1',0AH,'_FN11:  DS      11',0AH,0
BO10:   SEP     R4
        DW      POUTI
        DB      '_BEND:',0AH,'        END',0AH,0
        SEP     R5

; ==== expressions (tsn's expr / logic / unary / primary): each leaves one more register in use, or the flag.
;      What a routine needs after calling itself is on the R2 stack (PEEK).
; EXPR: D = the level (0 || .. 9 * / %, 10 unary)
EXPR:   PLO     RE
        XRI     10
        LBZ     UNARY
        GLO     RE
        SMI     2
        LBNF    LOGIC
        GLO     RE
        STXD                    ; [level]
        ADI     1
        SEP     R4
        DW      EXPR
EX1:    SEP     R4
        DW      PEEK
        DB      1
        PLO     R7
        LOAD    RD, TKIND
        LDN     RD
        XRI     TOP
        BNZ    EX9
        LOAD    RD, TOPC
        LDN     RD
        PLO     R8
        SEP     R4
        DW      INPREC
        BDF    EX9
        GLO     R8
        STXD                    ; [level][op]
        SEP     R4
        DW      NEXT
        SEP     R4
        DW      VALUE
        SEP     R4
        DW      PEEK
        DB      1
        XRI     O_SHL
        BZ      EXSH
        XRI     1               ; (O_SHR)
        BZ      EXSH
        SEP     R4              ; a number or constant after it: the immediate ops
        DW      IMMED
        BDF     EX2
        SEP     R4
        DW      SETARGN
        SEP     R4
        DW      SETRAK
        IRX
        LDX
        SEP     R4
        DW      BINIMM
        BR     EX1
EX2:    SEP     R4
        DW      PEEK
        DB      2
        ADI     1
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      VALUE
        SEP     R4              ; b = T(K), a = T(K - 1), K one less
        DW      GETK
        ADI     6
        SEP     R4
        DW      SETRB
        SEP     R4
        DW      GETK
        ADI     5
        SEP     R4
        DW      SETRA
        SEP     R4
        DW      SGOR
        SEP     R4
        DW      DECK
        IRX
        LDX
        SEP     R4
        DW      BINOP
        BR     EX1
EX9:    IRX
        SEP     R5
EXSH:   SEP     R4              ; << n, >> n: n a constant (15 at most)
        DW      CEXPR
        GHI     RC
        BNZ     EXSB
        GLO     RC
        SMI     16
        BNF     EXS1
EXSB:   SEP     R4
        DW      ERRM
        DB      20               ; a shift over 15
EXS1:   GLO     RC
        PLO     R9
        SEP     R4
        DW      SETRAK
        IRX
        LDX
        XRI     O_SHL
        BNZ     EXS3
EXS2:   GLO     R9
        BZ     EX1
        SEP     R4
        DW      EM
        DB      GLO_,A_A,SHL_,PLO_,A_A,GHI_,A_A,SHLC_,PHI_,A_A,0
        DEC     R9
        BR      EXS2
EXS3:   SEP     R4
        DW      SGNK
        BNZ     EXS4
EXS3A:  GLO     R9
        BZ     EX1
        SEP     R4
        DW      EM
        DB      GHI_,A_A,SHR_,PHI_,A_A,GLO_,A_A,SHRC_,PLO_,A_A,0
        DEC     R9
        BR      EXS3A
EXS4:   GLO     R9              ; an int: its sign kept
        BZ     EX1
        SEP     R4
        DW      EM
        DB      GHI_,A_A,SHL_,GHI_,A_A,SHRC_,PHI_,A_A,GLO_,A_A,SHRC_,PLO_,A_A,0
        DEC     R9
        BR      EXS4
; IMMED: (from EXPR: its op 3 up, its level 4) the right side a number or a constant, no tighter operator after
;        it -> DF = 0, RC its value; else DF = 1 (a number taken: PEND, for PRIMARY)
IMMED:  SEP     R4
        DW      PEEK
        DB      4
        XRI     9               ; (* / %: not these)
        LBZ     NO
        LOAD    RD, TKIND
        LDN     RD
        XRI     TNUM
        LBNZ     IM1
        LOAD    RD, TVAL
        LBR     IM2
IM1:    LDN     RD
        XRI     TID
        LBNZ    NO
        SEP     R4
        DW      TBNAME
        SEP     R4
        DW      FIND
        LBDF    NO
        SEP     R4
        DW      ENTKIND
        XRI     'c'
        LBNZ    NO
        GLO     RA
        ADI     17
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
IM2:    LDA     RD              ; PENDV = its value; past it
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, PENDV
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R4
        DW      NEXT
        LOAD    RD, TKIND       ; an operator of a tighter level next? (levels + 1 .. 9)
        LDN     RD
        XRI     TOP
        BNZ     IM5
        LOAD    RD, TOPC
        LDN     RD
        PLO     R8
        SEP     R4
        DW      PEEK
        DB      4
        PLO     R7
IM3:    INC     R7
        GLO     R7
        XRI     10
        BZ      IM5
        SEP     R4
        DW      INPREC
        BDF     IM3
        LOAD    RD, PNDF        ; yes: the number for PRIMARY
        LDI     1
        STR     RD
        LBR     NO
IM5:    LOAD    RD, PENDV
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LBR     YES
; BINIMM: D = an operator, REGA = a, ARG = v (a number): a = a (op) v, or the flag - by the immediate ops
BINIMM: PLO     R7
        XRI     '+'
        BNZ     BM1
        LDI     ADI_
        PLO     R8
        LDI     ADCI_
        LBR     BMTWO
BM1:    GLO     R7
        XRI     '-'
        BNZ     BM2
        LDI     SMI_
        PLO     R8
        LDI     SMBI_
        LBR     BMTWO
BM2:    GLO     R7
        XRI     '&'
        BNZ     BM3
        LDI     ANI_
        LBR     BMTWO1
BM3:    GLO     R7
        XRI     '|'
        BNZ     BM4
        LDI     ORI_
        LBR     BMTWO1
BM4:    GLO     R7
        XRI     '^'
        BNZ     BM5
        LDI     XRI_
        LBR     BMTWO1
BM5:    GLO     R7
        XRI     O_EQ
        BZ      BM6
        GLO     R7
        XRI     O_NE
        BNZ     BM7
BM6:    SEP     R4
        DW      EM
        DB      GLO_,A_A,XRI_,A_LO,PLO_,14,GHI_,A_A,XRI_,A_HI,STR_,2,GLO_,14,OR_,0
        GLO     R7
        XRI     O_EQ
        LBNZ    BN9A
        LDI     LBZ_
        LBR     SETFL
BM7:    GLO     R7              ; < >= : a - v;  > <= : v - a
        XRI     '<'
        BZ      BM8
        GLO     R7
        XRI     O_GE
        LBNZ     BM9
BM8:    SEP     R4
        DW      SGNK
        BNZ     BM8S
        SEP     R4
        DW      EM
        DB      GLO_,A_A,SMI_,A_LO,GHI_,A_A,SMBI_,A_HI,0
        LBR     BN13
BM8S:   SEP     R4              ; an int: the tops of the high bytes flipped (v's in the number)
        DW      FLIPN
        SEP     R4
        DW      EM
        DB      GLO_,A_A,SMI_,A_LO,GHI_,A_A,XRI_,A_T,'80H',0,SMBI_,A_HI,0
        LBR     BN13
BM9:    SEP     R4
        DW      SGNK
        BNZ    BM9S
        SEP     R4
        DW      EM
        DB      GLO_,A_A,SDI_,A_LO,GHI_,A_A,SDBI_,A_HI,0
        LBR     BN13
BM9S:   SEP     R4
        DW      FLIPN
        SEP     R4
        DW      EM
        DB      GLO_,A_A,SDI_,A_LO,GHI_,A_A,XRI_,A_T,'80H',0,SDBI_,A_HI,0
        LBR     BN13
BMTWO1: PLO     R8
BMTWO:  PLO     RE              ; R8.0 the low byte's op, D the high's
        LOAD    RD, OPV2
        GLO     RE
        STR     RD
        LOAD    RD, OPV
        GLO     R8
        STR     RD
        SEP     R4
        DW      EM
        DB      GLO_,A_A,EOPV,A_LO,PLO_,A_A,GHI_,A_A,EOPV2,A_HI,PHI_,A_A,0
        SEP     R5
; INPREC: R7.0 a level (2-9), R8.0 an operator: DF = 0 if it is one of the level's
INPREC: LOAD    RA, PRECT
IP1:    LDA     RA
        STR     R2
        GLO     R7
        XOR
        BNZ     IP1
IP2:    LDA     RA
        PLO     RE
        SMI     10
        LBNF    NO
        GLO     RE
        STR     R2
        GLO     R8
        XOR
        BNZ     IP2
        LBR     YES
PRECT:  DB      2,O_EQ,O_NE,3,'<',O_LE,'>',O_GE,4,'|',5,'^',6,'&',7,O_SHL,O_SHR,8,'+','-',9,'*','/','%',0
; LOGIC: || (level 0) and && (1): a jump to out at each, the answer 1 / 0 in a new register
LOGIC:  GLO     RE
        STXD                    ; [level]
        ADI     1
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      PEEK
        DB      1
        SEP     R4
        DW      LOGOP
        SEP     R4
        DW      ISOP
        BNF     LG0
        IRX
        SEP     R5
LG0:    SEP     R4
        DW      NEWL
        GHI     RC
        STXD
        GLO     RC
        STXD                    ; [level][out]
        SEP     R4
        DW      NEWL
        GHI     RC
        STXD
        GLO     RC
        STXD                    ; [level][out][end]
LG1:    SEP     R4
        DW      PEEK
        DB      5
        SEP     R4
        DW      LOGOP
        SEP     R4
        DW      TAKEOP
        BDF     LG2
        SEP     R4
        DW      LGJUMP
        SEP     R4
        DW      PEEK
        DB      5
        ADI     1
        SEP     R4
        DW      EXPR
        BR      LG1
LG2:    SEP     R4              ; the answer: D 0 or 1 (|| 0, && 1; at out the other), left as the flag
        DW      LGJUMP
        SEP     R4
        DW      PUSH
        SEP     R4
        DW      PEEK
        DB      5
        SEP     R4
        DW      LGLDI
        SEP     R4
        DW      PEEKW
        DB      1
        SEP     R4
        DW      LBRC
        SEP     R4
        DW      PEEKW
        DB      3
        SEP     R4
        DW      PLABN
        SEP     R4
        DW      PEEK
        DB      5
        XRI     1
        SEP     R4
        DW      LGLDI
        SEP     R4
        DW      PEEKW
        DB      1
        SEP     R4
        DW      PLABN
        IRX
        IRX
        IRX
        IRX
        IRX
        LDI     LBNZ_
        LBR     SETFL
LGLDI:  PLO     RC              ; "LDI n" (n = D)
        LDI     0
        PHI     RC
        SEP     R4
        DW      SETARGN
        SEP     R4
        DW      EM
        DB      LDI_,A_ARG,0
        SEP     R5
LGJUMP: SEP     R4              ; (from LOGIC: its level 7 up, out 5) a jump to out: when true (||), false (&&)
        DW      TEST
        PLO     R7
        SEP     R4
        DW      PEEK
        DB      7
        XRI     1
        PLO     R8
        SEP     R4
        DW      PEEKW
        DB      5
        GLO     R7
        LBR     JUMPW
LOGOP:  BZ      LO1
        LDI     O_AND
        SEP     R5
LO1:    LDI     O_OR
        SEP     R5
; BINOP: D = an operator: REGA = REGA (op) REGB, or the flag
BINOP:  PLO     R7
        XRI     '+'
        BNZ     BN1
        LDI     ADD_
        PLO     R8
        LDI     ADC_
        LBR     TWO
BN1:    GLO     R7
        XRI     '-'
        BNZ    BN2
        LDI     SM_
        PLO     R8
        LDI     SMB_
        LBR     TWO
BN2:    GLO     R7
        XRI     '&'
        BNZ     BN3
        LDI     AND_
        LBR     TWO1
BN3:    GLO     R7
        XRI     '|'
        BNZ     BN4
        LDI     OR_
        LBR     TWO1
BN4:    GLO     R7
        XRI     '^'
        BNZ     BN5
        LDI     XOR_
        LBR     TWO1
BN5:    GLO     R7
        XRI     '*'
        BNZ     BN6
        SEP     R4
        DW      USES
        DW      U_MUL
        SEP     R4
        DW      SETARGT
        DB      '_MUL',0
        LBR     RUNT
BN6:    GLO     R7
        XRI     '/'
        BNZ     BN7
        SEP     R4
        DW      SGNK
        BNZ     BN6S
        SEP     R4
        DW      USES
        DW      U_DIV
        SEP     R4
        DW      SETARGT
        DB      '_DIV',0
        LBR     RUNT
BN6S:   SEP     R4              ; an int: signed
        DW      USES
        DW      U_INT + U_PRTU + U_DM
        SEP     R4
        DW      SETARGT
        DB      '_SDIV',0
        LBR     RUNT
BN7:    GLO     R7
        XRI     '%'
        BNZ     BN8
        SEP     R4
        DW      SGNK
        BNZ     BN7S
        SEP     R4
        DW      USES
        DW      U_MOD
        SEP     R4
        DW      SETARGT
        DB      '_MOD',0
        LBR     RUNT
BN7S:   SEP     R4
        DW      USES
        DW      U_INT + U_PRTU + U_DM
        SEP     R4
        DW      SETARGT
        DB      '_SMOD',0
        LBR     RUNT
BN8:    GLO     R7
        XRI     O_EQ
        BZ      BN9
        GLO     R7
        XRI     O_NE
        BNZ     BN10
BN9:    SEP     R4
        DW      EM
        DB      GLO_,A_B,STR_,2,GLO_,A_A,XOR_,PLO_,14,GHI_,A_B,STR_,2,GHI_,A_A,XOR_,STR_,2,GLO_,14,OR_,0
        GLO     R7
        XRI     O_EQ
        BNZ     BN9A
        LDI     LBZ_
        LBR     SETFL
BN9A:   LDI     LBNZ_
        LBR     SETFL
BN10:   GLO     R7              ; < >= : a - b;  > <= : b - a (unsigned: DF = 0 when it borrows)
        XRI     '<'
        LBZ      BN11
        GLO     R7
        XRI     O_GE
        BNZ    BN12
BN11:   SEP     R4
        DW      SGNK
        BNZ    BN11S
        SEP     R4
        DW      EM
        DB      GLO_,A_B,STR_,2,GLO_,A_A,SM_,GHI_,A_B,STR_,2,GHI_,A_A,SMB_,0
        BR     BN13
BN11S:  SEP     R4              ; an int: the tops of the high bytes flipped
        DW      EM
        DB      GLO_,A_B,STR_,2,GLO_,A_A,SM_,GHI_,A_B,XRI_,A_T,'80H',0,STR_,2,GHI_,A_A,XRI_,A_T,'80H',0,SMB_,0
        BR      BN13
BN12:   SEP     R4
        DW      SGNK
        BNZ     BN12S
        SEP     R4
        DW      EM
        DB      GLO_,A_A,STR_,2,GLO_,A_B,SM_,GHI_,A_A,STR_,2,GHI_,A_B,SMB_,0
        BR      BN13
BN12S:  SEP     R4
        DW      EM
        DB      GLO_,A_A,STR_,2,GLO_,A_B,SM_,GHI_,A_A,XRI_,A_T,'80H',0,STR_,2,GHI_,A_B,XRI_,A_T,'80H',0,SMB_,0
BN13:   GLO     R7
        XRI     '<'
        BZ      BN14
        GLO     R7
        XRI     '>'
        BZ      BN14
        LDI     LBDF_
        BR      SETFL
BN14:   LDI     LBNF_
SETFL:  PLO     RE
        LOAD    RD, FLAG
        GLO     RE
        STR     RD
        SEP     R5
TWO1:   PLO     R8
TWO:    PLO     RE              ; R8.0 the low byte's op, D the high's
        LOAD    RD, OPV2
        GLO     RE
        STR     RD
        LOAD    RD, OPV
        GLO     R8
        STR     RD
        SEP     R4
        DW      EM
        DB      GLO_,A_B,STR_,2,GLO_,A_A,EOPV,PLO_,A_A,GHI_,A_B,STR_,2,GHI_,A_A,EOPV2,PHI_,A_A,0
        SEP     R5
RUNT:   SEP     R4              ; a = a (op) b by the routine ARG: RF = a, RD = b in, RF out
        DW      GETK
        SMI     1
        SEP     R4
        DW      SAVEREGS
        SEP     R4
        DW      EM
        DB      GHI_,A_A,PHI_,15,GLO_,A_A,PLO_,15,GHI_,A_B,PHI_,13,GLO_,A_B,PLO_,13,0
        SEP     R4
        DW      CALLA
        SEP     R4
        DW      GETK
        SMI     1
        SEP     R4
        DW      RESTREGS
        SEP     R4
        DW      EM
        DB      GHI_,15,PHI_,A_A,GLO_,15,PLO_,A_A,0
        SEP     R5
; UNARY: - ~ ! or a primary
UNARY:  LOAD    RD, PNDF        ; a number already taken (by IMMED): its - is not a unary one
        LDN     RD
        LBNZ    PRIMARY
        LDI     '-'
        SEP     R4
        DW      TAKEOP
        LBDF    UN2
        SEP     R4
        DW      UNARY
        SEP     R4
        DW      VALUE
        SEP     R4
        DW      EM
        DB      GLO_,A_R,SDI_,A_N,0,PLO_,A_R,GHI_,A_R,SDBI_,A_N,0,PHI_,A_R,0
        SEP     R4              ; (- makes an int)
        DW      SGNK
        LDI     1
        STR     RD
        SEP     R5
UN2:    LDI     '~'
        SEP     R4
        DW      TAKEOP
        BDF    UN3
        SEP     R4
        DW      UNARY
        SEP     R4
        DW      VALUE
        SEP     R4
        DW      EM
        DB      GLO_,A_R,XRI_,A_T,'0FFH',0,PLO_,A_R,GHI_,A_R,XRI_,A_T,'0FFH',0,PHI_,A_R,0
        SEP     R5
UN3:    LDI     '!'
        SEP     R4
        DW      TAKEOP
        BDF     PRIMARY
        SEP     R4
        DW      UNARY
        LOAD    RD, FLAG
        LDN     RD
        BZ      UN4
        XRI     1
        STR     RD
        SEP     R5
UN4:    SEP     R4
        DW      EM
        DB      GLO_,A_R,STR_,2,GHI_,A_R,OR_,0
        LDI     LBZ_
        LBR     SETFL
; PRIMARY: ( expr ), a number, a constant, a variable, an element, a call
PRIMARY: LOAD   RD, PNDF        ; a number taken by IMMED or while: it
        LDN     RD
        BZ      PM0
        LDI     0
        STR     RD
        SEP     R4
        DW      PUSH
        LOAD    RD, PENDV
        BR      PM1A
PM0:    LDI     '('
        SEP     R4
        DW      TAKEOP
        BDF     PM1
        LDI     0
        SEP     R4
        DW      EXPR
        LDI     ')'
        LBR     NEEDOP
PM1:    LOAD    RD, TKIND
        LDN     RD
        XRI     TNUM
        BNZ     PM2
        SEP     R4
        DW      PUSH
        LOAD    RD, TVAL
        SEP     R4
        DW      PM1A
        LBR     NEXT
PM1A:   LDA     RD              ; T(K) = the number at RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      SETARGN
        LBR     LDIR
PM2:    LDN     RD
        XRI     TSTR
        BNZ     PM2B
        SEP     R4              ; "text" as a value: its address
        DW      PUSH
        SEP     R4
        DW      STRING
        SEP     R4
        DW      NEXT
        LBR     LDIR
PM2B:   LDN     RD
        XRI     TID
        BZ      PM3
        SEP     R4
        DW      ERRM
        DB      21               ; a value expected
PM3:    SEP     R4
        DW      NAME
        LDI     '('
        SEP     R4
        DW      ISOP
        BDF     PM4
        LDI     1
        LBR     FCALL
PM4:    SEP     R4
        DW      FIND
        BNF     PM5
        SEP     R4
        DW      ERRM
        DB      22               ; % not defined
PM5:    SEP     R4
        DW      ENTKIND
        XRI     'c'
        BNZ     PM6
        SEP     R4
        DW      PUSH
        SEP     R4
        DW      SETARGE
        LBR     LDIR
PM6:    SEP     R4
        DW      ENTKIND
        XRI     'v'
        LBNZ    PM7
        SEP     R4
        DW      PUSH
        SEP     R4
        DW      SETSG
        SEP     R4
        DW      SETARGE
        SEP     R4
        DW      SETRAK
        LBR     LDV
PM7:    SEP     R4
        DW      ENTKIND
        XRI     'a'
        BZ      PM8
        SEP     R4
        DW      ENTKIND
        XRI     'b'
        BZ      PM8
        SEP     R4
        DW      ERRM
        DB      23               ; % is a function: ( expected
PM8:    GHI     RA
        STXD
        GLO     RA
        STXD                    ; [entry]
        LDI     '['
        SEP     R4
        DW      TAKEOP
        BNF     PM8A
        IRX                     ; the name alone: its address (for an extern)
        LDXA
        PLO     RA
        LDX
        PHI     RA
        SEP     R4
        DW      PUSH
        SEP     R4
        DW      SETARGE
        LBR     LDIR
PM8A:   LDI     0
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      VALUE
        LDI     ']'
        SEP     R4
        DW      NEEDOP
        IRX
        LDXA
        PLO     RA
        LDX
        PHI     RA
        SEP     R4
        DW      SETARGE
        SEP     R4
        DW      ENTKIND
        XRI     'a'
        BNZ     PM9
        SEP     R4
        DW      ELEM
        SEP     R4
        DW      EM
        DB      LDA_,15,PHI_,A_R,LDN_,15,PLO_,A_R,0
        LBR     SETSG
PM9:    SEP     R4
        DW      BELEM
        SEP     R4
        DW      EM
        DB      LDN_,15,PLO_,A_R,LDI_,A_N,0,PHI_,A_R,0
        SEP     R5
; ENTKIND: D = the kind of the entry RA.  ENTB: D = its byte n (after the call)
ENTKIND: GLO    RA
        ADI     16
        BR      ENTB1
ENTB:   GLO     RA
        STR     R2
        LDA     R6
        ADD
ENTB1:  PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LDN     RD
        SEP     R5
; ELEM: RF = ARG + 2 x T(K) (an element of a u16 array).  BELEM: RF = ARG + T(K) (of a u8 array)
ELEM:   SEP     R4
        DW      EM
        DB      GLO_,A_R,SHL_,PLO_,14,GHI_,A_R,SHLC_,PHI_,15,GLO_,14,ADI_,A_LO,PLO_,15,GHI_,15,ADCI_,A_HI,PHI_,15,0
        SEP     R5
BELEM:  SEP     R4
        DW      EM
        DB      GLO_,A_R,ADI_,A_LO,PLO_,15,GHI_,A_R,ADCI_,A_HI,PHI_,15,0
        SEP     R5

; ==== calls: FCALL (D = 1 if its value is wanted; NBUF the name, the token its "(")
FCALL:  PLO     RE
        LOAD    RD, BWANT
        GLO     RE
        STR     RD
        LDI     '('
        SEP     R4
        DW      NEEDOP
        LOAD    RD, NKW
        LDN     RD
        SMI     BPRINT
        LBDF    BUILTIN
        SEP     R4
        DW      FIND
        BDF     FC0
        SEP     R4
        DW      ENTKIND
        XRI     'f'
        BZ      FC1
FC0:    SEP     R4
        DW      ERRM
        DB      24               ; no function %() (defined before this?)
FC1:    LOAD    RD, FN
        LDA     RD
        STR     R2
        GHI     RA
        XOR
        BNZ     FC2
        LDN     RD
        STR     R2
        GLO     RA
        XOR
        BNZ     FC2
        SEP     R4
        DW      ERRM
        DB      25               ; %() calls itself: no recursion
FC2:    LOAD    RD, BWANT
        LDN     RD
        LBZ     FC3
        SEP     R4
        DW      ENTB
        DB      20
        BNZ    FC3
        SEP     R4
        DW      ERRM
        DB      26               ; %() gives no value
FC3:    LOAD    RD, BWANT       ; [want][entry][k0][j]: j 1, k0 2, the entry 3-4, want 5
        LDN     RD
        STXD
        GHI     RA
        STXD
        GLO     RA
        STXD
        SEP     R4
        DW      GETK
        STXD
        LDI     0
        STXD
FC4:    SEP     R4              ; j = its parameters? done
        DW      PEEKW
        DB      3
        GHI     RC
        PHI     RA
        GLO     RC
        PLO     RA
        SEP     R4
        DW      ENTB
        DB      19
        PLO     R8
        SEP     R4
        DW      PEEK
        DB      1
        STR     R2
        GLO     R8
        XOR
        BZ     FC6
        LDN     R2
        BZ      FC5
        LDI     ','
        SEP     R4
        DW      NEEDOP
FC5:    LDI     0
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      VALUE
        IRX
        LDX
        ADI     1
        STXD
        BR     FC4
FC6:    LDI     ')'
        SEP     R4
        DW      NEEDOP
        SEP     R4              ; an extern: no parameters (its values go in RF RD RC)
        DW      PEEKW
        DB      3
        GHI     RC
        PHI     RA
        GLO     RC
        PLO     RA
        SEP     R4
        DW      ENTB
        DB      21
        XRI     0FFH
        BZ      FC8
        LDI     0               ; the parameters: V(first + j) = T(k0 + 1 + j)
        PLO     R9
FC7:    SEP     R4
        DW      PEEKW
        DB      3
        GHI     RC
        PHI     RA
        GLO     RC
        PLO     RA
        SEP     R4
        DW      ENTB
        DB      19
        STR     R2
        GLO     R9
        XOR
        BZ      FC8
        SEP     R4
        DW      PEEK
        DB      2
        STR     R2
        GLO     R9
        ADD
        ADI     7
        SEP     R4
        DW      SETRA
        SEP     R4
        DW      ENTB
        DB      21
        PHI     RC
        SEP     R4
        DW      ENTB
        DB      22
        STR     R2
        GLO     R9
        ADD
        PLO     RC
        GHI     RC
        ADCI    0
        PHI     RC
        SEP     R4
        DW      SETARGV
        SEP     R4
        DW      STV
        INC     R9
        BR      FC7
FC8:    SEP     R4              ; K = k0; the working registers kept; the call; its value
        DW      PEEK
        DB      2
        PLO     RE
        LOAD    RD, K
        GLO     RE
        STR     RD
        SEP     R4
        DW      SAVEK
        SEP     R4
        DW      PEEKW
        DB      3
        GHI     RC
        PHI     RA
        GLO     RC
        PLO     RA
        SEP     R4
        DW      ENTB
        DB      21
        XRI     0FFH
        BZ      FCX
        SEP     R4
        DW      SETARGE
        LBR     FCY
FCX:    LDI     0               ; an extern: T(k0 + 1 ..) -> RF, RD, RC; ARG its name (its label)
        PLO     R9
FCX1:   SEP     R4
        DW      ENTB
        DB      19
        STR     R2
        GLO     R9
        XOR
        BZ      FCX2
        SEP     R4
        DW      GETK
        STR     R2
        GLO     R9
        ADD
        ADI     7
        SEP     R4
        DW      SETRA
        GLO     R9
        ADI     LOW(XREGS)
        PLO     RD
        LDI     HIGH(XREGS)
        ADCI    0
        PHI     RD
        LDN     RD
        SEP     R4
        DW      SETRB
        SEP     R4
        DW      EM
        DB      GHI_,A_A,PHI_,A_B,GLO_,A_A,PLO_,A_B,0
        INC     R9
        BR      FCX1
FCX2:   LOAD    RD, ARGP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, ARGK
        LDI     9
        STR     RD
FCY:    SEP     R4
        DW      CALLA
        SEP     R4
        DW      RESTK
        SEP     R4
        DW      PEEK
        DB      5
        BZ      FC9
        SEP     R4
        DW      PUSHRD
        SEP     R4
        DW      SETSG
FC9:    IRX
        IRX
        IRX
        IRX
        IRX
        SEP     R5
XREGS:  DB      15,13,12        ; an extern's values: RF, RD, RC
; NOWANT: a builtin with no value, its value wanted: a mistake
NOWANT: LOAD    RD, BWANT
        LDN     RD
        BNZ     NW1
        SEP     R5
NW1:    SEP     R4
        DW      ERRM
        DB      26               ; %() gives no value
; BUILTIN: print printu putc getc halt q ef waitef rtc fopen fgetc fgets key printi args run (NKW; BWANT)
BUILTIN: LOAD   RD, NKW
        LDN     RD
        PLO     R7
        XRI     BPRINT
        BNZ    BI2
        SEP     R4              ; print("text") or print(a u8 array)
        DW      NOWANT
        LOAD    RD, TKIND
        LDN     RD
        XRI     TID
        BNZ     BI1
        SEP     R4
        DW      TBNAME
        SEP     R4
        DW      FIND
        BDF     BI0
        SEP     R4
        DW      ENTKIND
        XRI     'b'
        BZ      BI0A
BI0:    SEP     R4
        DW      ERRM
        DB      27               ; print(name): name must be a u8 array
BI0A:   SEP     R4
        DW      SETARGE
        SEP     R4
        DW      NEXT
        BR      BI1C
BI1:    LDN     RD
        XRI     TSTR
        BZ      BI1B
        SEP     R4
        DW      ERRM
        DB      28               ; print("text") expected
BI1B:   SEP     R4
        DW      STRING
        SEP     R4
        DW      NEXT
BI1C:   LDI     ')'
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      USES
        DW      U_PUTS
        SEP     R4
        DW      SAVEK
        SEP     R4
        DW      LDIRF
        SEP     R4
        DW      CALLT
        DB      '_PUTS',0
        LBR     RESTK
BI2:    GLO     R7
        XRI     BPRINTU
        BZ      BI3
        GLO     R7
        XRI     BPRINTI
        BZ      BI3
        GLO     R7
        XRI     BPUTC
        LBNZ    BI5
BI3:    SEP     R4
        DW      NOWANT
        GLO     R7
        STXD                    ; [n]
        LDI     0
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      VALUE
        LDI     ')'
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      SETRAK
        SEP     R4
        DW      DECK
        SEP     R4
        DW      SAVEK
        IRX
        LDX
        XRI     BPUTC
        LBZ      BI4
        XRI     BPUTC XOR BPRINTI
        BNZ     BI3U
        SEP     R4              ; printi: a signed number
        DW      USES
        DW      U_INT + U_PRTU + U_DM
        SEP     R4
        DW      EM
        DB      GHI_,A_A,PHI_,15,GLO_,A_A,PLO_,15,0
        SEP     R4
        DW      CALLT
        DB      '_PRINTI',0
        LBR     RESTK
BI3U:   SEP     R4
        DW      USES
        DW      U_PRTU
        SEP     R4
        DW      EM
        DB      GHI_,A_A,PHI_,15,GLO_,A_A,PLO_,15,0
        SEP     R4
        DW      CALLT
        DB      '_PRINTU',0
        LBR     RESTK
BI4:    SEP     R4
        DW      USES
        DW      U_PUTC
        SEP     R4
        DW      EM
        DB      GLO_,A_A,0
        SEP     R4
        DW      CALLT
        DB      '_PUTC',0
        LBR     RESTK
BI5:    GLO     R7              ; q ef waitef rtc (17-20): n a constant
        SMI     BQ
        LBNF    BI9
        SMI     4
        LBDF    BI9
        GLO     R7
        XRI     BQ
        BZ      BI5A
        GLO     R7
        XRI     BWAITEF
        BNZ     BI5B
BI5A:   SEP     R4
        DW      NOWANT
BI5B:   GLO     R7
        STXD                    ; [n]
        SEP     R4
        DW      CEXPR
        LOAD    RD, BVAL
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LDI     ')'
        SEP     R4
        DW      NEEDOP
        IRX
        LDX
        PLO     R7
        LOAD    RD, BVAL        ; in its range? (q 0-3, ef 1-4, waitef 1-4, rtc 0-7)
        LDA     RD
        BNZ     BIBAD
        LDN     RD
        PLO     R8
        GLO     R7
        XRI     BQ
        BZ      BI6
        GLO     R7
        XRI     BRTC
        BZ      BI7
        GLO     R8              ; ef, waitef
        BZ      BIBAD
        SMI     5
        BDF     BIBAD
        BR      BIEF
BI6:    GLO     R8
        SMI     4
        BDF     BIBAD
        BR      BIQ
BI7:    GLO     R8
        SMI     8
        BNF     BIRTC
BIBAD:  SEP     R4
        DW      ERRM
        DB      29               ; n out of range: q 0-3, ef 1-4, rtc 0-7
BIRTC:  SEP     R4
        DW      USES
        DW      U_RTC
        SEP     R4
        DW      SAVEK
        SEP     R4
        DW      BVLDI
        SEP     R4
        DW      CALLT
        DB      '_RTC',0
        SEP     R4
        DW      RESTK
        SEP     R4
        DW      PUSHRD
        LBR     DECKNW
BIQ:    GLO     R8
        SMI     2
        BDF     BIQ2
        GLO     R8
        BZ      BIQ1
        SEP     R4
        DW      EM
        DB      SEQ_,0
        SEP     R5
BIQ1:   SEP     R4
        DW      EM
        DB      REQ_,0
        SEP     R5
BIQ2:   SEP     R4
        DW      USES
        DW      U_BLINK
        SEP     R4
        DW      SAVEK
        LOAD    RD, BVAL + 1    ; LDI n - 1
        LDN     RD
        SMI     1
        STR     RD
        SEP     R4
        DW      BVLDI
        SEP     R4
        DW      CALLT
        DB      '_BLINK',0
        LBR     RESTK
BIEF:   SEP     R4
        DW      USES
        DW      U_EF
        SEP     R4
        DW      SAVEK
        SEP     R4
        DW      BVLDI
        GLO     R7
        XRI     BEF
        BZ      BIEF1
        SEP     R4
        DW      CALLT
        DB      '_WAITEF',0
        BR      BIEF2
BIEF1:  SEP     R4
        DW      CALLT
        DB      '_EF',0
BIEF2:  SEP     R4
        DW      EM
        DB      PLO_,13,0
        SEP     R4
        DW      RESTK
        GLO     R7
        XRI     BEF
        BZ      BIEF3
        SEP     R5
BIEF3:  SEP     R4
        DW      PUSHRD0
        LBR     DECKNW
; BVLDI: "LDI n" (n = BVAL)
BVLDI:  LOAD    RD, BVAL
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      SETARGN
        SEP     R4
        DW      EM
        DB      LDI_,A_ARG,0
        SEP     R5
BI9:    GLO     R7
        XRI     BRUN
        BNZ    BI9X
        SEP     R4              ; run("cmd") or run(b): its text as fopen's name, then _RUN (no value)
        DW      NOWANT
        BR     BI9Y
BI9X:   GLO     R7
        XRI     BFOPEN
        BNZ    BI10
BI9Y:   GLO     R7              ; [fopen or run]
        STXD
        LOAD    RD, TKIND       ; fopen("name") or fopen(b): the name in a u8 array
        LDN     RD
        XRI     TSTR
        BZ     BI9A
        LDN     RD
        XRI     TID
        BNZ    BI9E
        SEP     R4
        DW      TBNAME
        SEP     R4
        DW      FIND
        BDF    BI9E
        SEP     R4
        DW      ENTKIND
        XRI     'b'
        BNZ    BI9E
        SEP     R4
        DW      SETARGE
        BR      BI9B
BI9E:   IRX
        LDX
        XRI     BRUN
        BZ     BI9F
        SEP     R4
        DW      ERRM
        DB      30               ; fopen("name") expected
BI9F:   SEP     R4
        DW      ERRM
        DB      53               ; run("cmd") expected
BI9A:   SEP     R4
        DW      STRING
BI9B:   SEP     R4
        DW      NEXT
        LDI     ')'
        SEP     R4
        DW      NEEDOP
        IRX
        LDX
        XRI     BRUN
        BZ     BI9R
        SEP     R4
        DW      USES
        DW      U_FILE
        SEP     R4
        DW      SAVEK
        SEP     R4
        DW      LDIRF
        SEP     R4
        DW      CALLT
        DB      '_FOPEN',0
        SEP     R4
        DW      RESTK
        SEP     R4
        DW      PUSHRD0
        LBR     DECKNW
BI9R:   SEP     R4              ; run: FILE (its kernel check and names) and ARGS (_RUN is in its part)
        DW      USES
        DW      U_FILE+U_ARGS
        SEP     R4
        DW      SAVEK
        SEP     R4
        DW      LDIRF
        SEP     R4
        DW      CALLT
        DB      '_RUN',0
        SEP     R4
        DW      RESTK
        SEP     R5
BI10:   GLO     R7
        XRI     BFGETS
        BZ      BI10F
        GLO     R7
        XRI     BARGS
        LBNZ    BI10X
BI10F:
        LOAD    RD, TKIND       ; fgets(b): a line into the u8 array b -> its length, 65535 at the end
        LDN     RD
        XRI     TID
        BNZ     BFG0
        SEP     R4
        DW      TBNAME
        SEP     R4
        DW      FIND
        BDF     BFG0
        SEP     R4
        DW      ENTKIND
        XRI     'b'
        BZ      BFG1
BFG0:   SEP     R4
        DW      ERRM
        DB      31               ; the name of a u8 array expected
BFG1:   GHI     RA
        STXD
        GLO     RA
        STXD
        SEP     R4
        DW      NEXT
        LDI     ')'
        SEP     R4
        DW      NEEDOP
        IRX
        LDXA
        PLO     RA
        LDX
        PHI     RA
        SEP     R4
        DW      USES
        DW      U_FILE
        SEP     R4
        DW      SAVEK
        SEP     R4
        DW      SETARGE
        SEP     R4
        DW      LDIRF
        SEP     R4              ; RC = its size - 1
        DW      ENTB
        DB      19
        PHI     RC
        SEP     R4
        DW      ENTB
        DB      20
        PLO     RC
        DEC     RC
        SEP     R4
        DW      SETARGN
        SEP     R4
        DW      EM
        DB      LDI_,A_HI,PHI_,12,LDI_,A_LO,PLO_,12,0
        LOAD    RD, NKW         ; fgets or args
        LDN     RD
        XRI     BARGS
        BZ     BFGA
        SEP     R4
        DW      USES
        DW      U_FGETS
        SEP     R4
        DW      CALLT
        DB      '_FGETS',0
        BR      BFGB
BFGA:   SEP     R4
        DW      USES
        DW      U_ARGS
        SEP     R4
        DW      CALLT
        DB      '_ARGS',0
BFGB:
        SEP     R4
        DW      RESTK
        SEP     R4
        DW      PUSHRD
        LBR     DECKNW
BI10X:  GLO     R7              ; getc halt fgetc key: ()
        STXD
        LDI     ')'
        SEP     R4
        DW      NEEDOP
        IRX
        LDX
        PLO     R7
        XRI     BFGETC
        BNZ     BI11
        LOAD    RD, BWANT
        LDN     RD
        BNZ     BI10A
        SEP     R4
        DW      ERRM
        DB      32               ; fgetc() gives a value: use it
BI10A:  SEP     R4
        DW      USES
        DW      U_FILE
        SEP     R4
        DW      SAVEK
        SEP     R4
        DW      CALLT
        DB      '_FGETC',0
        SEP     R4
        DW      RESTK
        LBR     PUSHRD
BI11:   GLO     R7              ; getc() or key(): GETC's part, _GETC or _KEY
        XRI     BGETC
        BZ     BI11G
        GLO     R7
        XRI     BKEY
        BNZ     BI12
BI11G:  GLO     R7
        STXD
        SEP     R4
        DW      USES
        DW      U_GETC
        SEP     R4
        DW      SAVEK
        IRX
        LDX
        XRI     BKEY
        BZ      BI11K
        SEP     R4
        DW      CALLT
        DB      '_GETC',0
        BR      BI11R
BI11K:  SEP     R4
        DW      CALLT
        DB      '_KEY',0
BI11R:  SEP     R4
        DW      RESTK
        SEP     R4
        DW      PUSHRD0
        LBR     DECKNW
BI12:   SEP     R4              ; halt()
        DW      NOWANT
        SEP     R4
        DW      CALLT
        DB      'K_MAIN',0
        SEP     R5

; ==== statements (tsn's stmt / simple)
SETK0:  LOAD    RD, K           ; K = 0, no flag
        LDI     0
        STR     RD
        LOAD    RD, FLAG
        LDI     0
        STR     RD
        SEP     R5
STMT:   SEP     R4
        DW      SETK0
        LDI     '{'
        SEP     R4
        DW      TAKEOP
        BDF     SM1
SM0:    LDI     '}'
        SEP     R4
        DW      TAKEOP
        BNF     SM9
        LOAD    RD, TKIND
        LDN     RD
        BNZ     SM0A
        SEP     R4
        DW      ERRM
        DB      33               ; } expected
SM0A:   SEP     R4
        DW      STMT
        BR      SM0
SM9:    SEP     R5
SM1:    LDI     ';'
        SEP     R4
        DW      TAKEOP
        BNF     SM9
        SEP     R4              ; -g: the line's marker
        DW      MARK
        LDI     KU8
        SEP     R4
        DW      TAKEKW
        BDF     SM2
        SEP     R4
        DW      ERRM
        DB      34               ; u8 arrays are declared outside functions
SM2:    SEP     R4
        DW      TAKETY
        LBDF    STIF
SD1:    SEP     R4              ; u16 a [= v], b ...;
        DW      NAME
        LDI     '['
        SEP     R4
        DW      ISOP
        BDF     SD2
        SEP     R4
        DW      ERRM
        DB      35               ; arrays are declared outside functions
SD2:    LOAD    RB, NBUF
        LDI     0
        PLO     R9
        SEP     R4
        DW      VAR
        LDI     'v'
        SEP     R4
        DW      ADD
        GHI     RA
        STXD
        GLO     RA
        STXD                    ; [entry]
        LDI     '='
        SEP     R4
        DW      TAKEOP
        BNF     SD2A
        IRX
        IRX
        BR      SD3
SD2A:   SEP     R4
        DW      SETK0
        LDI     0
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      VALUE
        IRX
        LDXA
        PLO     RA
        LDX
        PHI     RA
        SEP     R4
        DW      SETARGE
        LDI     7
        SEP     R4
        DW      SETRA
        SEP     R4
        DW      STV
        SEP     R4
        DW      SETK0
SD3:    LDI     ','
        SEP     R4
        DW      TAKEOP
        LBNF    SD1
        LDI     ';'
        LBR     NEEDOP
STIF:   LDI     KIF
        SEP     R4
        DW      TAKEKW
        BDF    STWH
        SEP     R4
        DW      PARENX
        SEP     R4
        DW      TOJUMP
        GHI     RC
        STXD
        GLO     RC
        STXD                    ; [at]
        SEP     R4
        DW      STMT
        LDI     KELSE
        SEP     R4
        DW      TAKEKW
        BDF     SI2
        SEP     R4              ; else: LBR end / at: / ... / end:
        DW      NEWL
        GHI     RC
        PHI     R8
        GLO     RC
        PLO     R8
        SEP     R4
        DW      LBRC
        IRX
        LDXA
        PLO     RC
        LDX
        PHI     RC
        GHI     R8
        STXD
        GLO     R8
        STXD                    ; [end]
        SEP     R4
        DW      PLABN
        SEP     R4
        DW      STMT
SI2:    IRX
        LDXA
        PLO     RC
        LDX
        PHI     RC
        LBR     PLABN
STWH:   LDI     KWHILE
        SEP     R4
        DW      TAKEKW
        LBDF    STFOR
        SEP     R4              ; top: ( e ) jump at / the statement / LBR top / at:
        DW      NEWLAB
        GHI     RC
        STXD
        GLO     RC
        STXD                    ; [top]
        SEP     R4
        DW      MARK
        LDI     '('
        SEP     R4
        DW      NEEDOP
        LOAD    RD, TKIND
        LDN     RD
        XRI     TNUM
        BNZ     SW3
        LOAD    RD, TVAL        ; a number: (n) no test (0: never)
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, PENDV
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R4
        DW      NEXT
        LDI     ')'
        SEP     R4
        DW      ISOP
        BNF     SW1
        LOAD    RD, PNDF        ; more after it: the number for PRIMARY
        LDI     1
        STR     RD
SW3:    LDI     0
        SEP     R4
        DW      EXPR
        LDI     ')'
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      TOJUMP
        LBR     SW4
SW1:    LDI     ')'
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      NEWL
        LOAD    RD, PENDV
        LDA     RD
        LBNZ    SW2
        LDN     RD
        BNZ    SW2
        GHI     RC              ; while (0): LBR at
        STXD
        GLO     RC
        STXD
        SEP     R4
        DW      LBRC
        IRX
        LDXA
        PLO     RC
        LDX
        PHI     RC
SW2:
SW4:    GHI     RC              ; break: at, continue: top
        PHI     R8
        GLO     RC
        PLO     R8
        SEP     R4
        DW      PEEKW
        DB      1
        GHI     RC
        PHI     R9
        GLO     RC
        PLO     R9
        GHI     R8
        PHI     RC
        GLO     R8
        PLO     RC
        SEP     R4
        DW      LOOPIN
        SEP     R4
        DW      STMT
        IRX
        LDXA
        PLO     RC
        LDX
        PHI     RC
        BR      LOOPEND
; LOOPEND: "LBR RC", then the loop's break label placed, the loop gone
LOOPEND: SEP    R4
        DW      LBRC
        SEP     R4
        DW      LOOPTOP
        SEP     R4
        DW      LOOPPOP
        LBR     PLABN
STFOR:  LDI     KFOR
        SEP     R4
        DW      TAKEKW
        BDF    STBRK
        LDI     '('
        SEP     R4
        DW      NEEDOP
        LDI     ';'
        SEP     R4
        DW      ISOP
        BNF     SF1
        SEP     R4
        DW      SIMPLE
SF1:    LDI     ';'
        SEP     R4
        DW      NEEDOP
        SEP     R4              ; top: (placed), end
        DW      NEWLAB
        GHI     RC
        STXD
        GLO     RC
        STXD                    ; [top]
        SEP     R4
        DW      MARK
        SEP     R4
        DW      NEWL
        GHI     RC
        STXD
        GLO     RC
        STXD                    ; [top][end]
        LDI     ';'
        SEP     R4
        DW      ISOP
        BNF    SF2
        SEP     R4
        DW      SETK0
        LDI     0
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      TEST
        PLO     R8
        SEP     R4
        DW      PEEKW
        DB      1
        GLO     R8
        SEP     R4
        DW      JUMPF
SF2:    LDI     ';'
        SEP     R4
        DW      NEEDOP
        SEP     R4              ; body: LBR body / step: (placed)
        DW      NEWL
        GHI     RC
        STXD
        GLO     RC
        STXD                    ; [top][end][body]
        SEP     R4
        DW      LBRC
        SEP     R4
        DW      NEWLAB
        GHI     RC
        STXD
        GLO     RC
        STXD                    ; [top][end][body][step]: step 1, body 3, end 5, top 7
        LDI     ')'
        SEP     R4
        DW      ISOP
        BNF     SF3
        SEP     R4
        DW      SIMPLE
SF3:    LDI     ')'
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      PEEKW
        DB      7
        SEP     R4
        DW      LBRC
        SEP     R4
        DW      PEEKW
        DB      3
        SEP     R4
        DW      PLABN
        SEP     R4              ; break: end, continue: step
        DW      PEEKW
        DB      1
        GHI     RC
        PHI     R9
        GLO     RC
        PLO     R9
        SEP     R4
        DW      PEEKW
        DB      5
        SEP     R4
        DW      LOOPIN
        SEP     R4
        DW      STMT
        SEP     R4
        DW      PEEKW
        DB      1
        IRX
        IRX
        IRX
        IRX
        IRX
        IRX
        IRX
        IRX
        BR     LOOPEND
STBRK:  LDI     KBREAK
        SEP     R4
        DW      TAKEKW
        BDF     STCONT
        LOAD    RD, LSP
        LDN     RD
        BNZ     SB1
        SEP     R4
        DW      ERRM
        DB      36               ; break outside a loop
SB1:    LDI     ';'
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      LOOPTOP
        LBR     LBRC
STCONT: LDI     KCONT
        SEP     R4
        DW      TAKEKW
        LBDF    STRET
        LOAD    RD, LSP
        LDN     RD
        BNZ     SC1
        SEP     R4
        DW      ERRM
        DB      37               ; continue outside a loop
SC1:    LDI     ';'
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      LOOPTOP
        GHI     R9
        PHI     RC
        GLO     R9
        PLO     RC
        LBR     LBRC
STRET:  LDI     KRET
        SEP     R4
        DW      TAKEKW
        BDF    STSIM
        LDI     ';'
        SEP     R4
        DW      ISOP
        BNF    SR2
        SEP     R4
        DW      FNVAL
        BNZ     SR1
        SEP     R4
        DW      ERRM
        DB      38               ; a void function returns no value
SR1:    LDI     0
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      VALUE
        SEP     R4
        DW      EM
        DB      GHI_,A_R,PHI_,13,GLO_,A_R,PLO_,13,0
        BR      SR3
SR2:    SEP     R4
        DW      FNVAL
        BZ      SR3
        SEP     R4
        DW      ERRM
        DB      39               ; return: a value expected
SR3:    LDI     ';'
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      EM
        DB      SEP_,5,0
        SEP     R5
STSIM:  SEP     R4
        DW      SIMPLE
        LDI     ';'
        LBR     NEEDOP
; PARENX: ( expr )
PARENX: LDI     '('
        SEP     R4
        DW      NEEDOP
        LDI     0
        SEP     R4
        DW      EXPR
        LDI     ')'
        LBR     NEEDOP
; FNVAL: D = 1 if the function being made gives a value
FNVAL:  LOAD    RD, FN
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        SEP     R4
        DW      ENTB
        DB      20
        SEP     R5
; the loops: LOOPIN (RC = break, R9 = continue), LOOPTOP (-> RC, R9), LOOPPOP
LOOPIN: LOAD    RD, LSP
        LDN     RD
        XRI     64
        BNZ     LP1
        SEP     R4
        DW      ERRM
        DB      40               ; loops nested too deep (16)
LP1:    LDN     RD
        ADI     LOW(LOOPS)
        PLO     RF
        LDI     HIGH(LOOPS)
        PHI     RF
        GHI     RC
        STR     RF
        INC     RF
        GLO     RC
        STR     RF
        INC     RF
        GHI     R9
        STR     RF
        INC     RF
        GLO     R9
        STR     RF
        LDN     RD
        ADI     4
        STR     RD
        SEP     R5
LOOPTOP: LOAD   RD, LSP
        LDN     RD
        SMI     4
        ADI     LOW(LOOPS)
        PLO     RF
        LDI     HIGH(LOOPS)
        PHI     RF
        LDA     RF
        PHI     RC
        LDA     RF
        PLO     RC
        LDA     RF
        PHI     R9
        LDN     RF
        PLO     R9
        SEP     R5
LOOPPOP: LOAD   RD, LSP
        LDN     RD
        SMI     4
        STR     RD
        SEP     R5
; SIMPLE: name = e, name op= e, name++ / --, name[i] ..., a call
SIMPLE: SEP     R4
        DW      SETK0
        SEP     R4
        DW      NAME
        LDI     '('
        SEP     R4
        DW      ISOP
        BDF     SP1
        LDI     0
        LBR     FCALL
SP1:    SEP     R4
        DW      FIND
        BDF     SPNOV
        SEP     R4
        DW      ENTKIND
        XRI     'v'
        BZ      SP2
        SEP     R4
        DW      ENTKIND
        XRI     'a'
        BZ      SP2
        SEP     R4
        DW      ENTKIND
        XRI     'b'
        BZ      SP2
SPNOV:  SEP     R4
        DW      ERRM
        DB      41               ; % is not a variable
SP2:    GHI     RA
        STXD
        GLO     RA
        STXD                    ; [entry]
        SEP     R4
        DW      ENTKIND
        XRI     'v'
        LBZ     SP3
        LDI     '['             ; an element: its address in R7
        SEP     R4
        DW      NEEDOP
        LDI     0
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      VALUE
        LDI     ']'
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      SPENT
        SEP     R4
        DW      SETARGE
        SEP     R4
        DW      ENTKIND
        XRI     'a'
        BZ      SPA
        SEP     R4
        DW      BELEM
        BR     SPC
SPA:    SEP     R4
        DW      ELEM
SPC:    SEP     R4
        DW      EM
        DB      GHI_,15,PHI_,7,GLO_,15,PLO_,7,0
SP3:    LDI     '='
        SEP     R4
        DW      TAKEOP
        BDF     SP4
        LDI     0
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      VALUE
        SEP     R4
        DW      SPENT
        SEP     R4
        DW      SVX
        IRX
        IRX
        SEP     R5
SP4:    LOAD    RD, TKIND
        LDN     RD
        XRI     TOP
        BNZ     SPBAD
        LOAD    RD, TOPC
        LDN     RD
        SMI     O_INC
        BNF     SPBAD
        SMI     10
        BNF     SP5
SPBAD:  SEP     R4
        DW      ERRM
        DB      42               ; = expected
SP5:    LDN     RD
        STXD                    ; [entry][op]
        SEP     R4
        DW      NEXT
        SEP     R4
        DW      PUSH
        SEP     R4
        DW      PEEKW
        DB      2
        GHI     RC
        PHI     RA
        GLO     RC
        PLO     RA
        SEP     R4
        DW      LDX
        SEP     R4
        DW      PEEK
        DB      1
        XRI     O_INC
        BNZ     SP6
        SEP     R4
        DW      EM
        DB      INC_,A_R,0
        BR      SP8
SP6:    SEP     R4
        DW      PEEK
        DB      1
        XRI     O_DEC
        BNZ     SP7
        SEP     R4
        DW      EM
        DB      DEC_,A_R,0
        BR      SP8
SP7:    LDI     0
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      VALUE
        SEP     R4              ; b = T(K), K one less, a = T(K)
        DW      GETK
        ADI     6
        SEP     R4
        DW      SETRB
        SEP     R4
        DW      SGOR
        SEP     R4
        DW      DECK
        SEP     R4
        DW      SETRAK
        SEP     R4
        DW      PEEK
        DB      1
        SMI     88H             ; += -= *= /= %= &= |= ^= -> its operator
        ADI     LOW(OPEQT)
        PLO     RD
        LDI     HIGH(OPEQT)
        ADCI    0
        PHI     RD
        LDN     RD
        SEP     R4
        DW      BINOP
SP8:    SEP     R4
        DW      PEEKW
        DB      2
        GHI     RC
        PHI     RA
        GLO     RC
        PLO     RA
        SEP     R4
        DW      SVX
        IRX
        IRX
        IRX
        SEP     R5
OPEQT:  DB      '+-*/%&|^'
; SPENT: RA = the entry SIMPLE keeps (the stack's top, as SIMPLE sees it)
SPENT:  SEP     R4
        DW      PEEKW
        DB      3
        GHI     RC
        PHI     RA
        GLO     RC
        PLO     RA
        SEP     R5
; LDX: T(K) = the variable / element of the entry RA (an element's address in R7).  SVX: it = T(K)
LDX:    SEP     R4
        DW      ENTKIND
        XRI     'b'
        BZ      LX0
        SEP     R4              ; (a u8 array's: none - PUSH made it 0)
        DW      SETSG
LX0:    SEP     R4
        DW      ENTKIND
        XRI     'v'
        LBNZ    LX1
        SEP     R4
        DW      SETARGE
        SEP     R4
        DW      SETRAK
        LBR     LDV
LX1:    SEP     R4
        DW      ENTKIND
        XRI     'a'
        BNZ     LX2
        SEP     R4
        DW      EM
        DB      GHI_,7,PHI_,15,GLO_,7,PLO_,15,LDA_,15,PHI_,A_R,LDN_,15,PLO_,A_R,0
        SEP     R5
LX2:    SEP     R4
        DW      EM
        DB      GHI_,7,PHI_,15,GLO_,7,PLO_,15,LDN_,15,PLO_,A_R,LDI_,A_N,0,PHI_,A_R,0
        SEP     R5
SVX:    SEP     R4
        DW      ENTKIND
        XRI     'v'
        BNZ     SX1
        SEP     R4
        DW      SETARGE
        SEP     R4
        DW      SETRAK
        LBR     STV
SX1:    SEP     R4
        DW      ENTKIND
        XRI     'a'
        BNZ     SX2
        SEP     R4
        DW      EM
        DB      GHI_,7,PHI_,15,GLO_,7,PLO_,15,GHI_,A_R,STR_,15,INC_,15,GLO_,A_R,STR_,15,0
        SEP     R5
SX2:    SEP     R4
        DW      EM
        DB      GHI_,7,PHI_,15,GLO_,7,PLO_,15,GLO_,A_R,STR_,15,0
        SEP     R5

; ==== the program (tsn's program / function)
PROGRAM: LOAD   RD, TKIND
        LDN     RD
        LBZ     PR9
        LDI     KCONST
        SEP     R4
        DW      TAKEKW
        BDF     PR2
        SEP     R4              ; const name = c;
        DW      NAME
        LDI     '='
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      CEXPR
        LDI     'c'
        SEP     R4
        DW      ADD
        LDI     ';'
        SEP     R4
        DW      NEEDOP
        BR     PROGRAM
PR2:    LDI     KEXT
        SEP     R4
        DW      TAKEKW
        LBDF    PR2V
        LOAD    RD, TKIND       ; extern "NAME.LIB";
        LDN     RD
        XRI     TSTR
        BNZ     PRX1
        LOAD    RD, EXTN
        LDN     RD
        BZ      PRX0
        SEP     R4
        DW      ERRM
        DB      49
PRX0:   LOAD    RA, SLEN        ; (63 characters at most)
        LDN     RA
        SMI     63
        BNF     PRX0A
        LDI     0
PRX0A:  ADI     63
        PLO     RC
        LOAD    RA, SBUF
PRX0B:  GLO     RC
        BZ      PRX0C
        LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        BR      PRX0B
PRX0C:  STR     RD
        SEP     R4
        DW      NEXT
        LBR     PRX5A
PRX1:   LDI     KVOID           ; extern void / u16 / int name(u16 a, int, ...);
        SEP     R4
        DW      TAKEKW
        LDI     0
        BNF    PRX2
        SEP     R4
        DW      TAKETY
        BNF     PRX1A
        SEP     R4
        DW      ERRM
        DB      50
PRX1A:  LOAD    RD, ISINT
        LDN     RD
        ADI     1
PRX2:   STXD                    ; [fval]
        SEP     R4
        DW      NAME
        LDI     '('
        SEP     R4
        DW      NEEDOP
        LDI     0
        STXD                    ; [fval][n]
        LDI     ')'
        SEP     R4
        DW      ISOP
        BNF    PRX5
PRX3:   SEP     R4
        DW      NEEDKW
        LOAD    RD, TKIND       ; its name: not needed
        LDN     RD
        XRI     TID
        BNZ     PRX4
        SEP     R4
        DW      NEXT
PRX4:   IRX
        LDX
        ADI     1
        STXD
        LDI     ','
        SEP     R4
        DW      TAKEOP
        BNF    PRX3
PRX5:   LDI     ')'
        SEP     R4
        DW      NEEDOP
        LOAD    RD, PCNT        ; PCNT = n, FVAL = fval
        IRX
        LDXA
        STR     RD
        SMI     4
        BNF     PRX6
        SEP     R4
        DW      ERRM
        DB      51
PRX6:   LOAD    RD, FVAL
        LDX
        STR     RD
        SHR
        PLO     RE
        LOAD    RD, ISINT       ; (its answer an int?)
        GLO     RE
        STR     RD
        LDI     0
        PLO     RC
        PHI     RC
        LDI     'f'
        SEP     R4
        DW      ADD
        GLO     RA              ; 19 n, 20 a value, 21-22 0FFFFH: an extern
        ADI     19
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LOAD    RC, PCNT
        LDN     RC
        STR     RD
        INC     RD
        LOAD    RC, FVAL
        LDN     RC
        STR     RD
        INC     RD
        LDI     0FFH
        STR     RD
        INC     RD
        STR     RD
PRX5A:  LDI     ';'
        SEP     R4
        DW      NEEDOP
        LBR     PROGRAM
PR2V:   LDI     KVOID
        SEP     R4
        DW      TAKEKW
        BDF     PR3
        SEP     R4
        DW      NAME
        LDI     0
        SEP     R4
        DW      FUNCTION
        LBR     PROGRAM
PR3:    LDI     KU8
        SEP     R4
        DW      TAKEKW
        BDF     PR5
PR3A:   SEP     R4              ; u8 name[n], ...;
        DW      NAME
        LDI     '['
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      CEXPR
        SEP     R4
        DW      SETBSZ
        LDI     ']'
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      RANGE
        DW      16000
        BNF     PR3B
        SEP     R4
        DW      ERRM
        DB      43               ; a u8 array of 1-16000 expected
PR3B:   LOAD    RB, NBUF
        LDI     7
        SEP     R4
        DW      BREC
        LDI     'b'
        SEP     R4
        DW      ADD
        SEP     R4
        DW      STBSZ
        LDI     ','
        SEP     R4
        DW      TAKEOP
        BNF     PR3A
        LDI     ';'
        SEP     R4
        DW      NEEDOP
        LBR     PROGRAM
; STBSZ: the entry RA's 19-20 = BSZ (an array's size: fgets, -g)
STBSZ:  GLO     RA
        ADI     19
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LOAD    RC, BSZ
        LDA     RC
        STR     RD
        INC     RD
        LDN     RC
        STR     RD
        SEP     R5
PR5:    SEP     R4
        DW      TAKETY
        BNF    PR6
        SEP     R4
        DW      ERRM
        DB      44               ; u16, int, u8, void or const expected
PR6:    SEP     R4
        DW      NAME
        LDI     '('
        SEP     R4
        DW      ISOP
        BDF    PR7
        LOAD    RD, ISINT       ; FVAL: 1 a u16, 2 an int
        LDN     RD
        ADI     1
        SEP     R4
        DW      FUNCTION
        LBR     PROGRAM
PR7:    LDI     '['
        SEP     R4
        DW      TAKEOP
        BDF    PR8
        SEP     R4              ; name[n]
        DW      CEXPR
        SEP     R4
        DW      SETBSZ
        LDI     ']'
        SEP     R4
        DW      NEEDOP
        SEP     R4
        DW      RANGE
        DW      2000
        BNF     PR7A
        SEP     R4
        DW      ERRM
        DB      45               ; an array of 1-2000 expected
PR7A:   GLO     R9              ; (its bytes: 2 n)
        SHL
        PLO     R9
        GHI     R9
        SHLC
        PHI     R9
        LOAD    RB, NBUF
        LDI     6
        SEP     R4
        DW      BREC
        LDI     'a'
        SEP     R4
        DW      ADD
        SEP     R4
        DW      STBSZ
        BR      PR8B
PR8:    LDI     '='             ; name [= c]
        SEP     R4
        DW      TAKEOP
        LDI     0
        PLO     R9
        BDF     PR8A
        SEP     R4
        DW      CEXPR
        LDI     1
        PLO     R9
PR8A:   LOAD    RB, NBUF
        SEP     R4
        DW      VAR
        LDI     'v'
        SEP     R4
        DW      ADD
PR8B:   LDI     ','
        SEP     R4
        DW      TAKEOP
        BDF     PR8C
        SEP     R4
        DW      NAME
        BR     PR7
PR8C:   LDI     ';'
        SEP     R4
        DW      NEEDOP
        LBR     PROGRAM
PR9:    LOAD    RA, SMAIN       ; the end: main() there?
        LOAD    RD, NBUF
        LDI     16
        PLO     RC
PR9A:   LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     PR9A
        SEP     R4
        DW      FIND
        BDF     PRNOM
        SEP     R4
        DW      ENTKIND
        XRI     'f'
        BNZ     PRNOM
        SEP     R5
PRNOM:  SEP     R4
        DW      ERRM
        DB      46               ; no main()
SMAIN:  DB      'main',0,0,0,0,0,0,0,0,0,0,0,0
; SETBSZ: BSZ = RC.  RANGE: R9 = BSZ; DF = 1 if it is 0 or over the word after the call
SETBSZ: LOAD    RD, BSZ
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R5
RANGE:  LOAD    RD, BSZ
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LDA     R6              ; max - n: a borrow -> over
        PHI     RC
        LDA     R6
        PLO     RC
        GLO     R9
        STR     R2
        GLO     RC
        SM
        GHI     R9
        STR     R2
        GHI     RC
        SMB
        BNF     RG1
        GHI     R9
        BNZ     RG0
        GLO     R9
        BZ      RG1
RG0:    LDI     0
        SHR
        SEP     R5
RG1:    LDI     1
        SHR
        SEP     R5
; FUNCTION: D = 1 if it gives a value; NBUF its name, the token its (
FUNCTION: PLO   RE
        LOAD    RD, FVAL
        GLO     RE
        STR     RD
        LOAD    RA, NBUF
        LOAD    RD, FNAMEB
        SEP     R4
        DW      CPY16
        LDI     '('
        SEP     R4
        DW      NEEDOP
        LOAD    RD, PCNT
        LDI     0
        STR     RD
        LDI     ')'
        SEP     R4
        DW      ISOP
        BNF    FU3
FU1:    LDI     KU16            ; u16 name, ...
        SEP     R4
        DW      NEEDKW
        SEP     R4
        DW      NAME
        LOAD    RD, PCNT
        LDN     RD
        XRI     8
        BNZ     FU2
        SEP     R4
        DW      ERRM
        DB      47               ; over 8 parameters
FU2:    LDN     RD              ; PSGN + n = ISINT
        ADI     LOW(PSGN)
        PLO     RF
        LDI     HIGH(PSGN)
        PHI     RF
        LOAD    RC, ISINT
        LDN     RC
        STR     RF
        LDN     RD              ; NBUF -> PNAMES + 16 n
        ADI     1
        STR     RD
        SMI     1
        SHL
        SHL
        SHL
        SHL
        ADI     LOW(PNAMES)
        PLO     RD
        LDI     HIGH(PNAMES)
        PHI     RD
        LOAD    RA, NBUF
        SEP     R4
        DW      CPY16
        LDI     ','
        SEP     R4
        DW      TAKEOP
        BNF    FU1
FU3:    LDI     ')'
        SEP     R4
        DW      NEEDOP
        LOAD    RD, FPB         ; their variables (numbered only): FPB the first's number
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, PCNT
        LDN     RD
        PLO     R7
FU4:    GLO     R7
        BZ     FU5
        LOAD    RB, EMPTY
        LDI     0
        PLO     R9
        SEP     R4
        DW      VAR
        LOAD    RD, FPB
        LDA     RD
        BNZ     FU4A
        LDN     RD
        BNZ     FU4A
        GLO     RC
        STR     RD
        DEC     RD
        GHI     RC
        STR     RD
FU4A:   DEC     R7
        BR     FU4
FU5:    LOAD    RD, FVAL        ; ISINT = FVAL / 2: an int's
        LDN     RD
        SHR
        PLO     RE
        LOAD    RD, ISINT
        GLO     RE
        STR     RD
        LOAD    RA, FNAMEB      ; the function's name: 'f'
        LOAD    RD, NBUF
        SEP     R4
        DW      CPY16
        LDI     0
        PLO     RC
        PHI     RC
        LDI     'f'
        SEP     R4
        DW      ADD
        GLO     RA              ; 19 its parameters, 20 a value, 21-22 the first's number
        ADI     19
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LOAD    RC, PCNT
        LDN     RC
        STR     RD
        INC     RD
        LOAD    RC, FVAL
        LDN     RC
        STR     RD
        INC     RD
        LOAD    RC, FPB
        LDA     RC
        STR     RD
        INC     RD
        LDN     RC
        STR     RD
        LOAD    RD, FN          ; inside it: FN, NGLOB
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RC, SYME
        LOAD    RD, NGLOB
        LDA     RC
        STR     RD
        INC     RD
        LDN     RC
        STR     RD
        LDI     0               ; the parameters: 'v', numbered only
        PLO     R7
FU6:    LOAD    RD, PCNT
        LDN     RD
        STR     R2
        GLO     R7
        XOR
        BZ     FU7
        GLO     R7
        SHL
        SHL
        SHL
        SHL
        ADI     LOW(PNAMES)
        PLO     RA
        LDI     HIGH(PNAMES)
        PHI     RA
        LOAD    RD, NBUF
        SEP     R4
        DW      CPY16
        LOAD    RD, FPB
        LDA     RD
        PHI     RC
        LDN     RD
        STR     R2
        GLO     R7
        ADD
        PLO     RC
        GHI     RC
        ADCI    0
        PHI     RC
        GLO     R7              ; ISINT = PSGN + n
        ADI     LOW(PSGN)
        PLO     RD
        LDI     HIGH(PSGN)
        PHI     RD
        LDN     RD
        PLO     RE
        LOAD    RD, ISINT
        GLO     RE
        STR     RD
        LDI     'v'
        SEP     R4
        DW      ADD
        GLO     RA
        ADI     19
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LDI     1
        STR     RD
        INC     R7
        BR     FU6
FU7:    LDI     '{'
        SEP     R4
        DW      ISOP
        BNF     FU8
        SEP     R4
        DW      ERRM
        DB      48               ; { expected
FU8:    LOAD    RD, FN          ; F_name:
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        SEP     R4
        DW      SETARGE
        SEP     R4
        DW      PDESC
        SEP     R4
        DW      POUTI
        DB      ':',0AH,0
        SEP     R4
        DW      MARK
        SEP     R4
        DW      STMT
        SEP     R4
        DW      EM
        DB      SEP_,5,0
        SEP     R4              ; -g: its names, after it
        DW      GLOCS
        LOAD    RC, NGLOB       ; its names gone
        LOAD    RD, SYME
        LDA     RC
        STR     RD
        INC     RD
        LDN     RC
        STR     RD
        LOAD    RD, FN
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        SEP     R5
; CPY16: 16 bytes RA -> RD
CPY16:  LDI     16
        PLO     RC
CP1:    LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     CP1
        SEP     R5
; ==== the .ASM, a sector at a time (XFER's writer)
; WSETUP: its directory entry: the old one to switch (and its clusters to free after), or a new slot
WSETUP: LOAD    RF, OUTT
        LOAD    RD, ON11
        SEP     R4
        DW      K_PARSE
        LBDF    BADOUT
        LOAD    RD, ON11
        SEP     R4
        DW      KS_FINDN
        LBDF    WS2
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    BADOUT
        LOAD    RD, ESEC        ; the entry to rewrite: its sector, where in DIRBUF; its clusters
        LOAD    RC, KS_DSEC
        LDA     RC
        STR     RD
        INC     RD
        LDN     RC
        STR     RD
        INC     RD
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RD, OLDCL
        LOAD    RC, KS_DCLUS
        LDA     RC
        STR     RD
        INC     RD
        LDN     RC
        STR     RD
        LOAD    RD, REPL
        LDI     1
        STR     RD
        BR     WS3
WS2:    SEP     R4              ; a new file: a free entry (a folder may grow by a cluster for it)
        DW      KS_DSLOT
        BNF    WS2A
        SEP     R4
        DW      K_PIN
        DB      'CC: the directory is full.',0DH,0AH,0
        LBR     FAILST
WS2A:   LOAD    RD, ESEC
        LOAD    RC, KS_WDSEC    ; WDSEC, WDPTR
        LDI     4
        PLO     RB
WS2B:   LDA     RC
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        BNZ     WS2B
WS3:    LOAD    RD, OUTN        ; the sector empty
        LDI     HIGH(OUTB)
        STR     RD
        INC     RD
        LDI     LOW(OUTB)
        STR     RD
        SEP     R5
; WRBLK: OUTB's 512 bytes as the file's next sector (a new cluster when this one is full). DF = 1: failed
WRBLK:  LOAD    RD, WSLEFT
        LDN     RD
        BNZ    WB4
        SEP     R4              ; a cluster for the next part
        DW      KS_FREECL
        LBDF    WBERR
        LOAD    RD, NEWC
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    R9, 0FFFFH      ; it ends the chain ...
        SEP     R4
        DW      KS_FATPUT
        LBDF    WBERR
        LOAD    RD, WPREV       ; ... and the last one points at it (or it is the first)
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, NEWC
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        GHI     RC
        BNZ     WB2
        GLO     RC
        BNZ     WB2
        LOAD    RD, WFIRST
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        BR      WB3
WB2:    SEP     R4
        DW      KS_FATPUT
        LBDF    WBERR
WB3:    LOAD    RD, NEWC        ; WPREV = it; WLBA = its first sector, WSLEFT = its sectors
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, WPREV
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R4
        DW      KS_CL2LBA
        LOAD    RD, WLBA
        SEP     R4
        DW      KS_ST32
        LOAD    RD, KS_SPC
        LDN     RD
        PLO     RB
        LOAD    RD, WSLEFT
        GLO     RB
        STR     RD
WB4:    LOAD    RD, WLBA        ; the sector
        SEP     R4
        DW      KS_LD32
        LOAD    RF, OUTB
        SEP     R4
        DW      KS_IDEWR
        LBDF    WBERR
        LOAD    RD, WLBA
        SEP     R4
        DW      KS_LD32
        LOAD    RC, 1
        SEP     R4
        DW      KS_ADD16
        LOAD    RD, WLBA
        SEP     R4
        DW      KS_ST32
        LOAD    RD, WSLEFT
        LDN     RD
        SMI     1
        STR     RD
        LDI     0
        SHR
        SEP     R5
WBERR:  LDI     1
        SHR
        SEP     R5
; WFULL: the card full or failing: the clusters given back, back to the prompt
WFULL:  SEP     R4
        DW      WFREE
        SEP     R4
        DW      K_PIN
        DB      0DH,0AH,'CC: the card is full (or did not answer) - nothing saved.',0DH,0AH,0
        LBR     FAILST
; WFREE: the clusters taken given back
WFREE:  LOAD    RD, WFIRST
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GHI     RC
        BNZ     WF1
        GLO     RC
        BZ     WF9
WF1:    SEP     R4
        DW      KS_FREECH
        SEP     R4
        DW      KS_FATFLUSH
        LOAD    RD, WFIRST      ; (given back once)
        LDI     0
        STR     RD
        INC     RD
        STR     RD
WF9:    SEP     R5
; WFIN: the last sector, the FAT, the entry (the switch), the old file's clusters; "Saved ..."
WFIN:   LOAD    RD, OUTN        ; the size: NSEC x 512 + the part sector (little-endian, 4 bytes)
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, SIZE4
        GLO     RF
        STR     RD
        INC     RD
        GHI     RF
        SMI     HIGH(OUTB)
        PLO     RE
        LOAD    RB, NSEC
        LDA     RB
        PHI     R9
        LDN     RB
        PLO     R9
        GLO     R9
        SHL
        STR     R2
        GLO     RE
        OR
        STR     RD
        INC     RD
        GLO     R9
        SHL
        GHI     R9
        SHLC
        STR     RD
        INC     RD
        LDI     0
        SHLC
        STR     RD
        GLO     RF              ; the last part of a sector: 0s after it, out
        BNZ     WFI2
        GHI     RF
        XRI     HIGH(OUTB)
        BZ      WFI3
WFI2:   LDI     0
        STR     RF
        INC     RF
        GHI     RF
        XRI     HIGH(OUTB + 512)
        BNZ     WFI2
        SEP     R4
        DW      WRBLK
        BDF    WFULL
WFI3:   SEP     R4
        DW      KS_FATFLUSH
        BDF    WFULL
        LOAD    RF, OUTT        ; WDIR = the .ASM's folder again (reading the source and CC.LIB moved it)
        LOAD    RD, ON11
        SEP     R4
        DW      K_PARSE
        LOAD    RD, ESEC
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_DIRRD
        BDF    WFULL
        SEP     R4
        DW      KS_STAMP
        LOAD    RD, EPTR
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, ON11        ; 0-10 the name
        LDI     11
        PLO     RB
WF3:    LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        BNZ     WF3
        LDI     20H             ; 11 archive; 12, 13
        STR     RF
        INC     RF
        LDI     0
        STR     RF
        INC     RF
        STR     RF
        INC     RF
        SEP     R4              ; 14-17 created
        DW      KS_PUTST
        LOAD    RD, KS_STD      ; 18-19 used
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        INC     RF
        LDI     0               ; 20-21
        STR     RF
        INC     RF
        STR     RF
        INC     RF
        SEP     R4              ; 22-25 written
        DW      KS_PUTST
        LOAD    RD, WFIRST      ; 26-27 the first cluster, 28-31 the size
        LDA     RD
        PHI     RC
        LDN     RD
        STR     RF
        INC     RF
        GHI     RC
        STR     RF
        INC     RF
        LOAD    RD, SIZE4
        LDI     4
        PLO     RB
WF4A:   LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        BNZ     WF4A
        LOAD    RD, ESEC
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_DIRWR
        LBDF    WFULL
        LOAD    RD, REPL        ; the old file's clusters
        LDN     RD
        BZ      WF4
        LOAD    RD, OLDCL
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_FREECH
        SEP     R4
        DW      KS_FATFLUSH
WF4:    SEP     R4
        DW      K_PIN
        DB      'Saved ',0
        LOAD    RF, OUTT
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ': ',0
        LOAD    RD, NLINES
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RD
        GHI     RF
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' lines.',0DH,0AH,0
        LOAD    RD, K_STAT
        LDI     0
        STR     RD
        LBR     K_MAIN

; ==== -g (for DBG). MARK: a line's start, "DB 0C8H / DW line" (LSKP: it skips its own 2 bytes). GSIG: after HEAD,
;      'CDBG' and where the names are. GLOCS: after a function, D_name: its parameters' and variables' records.
;      GTAB: _DBGV: the program's. A record: DB 'name',0,kind (1 u16/int, 2 array, 3 u8 array, 4 function) and
;      DW its label, how many (a function: D_name, where its code ends). tsn.py -g makes the same.
MARK:   SEP     R4
        DW      GON
        SEP     R4
        DW      POUTI
        DB      '        DB      0C8H',0AH,'        DW      ',0
        LOAD    RD, LINE
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      PDEC
        LDI     0AH
        LBR     OUTC
; GON: back to the caller's caller unless -g (a call's frame dropped: as its SEP R5)
GON:    LOAD    RD, GFLAG
        LDN     RD
        LBZ      GOFF
        SEP     R5
GOFF:   IRX                     ; R6 = the caller's return (KRET's way: R3 <- R6, R6 popped)
        LDXA
        PLO     R6
        LDX
        PHI     R6
        SEP     R5
GSIG:   SEP     R4
        DW      GON
        SEP     R4
        DW      POUTI
        DB      "        DB      'CDBG'",0AH,'        DW      _DBGV,_BEND',0AH,0
        SEP     R5
GLOCS:  SEP     R4
        DW      GON
        SEP     R4
        DW      POUTI
        DB      'D_',0
        LOAD    RD, FN
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        SEP     R4
        DW      PSOUT
        SEP     R4
        DW      POUTI
        DB      ':',0AH,0
        LOAD    RD, NGLOB
        BR      GT1
GTAB:   SEP     R4
        DW      GON
        SEP     R4
        DW      POUTI
        DB      '_DBGV:',0AH,0
        LOAD    RD, GSYMT
GT1:    LDA     RD              ; RA = the first entry
        PHI     RA
        LDN     RD
        PLO     RA
GT2:    LOAD    RD, SYME        ; to SYME
        LDA     RD
        STR     R2
        GHI     RA
        XOR
        BNZ     GT3
        LDN     RD
        STR     R2
        GLO     RA
        XOR
        LBZ      GT9
GT3:    GLO     RA              ; its kind: v a b f (not an extern: 21-22 0FFFFH) -> R8.0 = 1-4
        ADI     16
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LDN     RD
        PLO     RE
        LDI     1
        PLO     R8
        GLO     RE
        XRI     'v'
        BZ      GT5
        INC     R8
        GLO     RE
        XRI     'a'
        BZ      GT5
        INC     R8
        GLO     RE
        XRI     'b'
        BZ      GT5
        INC     R8
        GLO     RE
        XRI     'f'
        LBNZ     GT8
        GLO     RD
        ADI     5
        PLO     RD
        LDN     RD
        XRI     0FFH
        LBZ      GT8
GT5:    SEP     R4              ; DB 'name',0,k / DW label,n
        DW      POUTI
        DB      "        DB      '",0
        GHI     RA
        PHI     RB
        GLO     RA
        PLO     RB
        SEP     R4
        DW      PSOUT
        SEP     R4
        DW      POUTI
        DB      "',0,",0
        GLO     R8
        ADI     '0'
        SEP     R4
        DW      OUTC
        SEP     R4
        DW      POUTI
        DB      0AH,'        DW      ',0
        SEP     R4
        DW      SETARGE
        SEP     R4
        DW      PDESC
        LDI     ','
        SEP     R4
        DW      OUTC
        GLO     R8
        XRI     4
        BNZ     GT6
        SEP     R4              ; a function: D_name
        DW      POUTI
        DB      'D_',0
        GHI     RA
        PHI     RB
        GLO     RA
        PLO     RB
        SEP     R4
        DW      PSOUT
        BR      GT7
GT6:    LDI     0               ; u16 / int: 1; an array: 19-20
        PHI     RC
        LDI     1
        PLO     RC
        GLO     R8
        XRI     1
        BZ      GT6A
        GLO     RA
        ADI     19
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
GT6A:   SEP     R4
        DW      PDEC
GT7:    LDI     0AH
        SEP     R4
        DW      OUTC
GT8:    GLO     RA              ; the next entry
        ADI     SYMSZ
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        LBR     GT2
GT9:    SEP     R4
        DW      POUTI
        DB      '        DB      0',0AH,0
        SEP     R5
GSYMT:  DW      SYMT
PEND:

; ==== the variables (0 at the start): in LTOS's command line ($7000-$70FF), once CC has its words from it
        ORG     7000H
VARS:
OUTT:   DS      64
ON11:   DS      11
FN11:   DS      11
CUR:    DS      1
NXT:    DS      1
CRF:    DS      1
SREM:   DS      2
SPTR:   DS      2
LINE:   DS      2
GFLAG:  DS      1               ; -g
TKIND:  DS      1
TVAL:   DS      2
TOPC:   DS      1
KW:     DS      1
NKW:    DS      1
SLEN:   DS      1
K:      DS      1
FLAG:   DS      1
SYME:   DS      2
NGLOB:  DS      2
FN:     DS      2
NL:     DS      2
NSTR:   DS      2
USED:   DS      2
WANT:   DS      2
CPY:    DS      1
SECI:   DS      1
LSP:    DS      1
DATP:   DS      2
BSSP:   DS      2
ARGK:   DS      1
ARGN:   DS      2
ARGP:   DS      2
EARG:   DS      1
EARGN:  DS      1
EARGP:  DS      2
EOPC:   DS      1
REGA:   DS      1
REGB:   DS      1
REGS:   DS      1
OPV:    DS      1
OPV2:   DS      1
LBL1:   DS      2
LBL2:   DS      2
BWANT:  DS      1
PNDF:   DS      1
PENDV:  DS      2
BVAL:   DS      2
BSZ:    DS      2
FVAL:   DS      1
ISINT:  DS      1
EXTN:   DS      64              ; extern "NAME": its name (0: none)
PCNT:   DS      1
FPB:    DS      2
COL:    DS      1
NLINES: DS      2
NSEC:   DS      2
SIZE4:  DS      4
OUTN:   DS      2
ESEC:   DS      2
EPTR:   DS      2
OLDCL:  DS      2
REPL:   DS      1
WFIRST: DS      2
WPREV:  DS      2
NEWC:   DS      2
WLBA:   DS      4
WSLEFT: DS      1
VEND:
        END
