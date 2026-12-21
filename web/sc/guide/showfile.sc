u8 line[81];                    // a line: up to 80 characters and the 0
u8 name[13];                    // a file's name: up to 12 and the 0

void main() {
    u16 n;
    if (!fopen()) {
        print("Type a file's name after SHOWFILE\r\n");
        return;
    }
    fname(name);
    print("-- "); print(name); print(" --\r\n");
    n = 0;
    while (fgets(line) != 65535) {
        n++;
        printu(n); print(". "); print(line); print("\r\n");
    }
}
