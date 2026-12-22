// TOOLBOX.C - number tools behind a menu, to show a program in parts (overlay n).
//   CC TOOLBOX, ASM TOOLBOX, then run TOOLBOX.
// overlay 1 and overlay 2 before a function put it in TOOLBOX1.OVL or TOOLBOX2.OVL.
// Only one part is in memory at a time: it is read when one of its functions is
// called. main() and what every part uses (nl, number) stay in TOOLBOX.PRG.

void nl() { print("\r\n"); }

int number() {                          // a whole number typed, as 25 or -7
    int n; u16 k, neg;
    n = 0; neg = 0;
    while (1) {
        k = getc();
        if (k == 13) break;
        if (k == '-') neg = 1;
        if (k >= '0' && k <= '9') n = n * 10 + (k - '0');
    }
    nl();
    if (neg) return -n;
    return n;
}

// ---- part 1: a number looked at in other ways
overlay 1 void hexdigit(u16 d) {
    if (d < 10) putc('0' + d); else putc('A' + d - 10);
}

overlay 1 void bases(u16 n) {
    u16 i;
    print("hex ");
    hexdigit(n >> 12); hexdigit(n >> 8 & 15); hexdigit(n >> 4 & 15); hexdigit(n & 15);
    print("  binary ");
    for (i = 0; i < 16; i++) { putc('0' + (n >> 15)); n = n << 1; }
    nl();
}

overlay 1 void factors(u16 n) {
    u16 d;
    printu(n); print(" =");
    for (d = 2; d <= n / d; d++)
        while (n % d == 0 && n > d) { putc(' '); printu(d); print(" x"); n = n / d; }
    putc(' '); printu(n); nl();
}

// ---- part 2: measures
overlay 2 void heat(int c) {
    printi(c); print(" C = "); printi(c * 9 / 5 + 32); print(" F"); nl();
}

overlay 2 void miles(u16 m) {           // up to 4,000: 65535 is the biggest number
    printu(m); print(" miles = "); printu(m * 16 / 10 + m / 107); print(" km"); nl();
}

void main() {
    u16 k; int n;
    while (1) {
        print("\r\nB bases  F factors  C celsius  M miles  Q quit: ");
        k = getc(); nl();
        if (k >= 'a') k = k - 32;
        if (k == 'Q' || k == 27) return;
        if (k == 'B' || k == 'F' || k == 'C' || k == 'M') {
            print("Number: "); n = number();
            if (k == 'B') bases(n);
            if (k == 'F') factors(n);
            if (k == 'C') heat(n);
            if (k == 'M') miles(n);
        }
    }
}
