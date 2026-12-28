// ECHO.C - LTOS's ECHO command written in C: ECHO words shows the words.
//   ECHO Hello     there        Hello there       (one space between words)
//   ECHO "Hello     there"      Hello     there   (quotes keep the spaces)
//   ECHO -n Hello               the same, and stays on the line
//   To make it: CD /SRC, CC ECHO, ASM ECHO.
//
// ECHO Hello > A.TXT works too: LTOS puts what a program prints into the file, and the program need do nothing.

u8 ln[256];                                     // what was typed after ECHO

void main() {
    u16 i, c, quote, gap, stay;
    args(ln);
    i = 0;
    while (ln[i] == ' ') i++;
    stay = 0;                                   // 1: -n was typed
    if (ln[i] == '-' && (ln[i + 1] == 'n' || ln[i + 1] == 'N') && ln[i + 2] <= ' ') {
        stay = 1;
        i = i + 2;
        while (ln[i] == ' ') i++;
    }
    quote = 0;                                  // the quote we are inside of, ' or " (0: none)
    gap = 0;                                    // 1: spaces were passed, and one of them is to be shown
    while (ln[i]) {                             // until the 0 at the end of the line
        c = ln[i];
        i++;
        if (quote) {
            if (c == quote) quote = 0;          // the closing one
            else putc(c);
        }
        else if (c == ' ') gap = 1;
        else {
            if (gap) { putc(' '); gap = 0; }    // (spaces at the line's end are never shown)
            if (c == '"' || c == '\'') quote = c;
            else putc(c);
        }
    }
    if (!stay) print("\r\n");
}
