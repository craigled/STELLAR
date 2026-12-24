; 2ADD - Adding: D, memory and the carry
; C8 + 64 is more than FF. Watch DF, the carry, and what ADC does with it.
; XRAY 2 shows it running. Your own copy: ASM -o ADD.BIN ADD, then XRAY ADD
        CPU     1802
R2      EQU     2
R5      EQU     5
        ORG     0
START:  LDI     LOW(NUMS)       ; R5 points at the numbers, R2 at the answer
        PLO     R5
        LDI     LOW(SUM)
        PLO     R2
        SEX     R5              ; X = 5: ADD takes the byte that R5 points at
        LDA     R5              ; the first number
        ADD                     ; + the second
        STR     R2              ; the low byte of the answer
        INC     R2
        LDI     0               ; the high byte: 0 + 0 + the carry
        ADCI    0
        STR     R2
STOP:   BR      STOP
        ORG     30H
NUMS:   DB      0C8H, 64H       ; 200 + 100 = 300 = 012C
SUM:    DB      0, 0
        END
