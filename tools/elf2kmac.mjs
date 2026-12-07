#!/usr/bin/env node
// Copyright (C) 2026 Craig Ledbetter
// SPDX-License-Identifier: GPL-3.0-or-later
//
// tools/elf2kmac.mjs - LTOS's own programs, run in Terminal on a Mac (or Linux): the web demo's Elf2K (web/js/elf2k.js,
// the same 1802 code as the real one) with its serial port joined to this terminal, booting from a card image here.
//
//   node tools/elf2kmac.mjs                     the LTOS prompt (Ctrl-] leaves, back to the Mac)
//   node tools/elf2kmac.mjs LTPLAN XMAS         that one command, then back to the Mac when it ends
//   options: --card FILE   the card image (default ~/Elf2K-Mac/card.img: a raw LTOS card, as Emma 02's)
//            --speed N     N times the Elf2K (3 MHz) - default 20; 0: as fast as this Mac goes
//   At the LTOS prompt, CPU 25% runs at a quarter of that speed and CPU 100% at all of it (web/js/ltos-host.js).
//
// Everything the program writes goes straight into the card image (a sector at a time, as it is written), so
// nothing is lost if Terminal is closed. The Mac's clock is the Elf2K's clock.
import { readFileSync, openSync, writeSync, fstatSync, existsSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { homedir } from 'node:os';

const require = createRequire(import.meta.url);
const HERE = dirname(fileURLToPath(import.meta.url));
const JS = join(HERE, '..', 'web', 'js');
const E = require(join(JS, 'elf2k.js'));
const LtosHost = require(join(JS, 'ltos-host.js'));
const firmware = require(join(JS, 'firmware-0061-37.js'));
const bios = Uint8Array.from(Buffer.from(/LTOS_WEBBIOS = "([^"]+)"/.exec(readFileSync(join(JS, 'webbios.js'), 'utf8'))[1], 'base64'));

// ---- the command line
const args = process.argv.slice(2);
let cardPath = join(homedir(), 'Elf2K-Mac', 'card.img'), speed = 20;
const words = [];
for (let i = 0; i < args.length; i++) {
  if (args[i] === '--card') cardPath = args[++i];
  else if (args[i] === '--speed') speed = Number(args[++i]);
  else words.push(args[i]);
}
const command = words.join(' ');
if (!existsSync(cardPath)) {
  console.error(`No card image at ${cardPath}.\nMake one first (a copy of an Emma 02 card, or the Elf2K's card fetched to the Mac).`);
  process.exit(1);
}

// ---- the card: read whole, every sector written goes back into the file at once
const fd = openSync(cardPath, 'r+');
const size = fstatSync(fd).size, sectors = Math.floor(size / 512);
const img = readFileSync(cardPath);
class Card extends Map {
  set(lba, data) {
    super.set(lba, data);
    if (lba < sectors) writeSync(fd, data, 0, 512, lba * 512);
    return this;
  }
}
const map = new Card();
for (let l = 0; l < sectors; l++) {
  const s = img.subarray(l * 512, l * 512 + 512);
  if (s.some(b => b)) Map.prototype.set.call(map, l, Uint8Array.from(s));
}

// ---- the terminal: what the 1802 sends goes to stdout; the keys typed here go to its UART
const out = [];
const TTY = process.stdout.isTTY;          // into a file or a pipe: Mac line ends (LF), no screen codes at the end
process.stdout.on('error', () => process.exit(0));      // (piped into head and such: it stopped reading)
const write = process.stdout.write.bind(process.stdout);
process.stdout.write = d => write(TTY ? d : Buffer.from(Buffer.from(d).toString('latin1').replace(/\r/g, ''), 'latin1'));
const m = new E.Machine({ bios, firmware, sectors, card: map, onOutput: b => out.push(b) });
// CPU n% at the LTOS prompt (LTOS/cpu.asm): the pace below times host.percent / 100 (web/js/ltos-host.js)
const host = LtosHost({
  keys: k => m.keys(k),
  say: t => process.stdout.write('\r\n' + t + '\r\n'),
  clock: () => speed > 0 ? (speed === 1 ? 'Elf2K' : speed + 'x') : null,
  unpaced: 'CPU: elf2k is running unpaced (--speed 0) - start it with --speed N to set a speed.',
});
let shown = command ? 'boot' : 'all';      // boot: nothing shown until the command runs; then all; done: leaving
let text = '';                             // (one command: the recent output, to see the prompt)
function flush() {
  if (!out.length) return;
  const seen = host.filter(out); out.length = 0;
  if (!seen.length) return;
  const b = Buffer.from(seen);
  if (shown === 'all' && !command) { process.stdout.write(b); return; }
  text += b.toString('latin1');
  if (shown === 'boot') {
    text = text.slice(-200);
    if (text.endsWith('LTOS> ')) { shown = 'typed'; text = ''; m.keys(Buffer.from(command + '\r', 'latin1')); }
    return;
  }
  let piece = b.toString('latin1');
  if (shown === 'typed') {                 // the command echoed: shown from the line after it
    const i = text.indexOf('\n');
    if (i < 0) return;
    shown = 'all'; piece = text.slice(i + 1); text = piece;   // (its answer, even the prompt, may be in this piece too)
  }
  // the command's own output: all of it, until LTOS's prompt comes back (that is held back, then we leave).
  // The end of a piece that could be the prompt's start waits for the next piece.
  // The prompt names the folder when it is not the root: "LTOS> ", "LTOS /MAN> " (after CD).
  const t = held + piece; held = '';
  text = text.slice(-200);
  const p = text.match(PROMPT);
  if (p) {
    process.stdout.write(Buffer.from(t.slice(0, Math.max(0, t.length - p[1].length)), 'latin1'));
    if (/^cd\b/i.test(command)) process.stderr.write('(Each lt starts LTOS afresh at the root, so a CD lasts only that one\n' +
      ' command. Use full paths (lt dir /MAN), or lt alone for an LTOS session where CD stays.)\n');
    leave(0);
  }
  const nl = t.lastIndexOf('\n'), tail = t.slice(nl + 1);
  if (PROMPT_START.test(tail)) held = tail;
  process.stdout.write(Buffer.from(held ? t.slice(0, nl + 1) : t, 'latin1'));
}
let held = '';
const PROMPT = /(?:^|\n)(LTOS(?: [^\r\n>]*)?> )$/;
const PROMPT_START = /^(L|LT|LTO|LTOS|LTOS [^\r\n>]*|LTOS(?: [^\r\n>]*)?>)$/;   // what could still become the prompt

function leave(code) {
  shown = 'done';
  if (process.stdin.isTTY) process.stdin.setRawMode(false);
  if (TTY) process.stdout.write('\x1b[0m\x1b[?25h');          // plain text and the cursor back, whatever the program left
  process.exit(code);
}

if (process.stdin.isTTY) process.stdin.setRawMode(true);
process.stdin.on('data', d => {
  const k = [];
  for (let i = 0; i < d.length; i++) {
    const c = d[i];
    if (c === 0x1D) { if (!command) process.stdout.write('\r\n'); leave(0); }    // Ctrl-]: back to the Mac
    if (c === 0x7F) k.push(0x08);                    // the Mac's Backspace is DEL; LTOS's is BS
    else if (c === 0x1B && d[i + 1] === 0x4F && d[i + 2] >= 0x41 && d[i + 2] <= 0x48) { k.push(0x1B, 0x5B, d[i + 2]); i += 2; }
    else k.push(c);
  }
  if (shown !== 'boot' && shown !== 'typed') m.keys(k);
});
process.stdin.on('end', () => { if (!command) leave(0); });   // (keys from a pipe, all sent: the prompt alone ends)

// ---- run: a slice every few milliseconds, as many machine cycles as the speed allows (0: a fixed, large slice)
const CPS = 375000;                       // the Elf2K's machine cycles a second (3 MHz)
let last = Date.now();
function tick() {
  const now = Date.now(), dt = Math.min(now - last, 50); last = now;
  let ok = true;
  if (speed > 0) ok = m.runCycles(Math.max(1, Math.round(CPS * speed * host.percent / 100 * dt / 1000)));
  else for (let i = 0; i < 20 && ok; i++) { ok = m.run(20000); flush(); }   // (unpaced: CPU's request answered in time)
  flush();
  if (!ok) { process.stdout.write('\r\n(the 1802 stopped)\r\n'); leave(1); }
  setTimeout(tick, 4);
}
tick();
