// RPNIO.C - part 2 of RPN: reading a line typed, and showing the stack.

u8 ln[64];                                      // the line typed, 0 at its end

u16 readln() {                                  // a line from the keyboard into ln (echoed; Backspace
    u16 n = 0;                                  //  rubs out) -> its length
    u16 c;
    while (1) {
        c = key();                              // (0: none yet; getc would show it too)
        if (c == 13) break;
        if (c == 8 || c == 127) {
            if (n != 0) { n--; print("\b \b"); }
        } else if (c >= 32 && n < 63) {
            ln[n] = c;
            n++;
            putc(c);
        }
    }
    ln[n] = 0;
    print("\r\n");
    return n;
}

void showstk() {                                // the stack, bottom first: [ 3 -4 12 ]
    u16 i;
    print("[ ");
    for (i = 0; i < sp; i++) { printi(stk[i]); putc(' '); }
    print("]\r\n");
}
