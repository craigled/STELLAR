void main() {
    u16 n;
    n = 0;
    if (fopen()) {
        while (fgetc() != 65535) n++;
    }
    printu(n); print(" bytes\r\n");
}
