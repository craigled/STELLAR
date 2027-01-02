// Copyright (C) 2026 Craig Ledbetter
// SPDX-License-Identifier: GPL-3.0-or-later
// websteps.cjs - keys typed into the web Elf2K (../STELLAR/web/js/elf2k.js, the same firmware) under Node, each when
// a text has come: for whole-screen programs (IDE), where webrun.cjs's one command a prompt will not do.
//   node websteps.cjs IN.img OUT.img < steps.json   ->  JSON {"text": all the output, "stuck": the step's text or "", "at": cycles}
// steps: [[wait, keys, secs], ...]: wait - a text the output must show (since the step before's keys) first, then
// keys (a string; \r Enter, \x1b Esc ...) are typed. secs: how long to wait at most (Elf2K seconds; none: 900).
// A wait of '@0.5': that many seconds pass, then the keys (Esc, a pause, a letter: typed by hand).
// A wait of '@reset': the reset button (RAM kept), then the keys. '@power': off and on (RAM empty).
// WEBSTEPS_MORE=1: a space is typed at every '[More]'.
// OUT.img: the card afterwards ("" for none). WEBSTEPS_CLOCK=hh:mm:ss: the clock starts there and runs with the
// Elf2K's cycles (375,000 a second), not the Mac's clock. WEBSTEPS_DATE=yyyy-mm-dd: and that is the day.
// "pos": how much of the text there was when each step's keys were typed (and, last, at the end), with WEBSTEPS_ALL=1.
const fs = require('fs'), path = require('path');
const W = process.env.STELLAR_WEB || path.join(process.env.HOME, 'Projects/STELLAR/web/js/');
const E = require(W + 'elf2k.js');
const firmware = require(W + 'firmware-0061-39.js');
const bios = Uint8Array.from(Buffer.from(/LTOS_WEBBIOS = "([^"]+)"/.exec(fs.readFileSync(W + 'webbios.js', 'utf8'))[1], 'base64'));
const [inImg, outImg] = process.argv.slice(2);
const steps = JSON.parse(fs.readFileSync(0, 'utf8'));
const raw = fs.readFileSync(inImg); const map = [];
for (let l = 0; l < raw.length / 512; l++) { const s = raw.subarray(l * 512, l * 512 + 512); if (s.some(x => x)) map.push([l, new Uint8Array(s)]); }
let all = '', since = 0;
const m = new E.Machine({ bios, firmware, sectors: raw.length / 512, card: new Map(map), onOutput: b => { all += String.fromCharCode(b); } });
const CPS = 375000;
let before = 0;                                                   // the cycles before the last reset
if (process.env.WEBSTEPS_CLOCK) {                                 // the clock from the Elf2K's own cycles, from hh:mm:ss
  const [h, mi, se] = process.env.WEBSTEPS_CLOCK.split(':').map(Number), d = process.env.WEBSTEPS_DATE ? new Date(process.env.WEBSTEPS_DATE + 'T00:00:00') : new Date(); d.setHours(h, mi, se, 0);
  const t0 = d.getTime(), now = Date.now; Date.now = () => t0 + Math.floor((before + m.cpu.cycles) * 1000 / CPS);
}
if (process.env.WEBSTEPS_NOCLOCK) m.cpu.rtc.read = () => 0xFF;         // an Elf2K with no clock
if (process.env.WEBSTEPS_RTC) {                                   // a clock that stands still: its registers 0-11 in hex (seconds ... year, A, register B)
  const r = process.env.WEBSTEPS_RTC.split(' ').map(x => parseInt(x, 16)); m.cpu.rtc.read = n => r[n] || 0;
}
if (process.env.WEBSTEPS_BAD) {                                   // card errors: 'r86 w1234' - reading sector 86 fails, writing 1234
  const bad = new Set(process.env.WEBSTEPS_BAD.split(' ')), p = Object.getPrototypeOf(m.cf), old = p.command;
  p.command = function (v) { old.call(this, v); if ((v === 0x20 || v === 0x30) && bad.has((v === 0x20 ? 'r' : 'w') + this.lba())) this.fail(0x40); };
}
let stuck = ''; const at = [], pos = [];                                // at: when each step's text had come (cycles)
for (const [wait, keys, secs] of steps) {
  if (/^@[\d.]+$/.test(wait)) {                                  // '@0.5': half a second passes, then the keys
    m.runCycles(Math.round(CPS * Number(wait.slice(1)))); since = all.length; pos.push(since); m.keys(Array.from(keys, ch => ch.charCodeAt(0))); continue;
  }
  if (wait === '@reset' || wait === '@power') {
    const ram = m.M.slice(0, 0x8000); before += m.cpu.cycles; m.reset(); if (wait === '@reset') m.M.set(ram, 0);
    since = all.length; pos.push(since); m.keys(Array.from(keys, ch => ch.charCodeAt(0))); continue;
  }
  let t = 0; const lim = (secs || 900) * CPS;
  let more = since;                                               // WEBSTEPS_MORE: a space for each '[More]' on the way
  while (all.indexOf(wait, since) < 0 && t < lim) {
    m.runCycles(5000); t += 5000;
    if (process.env.WEBSTEPS_MORE && all.indexOf('[More]', more) >= 0) { more = all.indexOf('[More]', more) + 6; m.keys([32]); }
  }
  const k = all.indexOf(wait, since);
  if (k < 0) { stuck = wait; break; }
  since = k + wait.length; at.push(m.cpu.cycles); pos.push(all.length);
  m.keys(Array.from(keys, ch => ch.charCodeAt(0)));
}
if (!stuck) m.runCycles(CPS);                                     // a second more, for the last keys' work
pos.push(all.length);
if (outImg) {
  const out = Buffer.alloc(raw.length);
  for (const [l, s] of m.cf.disk) Buffer.from(s).copy(out, l * 512);
  fs.writeFileSync(outImg, out);
}
const c = m.cpu;
if (!process.env.WEBSTEPS_ALL) all = all.split('Starting up...\r').join('').replace(/(^|[^ ]) {14}\r(?!\n)/g, '$1');   // startup.inc
process.stdout.write(JSON.stringify({ text: all, stuck, at, pos, cpu: stuck ? { P: c.P, X: c.X, R: Array.from(c.R), idle: !m.runCycles(10) } : null }));
