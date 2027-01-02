// Copyright (C) 2026 Craig Ledbetter
// SPDX-License-Identifier: GPL-3.0-or-later
// gen_ltos_apps.mjs - the LTOS page's gallery (web/ltos/apps.json): each program's real screen, captured by booting
// the web card (ltos/ltos-card.bin.gz, from gen_ltos.py) in the web Elf2K under Node and typing what a visitor would.
//
//   node web/build/gen_ltos_apps.mjs              all of them -> web/ltos/apps.json
//   node web/build/gen_ltos_apps.mjs COSMO ...    only these, their screens printed (nothing written)
//
// An entry: name, group, desc (a line or two), run (the lines the page types, each after LTOS's prompt) and shot
// (what is typed for the picture: [keys, Elf2K seconds] pairs; \r Enter, \x1b Esc). The picture is taken after the
// last pair. run is typed by the page; shot only here (a game's picture can be a few moves in).
import { createRequire } from 'module';
import fs from 'fs';
import path from 'path';
const require = createRequire(import.meta.url);
const WEB = path.dirname(path.dirname(new URL(import.meta.url).pathname));
const E = require(WEB + '/js/elf2k.js'), VT = require(WEB + '/js/vt100.js');
const firmware = require(WEB + '/js/firmware-0061-39.js');
const bios = Uint8Array.from(Buffer.from(/LTOS_WEBBIOS = "([^"]+)"/.exec(fs.readFileSync(WEB + '/js/webbios.js', 'utf8'))[1], 'base64'));
const CARD = new Uint8Array(require('zlib').gunzipSync(fs.readFileSync(WEB + '/ltos/ltos-card.bin.gz')));
const CPS = 375000;                                  // the Elf2K's machine cycles a second

const R = '\r', ESC = '\x1b';
const at = (...lines) => lines.map(l => [l + R, 6]);  // lines typed at the prompt, a few seconds each

