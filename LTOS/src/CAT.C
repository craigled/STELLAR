// CAT.C - LTOS's CAT command written in C: it shows files one after another, without stopping.
//   CAT A.TXT                   shows it
//   CAT A.TXT B.TXT > C.TXT     joins the two, into C.TXT
//   To make it: CD /SRC, CC CAT, ASM CAT.
//
// LTOS's own CAT also takes patterns, as CAT *.TXT. This one needs each name in full.

extern "STD.LIB";                               // for exit(): how it went, for scripts
extern void exit(u16 n);

u8 ln[256];                                     // what was typed after CAT
u8 name[80];                                    // one name out of it
u16 at;                                         // the place in ln that is read next

u16 word() {                                    // the next word in ln -> name; its length (0: no more)
    u16 n;
    n = 0;
    while (ln[at] == ' ') at++;
    while (ln[at] > ' ') {                      // up to a space, or the 0 at the end
        if (n < 79) { name[n] = ln[at]; n++; }
        at++;
    }
    name[n] = 0;                                // a text ends with a 0
    return n;
}

void main() {
    u16 c, bad;
    if (!args(ln)) { print("Usage: CAT names\r\n"); exit(1); }
    at = 0;
    bad = 0;
    while (word()) {
        if (fopen(name)) {
            while (1) {                         // byte after byte, until 65535: the end of the file
                c = fgetc();
                if (c == 65535) break;
                putc(c);
            }
        }
        else { print("There is no "); print(name); print("\r\n"); bad = 1; }
    }
    exit(bad);                                  // $? in a script: 0 all right, 1 not
}
