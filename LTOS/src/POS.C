// POS.C - LTOS's POS command written in C: POS x y puts the cursor at column x, row y.
//   POS 1 1 is the top left corner, POS 80 24 the bottom right.
//   To make it: CD /SRC, CC POS, ASM POS.
//
// It shows how to read numbers from what was typed after the program's name.

u8 ln[256];                                     // what was typed after POS
u16 at;                                         // the place in ln that is read next

u16 number() {                                  // the next number in ln; 0: there is none
    u16 n;
    n = 0;
    while (ln[at] == ' ') at++;                 // the spaces before it
    while (ln[at] >= '0' && ln[at] <= '9') {    // each digit: the number so far x 10, and the digit added
        n = n * 10 + ln[at] - '0';
        at++;
    }
    return n;
}

void main() {
    u16 x, y;
    args(ln);                                   // ln = the line, a 0 after its last character
    at = 0;
    x = number();
    y = number();
    if (x == 0 || y == 0) { print("Usage: POS x y   (1 1: the top left)\r\n"); return; }
    print("\e["); printu(y); putc(';'); printu(x); putc('H');       // the terminal's code: the row comes first
}