export const APPS = [
  // ---- games ----
  { name: 'COSMO KID', group: 'Games', run: ['COSMO'],
    desc: 'A platform game: run along the ledges and jump between them, picking up the coins. Arrows or A/D run; Up, W or Space jumps.',
    shot: [['COSMO' + R, 8], [' ', 3], ['xxxxxx', 2], [' ', 1.2]] },
  { name: 'AT-MAN', group: 'Games', run: ['AT-MAN'],
    desc: 'A maze game: clear every dot before the Glitches catch you. A power cell (o) scares them off for a while.',
    shot: [['AT-MAN' + R, 8], [' ', 3], ['\x1b[D', 2], ['\x1b[A', 1.5]] },
  { name: 'DESCEND', group: 'Games', run: ['DESCEND'],
    desc: 'A dungeon crawl: go down level after level, fight what you meet, find gold, potions and the stairs.',
    shot: [['DESCEND' + R, 8], [' ', 3], ['w', 1], ['dddddddddddd', 3], ['dddddd', 2], ['sss', 2], ['dddddd', 2], ['wwwwww', 2]] },
  { name: 'ZPLAY', group: 'Games', run: ['ZPLAY /GAMES/ZORK1'],
    desc: 'Text adventures: Zork I, II and III, Tristam Island and The Library of Horror. Type what you want to do; SAVE keeps your place.',
    shot: [['ZPLAY /GAMES/ZORK1' + R, 20], ['open mailbox' + R, 12], ['read leaflet' + R, 12], ['south' + R, 12]] },
  { name: 'MOONLAND', group: 'Games', run: ['CD /SRC', 'SC MOONLAND', 'MOONLAND'],
    desc: 'Land on the Moon: choose each burn, watch the height, speed and fuel. A Tiny Stellar C program, compiled on the 1802 first.',
    shot: [...at('CD /SRC'), ['SC MOONLAND' + R, 40], ['MOONLAND' + R, 8], ...[10, 20, 30, 40, 25].map(n => [n + R, 3])] },
  { name: 'OXO', group: 'Games', run: ['CD /SRC', 'SC OXO', 'OXO'],
    desc: 'Noughts and crosses against the 1802, which does not lose. Tiny Stellar C, compiled on the card.',
    shot: [...at('CD /SRC'), ['SC OXO' + R, 40], ['OXO' + R, 8], ['5', 4], ['3', 4], ['4', 4]] },
  { name: 'RC BASIC games', group: 'Games', run: ['RCBASIC', 'LOAD "/BASIC/23MATCHE.BAS"', 'RUN'],
    desc: '23 Matches, Blackjack, Slots, Trap, Letters and Werewolves and Wanderer, in Mike Riley\'s Rc/Basic.',
    shot: [['RCBASIC' + R, 6], ['LOAD "/BASIC/23MATCHE.BAS"' + R, 6], ['RUN' + R, 8]] },

  // ---- office ----
  { name: 'CAL', group: 'Office', run: ['CAL'],
    desc: 'The month\'s calendar, today marked, from the clock card. CAL 2027 for a whole year.',
    shot: [['CAL' + R, 6]] },
  { name: 'CONTACTS', group: 'Office', run: ['CONTACTS -r'],
    desc: 'An address book in a plain text file: add, search any field, edit, delete, list in rows.',
    shot: [['CONTACTS -r' + R, 8]] },
  { name: 'LTCALC', group: 'Office', run: ['LTCALC /DOCS/BUDGET'],
    desc: 'A spreadsheet: 256 cells, formulas with SUM, AVG, MAX, decimals; CSV in and out. Copy and paste; Ctrl-D draws the column you are in as bars.',
    shot: [['LTCALC /DOCS/BUDGET' + R, 10]] },
  { name: 'CHART', group: 'Office', run: ['CHART /DOCS/SALES.TXT'],
    desc: 'Bars, or a line, from the numbers in a file: a CSV from LTCALC, or what another command prints.',
    shot: [['CHART /DOCS/SALES.TXT' + R, 8]] },
  { name: 'LTPLAN', group: 'Office', run: ['LTPLAN'],
    desc: 'A planner: projects, their tasks, dates and progress, tied in with TODO.',
    shot: [['LTPLAN' + R, 12]] },
  { name: 'NANO', group: 'Office', run: ['NANO /DOCS/LETTER.TXT'],
    desc: 'A small screen editor: word wrap, find, select with Shift+arrows, cut, copy and paste. ^K shows the keys.',
    shot: [['NANO /DOCS/LETTER.TXT' + R, 10]] },
  { name: 'NOTE', group: 'Office', run: ['NOTE order more CF cards', 'NOTE', 'NOTE -l T'],
    desc: 'Quick notes, each with its date: add one from the prompt, list them all, or those of a day or a range of days.',
    shot: [['NOTE order more CF cards' + R, 8], ['NOTE ring the bank' + R, 8], ['NOTE' + R, 8], ['NOTE -l T' + R, 8]] },
  { name: 'SNAP', group: 'Office', run: ['SNAP LETTER.TXT', 'SNAP -l LETTER.TXT'],
    desc: 'Versions of a document in /DOCS: save one, list them with their dates, put an old one back.',
    shot: [['SNAP LETTER.TXT' + R, 10], ['SNAP LETTER.TXT' + R, 10], ['SNAP -l LETTER.TXT' + R, 10]] },
  { name: 'AGENDA', group: 'Office', run: ['AGENDA'],
    desc: 'Events and the days they are on, a week on the screen: once, weekly, monthly or yearly.',
    shot: [['AGENDA' + R, 10]] },
  { name: 'TODAY', group: 'Office', run: ['TODAY'],
    desc: 'The day on one page: events, tasks due or late, birthdays coming up, and a verse.',
    shot: [['TODAY' + R, 20]] },
  { name: 'TODO', group: 'Office', run: ['TODO'],
    desc: 'A to-do list: due dates, urgent ones first, Space ticks one off; TODO -l week for what is coming.',
    shot: [['TODO' + R, 8]] },

  // ---- programming ----
  { name: 'CC', group: 'Programming', run: ['CD /SRC', 'CC MEMVERSE', 'ASM MEMVERSE', 'MEMVERSE'],
    desc: 'A tiny C compiled to 1802 code on the 1802 itself, then assembled by ASM into a program. Takes a few minutes at Elf2K speed.',
    shot: [...at('CD /SRC'), ['CC MEMVERSE' + R, 90], ['ASM MEMVERSE' + R, 150], ['MEMVERSE' + R, 6]] },
  { name: 'XRAY', group: 'Programming', run: ['XRAY'],
    desc: 'The inside of an 1802 in slow motion: registers, ALU and memory, each instruction explained. Lessons to watch, one where you type the program, or your own code; Space is the next beat.',
    shot: [['XRAY 2' + R, 15], [' ', 4], [' ', 4], [' ', 4], [' ', 4]] },
  { name: 'XRAY -m STELLAR', group: 'Programming', run: ['XRAY -m STELLAR'],
    desc: 'The same slow motion for STELLAR, the virtual machine: its registers, Acc, stack and labels as a program runs. Nine lessons, or your own program.',
    shot: [['XRAY -m STELLAR 3' + R, 15], ...Array(9).fill([R, 2]), ...Array(9).fill([' ', 3])] },
  { name: 'AWK', group: 'Programming', run: ['TYPE /DOCS/SALES.TXT', "AWK '$2 > 90 { print $1, $2 * 2 }' /DOCS/SALES.TXT",
      'AWK \'{ s += $2 } END { print "total", s, "mean", s / NR }\' /DOCS/SALES.TXT'],
    desc: 'The pattern language for text files: fields, patterns, sums, printf. With SED, GREP, SORT and UNIQ.',
    shot: [['TYPE /DOCS/SALES.TXT' + R, 4], ["AWK '$2 > 90 { print $1, $2 * 2 }' /DOCS/SALES.TXT" + R, 8],
      ['AWK \'{ s += $2 } END { print "total", s, "mean", s / NR }\' /DOCS/SALES.TXT' + R, 8]] },
  { name: 'RCBASIC', group: 'Programming', run: ['RCBASIC'],
    desc: 'Rc/Basic Level II: type a numbered line to keep it, RUN it, SAVE it to the card. BYE goes back.',
    shot: [['RCBASIC' + R, 6], ['10 FOR I=1 TO 8: PRINT I*I;" ";: NEXT I' + R, 2], ['20 PRINT: PRINT "SQUARES ON AN 1802"' + R, 2], ['LIST' + R, 3], ['RUN' + R, 6]] },

  // ---- sound ----
  { name: 'PLAY', group: 'Sound', run: ['DIR /MUSIC', 'PLAY -s 3 /MUSIC/ODE'],
    desc: 'Music on the Q line: a tune file of notes played as a square wave. Press Sound above to hear it.',
    shot: [['DIR /MUSIC' + R, 5], ['PLAY -s 3 /MUSIC/ODE' + R, 5]] },
  { name: 'MORSE', group: 'Sound', run: ['MORSE -t'],
    desc: 'Morse code: send a file or typed lines as tones on Q, or read Morse keyed on an EF line.',
    shot: [['MORSE -t' + R, 3], ['CQ CQ DE ELF2K' + R, 20], ['HELLO FROM LTOS' + R, 20]] },

  // ---- system ----
  { name: 'LC', group: 'System', run: ['LC'],
    desc: 'LTOS Commander: two panels of folders and files; copy, move, view, edit, delete with a key.',
    shot: [['LC' + R, 12]] },
  { name: 'TREE', group: 'System', run: ['TREE /'],
    desc: 'The card\'s folders as a tree, with their files and sizes; TREE -f lists every file.',
    shot: [['TREE /' + R, 10]] },
  { name: 'DU', group: 'System', run: ['DU /BIN | CHART -c 1 -n 5'],
    desc: 'How much each folder holds, the biggest first; with CHART, the same as a picture.',
    shot: [['DU /BIN | CHART -c 1 -n 5' + R, 40]] },
  { name: 'CRON', group: 'System', run: ['HELP CRON'],
    desc: 'Jobs at set times, as Unix cron: a tune on the hour, a verse each morning. CRON RUN waits for them.',
    shot: [['HELP CRON' + R, 5]] },
  { name: 'LOG', group: 'System', run: ['LOG ON', 'CAL', 'LOG'],
    desc: 'A log of every program run and each start of LTOS, with the date and time. Once on, it stays on until LOG OFF.',
    shot: [['LOG ON' + R, 25], ['CAL' + R, 5], ['FREE' + R, 20], ['LOG' + R, 8]] },
  { name: 'PRINT', group: 'System', run: ['HELP PRINT'],
    desc: 'Prints a card file on the Mac\'s printer through elf2k-term; PUT, GET, BACKUP and SYNC copy files across.',
    shot: [['HELP PRINT' + R, 5]] },

  // ---- reading ----
  { name: 'MEMVERSE', group: 'Reading', run: ['MEMVERSE'],
    desc: 'A Bible verse to memorise, picked at random and word-wrapped to the screen.',
    shot: [['MEMVERSE' + R, 4]] },
  { name: 'ABOUT.TXT', group: 'Reading', run: ['TYPE /ABOUT.TXT'],
    desc: 'What LTOS is and what it does for an 1802 with a card, a page at a time.',
    shot: [['TYPE /ABOUT.TXT' + R, 5]] },
  { name: 'README.TXT', group: 'Reading', run: ['TYPE /README.TXT'],
    desc: 'This web card\'s own guide: things to type to see LTOS at work.',
    shot: [['TYPE /README.TXT' + R, 5]] },
  { name: 'LICENSE.TXT', group: 'Reading', run: ['TYPE /LICENSE.TXT'],
    desc: 'LTOS is free software under the GNU GPL, version 3 or later.',
    shot: [['TYPE /LICENSE.TXT' + R, 5]] },
];

