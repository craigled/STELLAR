// NOTE.C - notes kept in a file, to show how a program writes one (FILE.LIB).
//   NOTE buy milk    adds a line to /NOTES.TXT, with the date
//   NOTE             shows the notes, numbered
extern "FILE.LIB";
extern u16 fappend(u16 name);
extern u16 fputc(u16 c);
extern u16 fputs(u16 text);
extern u16 fputu(u16 n);
extern u16 fclose();

u8 ln[256];

void two(u16 n) {                               // 5 -> 05, into the file
    if (n < 10) fputc('0');
    fputu(n);
}

void add() {
    if (!fappend("/NOTES.TXT")) { print("/NOTES.TXT can't be opened.\r\n"); return; }
    if (rtc(7)) {                               // is there a clock?
        fputu(rtc(6)); fputc('-'); two(rtc(5)); fputc('-'); two(rtc(4));
        fputs("  ");
    }
    fputs(ln);
    fputs("\r\n");
    if (fclose()) print("Saved.\r\n");          // 0: LTOS has said why
}

void show() {
    u16 n;
    if (!fopen("/NOTES.TXT")) { print("No notes yet. To add one: NOTE buy milk\r\n"); return; }
    for (n = 1; fgets(ln) != 65535; n++) {
        printu(n); print(". "); print(ln); print("\r\n");
    }
}

void main() {
    if (args(ln)) add(); else show();
}
