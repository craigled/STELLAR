; 6SWITCH - Switches: INP 4 and EF4, the IN button
; Press R. IN: the real button, or key 4 (on, off). Switches: real, or S.
; XRAY 6 shows it running. Your own copy: ASM -o SWITCH.BIN SWITCH, then XRAY SWITCH
        CPU     1802
R2      EQU     2
        ORG     0
START:  LDI     30H
        PLO     R2
        SEX     R2
WAIT:   BN4     WAIT            ; until IN is pressed
        INP     4               ; the switches -> memory (and D)
        OUT     4               ; memory -> the lights
        DEC     R2
HELD:   B4      HELD            ; until it is let go
        BR      WAIT
        END