function capture(app) {
  let out = [];
  const card = E.parseCard(CARD);
  const m = new E.Machine({ bios, firmware, sectors: card.sectors, card: new Map(card.map), onOutput: b => out.push(b) });
  const vt = new VT(null);
  const pump = () => { if (out.length) { vt.write(out); out = []; } };
  const text = () => vt.grid.map(r => r.map(c => c.ch).join('')).join('\n');
  const run = secs => { const n = Math.round(CPS * secs); for (let i = 0; i < n; i += 50000) { m.runCycles(50000); pump(); } };
  for (let i = 0; i < 400 && !/LTOS> $/.test(text().replace(/\s+$/, '') + ' '); i++) run(0.5);
  for (const [k, s] of app.shot) { m.keys(Array.from(k, c => c.charCodeAt(0))); run(s); }
  const rows = vt.grid.map(r => r.map(c => c.ch).join('').replace(/\s+$/, ''));
  const rev = [];
  vt.grid.forEach((r, i) => {
    const sp = []; let s = -1;
    r.forEach((c, j) => { if (c.rev && s < 0) s = j; if (!c.rev && s >= 0) { sp.push([s, j]); s = -1; } });
    if (s >= 0) sp.push([s, 80]);
    if (sp.length) rev.push([i, ...sp]);
  });
  return { rows, rev };
}

const only = process.argv.slice(2).map(s => s.toUpperCase());
const list = only.length ? APPS.filter(a => only.includes(a.name.toUpperCase())) : APPS;
const res = [];
for (const a of list) {
  const shot = capture(a);
  if (only.length) console.log('=== ' + a.name + '\n' + shot.rows.map((r, i) => String(i).padStart(2) + '|' + r).join('\n'));
  else process.stderr.write(a.name + ' ');
  res.push({ name: a.name, group: a.group, desc: a.desc, run: a.run, rows: shot.rows, rev: shot.rev });
}
if (!only.length) {
  fs.writeFileSync(WEB + '/ltos/apps.json', JSON.stringify(res));
  console.error('\nltos/apps.json: ' + res.length + ' programs');
}
