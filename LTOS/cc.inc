; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; cc.inc - CC's numbers, shared by cc.asm (CC.PRG) and ccend.asm (CC1.OVL). SYMT is in cc.asm: it starts
;   where CC.PRG's main part ends.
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
KOVL    EQU     14              ; overlay n: the next function in part n
BPRINT  EQU     15              ; the builtins (names, not keywords)
BPRINTU EQU     16
BPUTC   EQU     17
BGETC   EQU     18
BHALT   EQU     19
BQ      EQU     20
BEF     EQU     21
BWAITEF EQU     22
BRTC    EQU     23
BFOPEN  EQU     24
BFGETC  EQU     25
BFGETS  EQU     26
BKEY    EQU     27              ; key(): the key waiting, or 0
BPRINTI EQU     28              ; printi(e): a signed number
BARGS   EQU     29              ; args(b): the command line into b
BRUN    EQU     30              ; run("cmd") / run(b): the line run as if typed (no coming back)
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
