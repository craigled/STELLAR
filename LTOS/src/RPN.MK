# RPN.MK - the MAKEFILE for RPN, a calculator made from three .C files (MAKE -f RPN.MK):
#   MAKE -f RPN.MK          joins them into RPN.C, compiles it to RPN.ASM, assembles RPN.PRG
#   MAKE -f RPN.MK -n       shows what it would do;  MAKE -f RPN.MK clean  takes them away
# Change one part and make it again: only what depends on it is made again.

PARTS = RPNSTK.C RPNIO.C RPNMAIN.C

.PHONY: all clean
all: RPN.PRG

RPN.C: $(PARTS)
	CAT $^ > $@

RPN.ASM: RPN.C
	CC RPN

RPN.PRG: RPN.ASM
	ASM RPN

clean:
	-RM RPN.C
	-RM RPN.ASM
	-RM RPN.PRG
