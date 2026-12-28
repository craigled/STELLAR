// CLS.C - LTOS's CLS command written in C: it clears the screen.
//   CD /SRC, CC CLS, ASM CLS, then CLS (in /SRC this one is found first; LTOS's own is CLS.PRG in /BIN).
//
// The terminal does the work. It is sent two codes, each of them Esc (\e in C), [ and a few characters:
//   \e[2J   clears the screen
//   \e[H    puts the cursor at the top left

void main() {
    print("\e[2J\e[H");
}
