// Copyright (C) 2026 Craig Ledbetter
// SPDX-License-Identifier: GPL-3.0-or-later
// webrun.cjs - LTOS commands on a card image in the web Elf2K (../STELLAR/web/js/elf2k.js, the same firmware), run
// under Node: many times faster than the Python simulator, for tests whose programs read a lot (SEARCH).
//   node webrun.cjs IN.img OUT.img < commands.json   ->  JSON {"command": [its lines], ..., "_stuck": "..."}
// WEBRUN_CLOCK=02: a clock that stands still, all 0s, and can be set; the number is its register B (4: binary, 2: 24-hour).
// Each command is typed at LTOS> once the one before has finished; at a "-- more" pause a space is pressed. The
// pause line and the spaces that rub it out are taken out of the lines. OUT.img: the card afterwards ("" for none).
const fs = require('fs'), path = require('path');
const W = process.env.STELLAR_WEB || path.join(process.env.HOME, 'Projects/STELLAR/web/js/');
const E = require(W + 'elf2k.js');
const firmware = require(W + 'firmware-0061-37.js');
const bios = Uint8Array.from(Buffer.from(/LTOS_WEBBIOS = "([^"]+)"/.exec(fs.readFileSync(W + 'webbios.js', 'utf8'))[1], 'base64'));
const [inImg, outImg] = process.argv.slice(2);
const cmds = JSON.parse(fs.readFileSync(0, 'utf8'));
const raw = fs.readFileSync(inImg); const map = [];
for (let l = 0; l < raw.length / 512; l++) { const s = raw.subarray(l * 512, l * 512 + 512); if (s.some(x => x)) map.push([l, new Uint8Array(s)]); }
let txt = '';
const m = new E.Machine({ bios, firmware, sectors: raw.length / 512, card: new Map(map), onOutput: b => { txt += String.fromCharCode(b); } });
if (process.env.WEBRUN_CLOCK) {                                   // a clock that stands still and can be set: register B in hex
  const r = new Uint8Array(128), old = m.cpu.io_out[3], sel = m.cpu.io_out[2]; r[0x0A] = 0x20; r[0x0B] = parseInt(process.env.WEBRUN_CLOCK, 16);
  m.cpu.rtc = { read: n => r[n], write: (n, v) => { r[n] = v; } };
  m.cpu.io_out[3] = { push: v => { if (sel[0] & 0x80) r[sel[0] & 0x7F] = v; else old.push(v); } };
}
const MORE = '-- more: a key goes on, Q stops --';
const CPS = 375000;
function until(re, secs, pause) {
  let t = 0;
  while (t < secs * CPS) {
    if (re.test(txt)) return true;
    if (pause && txt.endsWith(MORE)) { m.keys([0x20]); txt += '\u0001'; }       // (marked: pressed once)
    m.runCycles(5000); t += 5000;
  }
  return re.test(txt);
}
const count = {}; let reads = 0;                      // WEBRUN_COUNT=1: "_count": {command: [sectors read, pauses]}
const cmd0 = m.cf.command; m.cf.command = function (v) { if (v === 0x20) reads++; return cmd0.call(this, v); };
const got = {};
if (!until(/LTOS> $/, 300)) got._stuck = 'no prompt after booting';
for (const c of cmds) {
  if (got._stuck) break;
  txt = ''; reads = 0;
  m.keys(Array.from(c + '\r', ch => ch.charCodeAt(0)));
  if (!until(/[\n\r]LTOS (\/\S*)?> $|[\n\r]LTOS> $/, 900, true)) { got._stuck = c; }     // (\r: after a pause at the very end, rubbed out)
  count[c] = [reads, txt.split(MORE + '\u0001').length - 1];
  txt = txt.split('Starting up...\r').join('').replace(/(^|[^ ]) {14}\r(?!\n)/g, '$1');   // (startup.inc)
  let t = txt.replace(/-- more: a key goes on, Q stops --\u0001[^\r]?\r( {30,40}\r|\x1b\[K)/g, '').replace(/\r/g, '');    // (a pause: rubbed out)
  t = t.split(MORE + '\u0001').join('\u0002');                   // the pause; then the key's echo and the rub-out
  t = t.replace(/\u0002. {35}/g, '');
  const lines = t.split('\n');
  got[c] = lines.slice(1, got._stuck ? lines.length : -1);         // after the command's echo, before the prompt
}
if (process.env.WEBRUN_COUNT) got._count = count;
if (outImg) {
  const out = Buffer.alloc(raw.length);
  for (const [l, s] of m.cf.disk) Buffer.from(s).copy(out, l * 512);
  fs.writeFileSync(outImg, out);
}
process.stdout.write(JSON.stringify(got));
