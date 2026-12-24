; 8STACK - The stack: push and pop
; STXD pushes D down where R2 points. IRX and LDXA bring the bytes back.
; XRAY 8 shows it running. Your own copy: ASM -o STACK.BIN STACK, then XRAY STACK
        CPU     1802
R2      EQU     2
R7      EQU     7
R8      EQU     8
        ORG     0
START:  LDI     3FH             ; the stack starts at 003F and grows down
        PLO     R2
        SEX     R2
        LDI     12H             ; R7 = 1234
        PHI     R7
        LDI     34H
        PLO     R7
        GLO     R7              ; push R7: the low half, then the high
        STXD
        GHI     R7
        STXD
        LDI     0               ; R7 is wanted for something else ...
        PHI     R7
        PLO     R7
        IRX                     ; ... pop it: up to the last byte pushed
        LDXA
        PHI     R7
        LDX
        PLO     R7
STOP:   BR      STOP
        END
