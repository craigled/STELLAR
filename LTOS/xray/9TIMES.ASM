; 9TIMES - Multiplying: 6 x 7 with shifts and adds
; R7 = 6 x 7. Each bit of 6 that is 1 adds 7, shifted to its place.
; XRAY 9 shows it running. Your own copy: ASM -o TIMES.BIN TIMES, then XRAY TIMES
        CPU     1802
R2      EQU     2
R7      EQU     7
R8      EQU     8
R9      EQU     9
        ORG     0
START:  LDI     30H             ; R2: a byte to work in
        PLO     R2
        SEX     R2
        LDI     6
        PLO     R8              ; R8 = 6, looked at bit by bit
        LDI     7
        PLO     R9              ; R9 = 7, doubled each time
        LDI     0
        PLO     R7              ; R7 = the answer
NEXT:   GLO     R8
        BZ      STOP            ; no bits left
        SHR                     ; the lowest bit -> DF
        PLO     R8
        BNF     SKIP            ; it was 0: nothing to add
        GLO     R9
        STR     R2
        GLO     R7
        ADD
        PLO     R7
SKIP:   GLO     R9              ; 7, 14, 28 ...
        SHL
        PLO     R9
        BR      NEXT
STOP:   BR      STOP            ; R7 = 2A = 42
        END
