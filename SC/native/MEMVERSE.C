// MEMVERSE.C - a random verse from /BIBLE/MEMVERSE.TXT, wrapped at the words. Each line of the file is a verse.
// On LTOS: CC MEMVERSE makes MEMVERSE.ASM, ASM MEMVERSE makes MEMVERSE.PRG, and MEMVERSE runs it.

const WIDTH = 76;                               // columns of text
u8 line[300];                                   // a line of the file

void out(u16 c) {                               // a character; a UTF-8 one (the file's long dashes) as '-'
    if (c < 0x80) putc(c);
    else if (c >= 0xC0) putc('-');              // (its later bytes, $80-$BF, print nothing)
}

void show() {                                   // the line, a word at a time: a new line when the next word
    u16 i, j, w, col;                           //  would go past WIDTH
    i = 0; col = 0;
    while (1) {
        while (line[i] == ' ') i++;             // the spaces between the words
        if (line[i] == 0) break;
        j = i; w = 0;                           // the word: line[i] up to line[j], w columns wide
        while (line[j] != 0 && line[j] != ' ') {
            if ((line[j] & 0xC0) != 0x80) w++;
            j++;
        }
        if (col != 0) {
            if (col + 1 + w > WIDTH) { print("\r\n"); col = 0; }
            else { putc(' '); col++; }
        }
        while (i != j) { out(line[i]); i++; }
        col += w;
    }
    print("\r\n");
}

void main() {
    u16 n, pick;
    if (!fopen("/BIBLE/MEMVERSE.TXT")) { print("There is no /BIBLE/MEMVERSE.TXT.\r\n"); return; }
    n = 0;
    while (fgets(line) != 65535) if (line[0]) n++;      // count the verses (a blank line is not one)
    if (n == 0) { print("There are no verses in /BIBLE/MEMVERSE.TXT.\r\n"); return; }
    pick = (rtc(0) + rtc(1) * 60) % n;                  // the clock's seconds and minutes pick one
    fopen("/BIBLE/MEMVERSE.TXT");                       // from the start again, to that verse
    while (1) {
        fgets(line);
        if (line[0]) { if (pick == 0) break; pick--; }
    }
    print("\r\n");
    show();
    print("\r\n");
}
