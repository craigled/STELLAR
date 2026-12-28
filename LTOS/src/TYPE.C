// TYPE.C - LTOS's TYPE command written in C: it shows a text file, a screen at a time.
//   TYPE README.TXT             a key goes on, Q or Esc stops
//   To make it: CD /SRC, CC TYPE, ASM TYPE.
//
// It counts the lines on the screen. A line longer than 80 characters takes more than one of them.

extern "STD.LIB";
extern u16 peek(u16 a);                         // the byte at an address
extern void exit(u16 n);

const PAGE = 22;                                // lines, then it stops
const TOFILE = 0x033E;                          // LTOS keeps a 0 here when the output goes to the screen
u8 name[256];
u8 ln[256];

u16 waitkey() {                                 // the next key, not shown (getc() would show it)
    u16 c;
    while (1) { c = key(); if (c) return c; }
}

void main() {
    u16 len, rows, used, k;
    if (!args(name)) { print("Usage: TYPE name\r\n"); exit(1); }
    if (!fopen(name)) { print("There is no "); print(name); print("\r\n"); exit(1); }
    used = 0;                                   // the lines of this screen that are full
    while (1) {
        len = fgets(ln);                        // the next line: its length, or 65535 at the end
        if (len == 65535) return;
        rows = 1;
        if (len > 80) rows = (len + 79) / 80;
        if (used + rows > PAGE && peek(TOFILE) == 0) {
            print("-- more: a key goes on, Q stops --");
            k = waitkey();
            print("\r\e[K");                    // back to the start of the line, and rub it out
            if (k == 'q' || k == 'Q' || k == 27) return;
            used = 0;
        }
        print(ln);
        print("\r\n");
        used = used + rows;
    }
}
