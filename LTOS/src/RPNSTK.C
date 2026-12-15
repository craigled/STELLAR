// RPNSTK.C - part 1 of RPN: the stack. MAKE joins RPNSTK.C RPNIO.C RPNMAIN.C into RPN.C (in that order:
// a function must come before the code that calls it), CC compiles it, ASM makes RPN.PRG.

const DEPTH = 16;                               // numbers the stack holds
int stk[DEPTH];
u16 sp = 0;                                     // how many are on it

u16 push(int v) {                               // 1: pushed; 0: the stack is full
    if (sp == DEPTH) return 0;
    stk[sp] = v;
    sp++;
    return 1;
}

int pop() {                                     // the top number (0 if there is none: check sp first)
    if (sp == 0) return 0;
    sp--;
    return stk[sp];
}

int top() {
    if (sp == 0) return 0;
    return stk[sp - 1];
}
