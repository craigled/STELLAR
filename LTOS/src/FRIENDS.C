// FRIENDS.C - a list of friends in /DOCS/FRIENDS.TXT, to show FORM.LIB: menus, boxes, forms and yes/no questions.
//   To make it: CD /SRC, CC FRIENDS, ASM FRIENDS, then FRIENDS.
//
// A box, a menu or a form starts where at(row, column) says, and leaves the cursor on the line below it.

extern "FORM.LIB";                              // (it brings FILE.LIB and STD.LIB too)
extern void cls();                              // clears the screen
extern void at(u16 row, u16 col);               // the place on the screen: 1, 1 is the top left
extern void box(u16 high, u16 wide);            // a box; the place is then inside it
extern u16 menu(u16 items);                     // "One|Two|Three" -> 1, 2 or 3; Esc: 0
extern u16 ask(u16 question);                   // Y: 1, N or Esc: 0
extern void field(u16 label, u16 text, u16 size);       // one line of a form: a text is typed into an array
extern u16 form();                              // shows the fields and lets them be typed in: 1, or Esc: 0
extern u16 waitkey();                           // the next key
extern u16 fappend(u16 name);
extern u16 fputs(u16 text);
extern u16 fclose();

u8 name[31];                                    // 30 characters, and the 0 after the last
u8 phone[17];
u8 town[21];
u8 ln[100];

void add() {
    name[0] = 0;                                // an empty text: only its 0
    phone[0] = 0;
    town[0] = 0;
    at(5, 30);
    box(7, 48);
    field("Name", name, 31);                    // three fields, then form() puts them on the screen
    field("Phone", phone, 17);
    field("Town", town, 21);
    if (!form() || name[0] == 0) return;        // Esc, or no name
    if (!ask("Save this friend?")) return;
    if (!fappend("/DOCS/FRIENDS.TXT")) {         // 0: there is no folder /DOCS
        print("It can't be saved. Press a key.");
        waitkey();
        return;
    }
    fputs(name);
    fputs(", ");
    fputs(phone);
    fputs(", ");
    fputs(town);
    fputs("\r\n");
    fclose();
}

void show() {
    u16 n;
    cls();
    n = 0;
    if (fopen("/DOCS/FRIENDS.TXT"))
        while (fgets(ln) != 65535) { print(ln); print("\r\n"); n++; }
    print("\r\nFriends: "); printu(n);
    print(".  Press a key. ");
    waitkey();
}

void main() {
    u16 choice;
    while (1) {
        cls();
        at(2, 5);
        print("FRIENDS   arrow keys and Enter, or Esc to go back");
        at(5, 5);
        box(5, 22);
        choice = menu("Add a friend|Show them all|Quit");
        if (choice == 1) add();
        if (choice == 2) show();
        if (choice == 0 || choice == 3) break;
    }
    cls();
}
