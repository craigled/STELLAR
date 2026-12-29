// Copyright (C) 2026 Craig Ledbetter
// SPDX-License-Identifier: GPL-3.0-or-later
// starttime.cjs - how long programs take to show something, in Elf2K seconds, in the web Elf2K under Node.
//   node starttime.cjs CARD.img < [[before, command], ...] (JSON)  -> JSON [{cmd, first, full, text, all}, ...]
// before: a command typed first ("" none; "CD /SRC"). first: from Enter to the first character that can be seen (escape
// codes, spaces and new lines do not count); full: to the last output before the program waited 4 seconds (STARTTIME_QUIET=n:
// n seconds). all: everything it put out.
const fs = require('fs'), path = require('path');
const W = process.env.STELLAR_WEB || path.join(process.env.HOME, 'Projects/STELLAR/web/js/');
const E = require(W + 'elf2k.js'), firmware = require(W + 'firmware-0061-37.js');
const bios = Uint8Array.from(Buffer.from(/LTOS_WEBBIOS = "([^"]+)"/.exec(fs.readFileSync(W + 'webbios.js', 'utf8'))[1], 'base64'));
const raw = fs.readFileSync(process.argv[2]), CPS = 375000, QUIET = Number(process.env.STARTTIME_QUIET || 4), map = [];
for (let l = 0; l < raw.length / 512; l++) { const s = raw.subarray(l * 512, l * 512 + 512); if (s.some(x => x)) map.push([l, s]); }
const res = [];
for (const [before, cmd] of JSON.parse(fs.readFileSync(0, 'utf8'))) {
  let out = []; let m;
  m = new E.Machine({ bios, firmware, sectors: raw.length / 512, card: new Map(map.map(([l, s]) => [l, new Uint8Array(s)])), onOutput: b => out.push([m.cpu.cycles, b]) });
  const text = a => a.map(x => String.fromCharCode(x[1])).join('');
  const prompt = lim => { let t = 0; while (!/LTOS[^\r\n>]*> $/.test(text(out.slice(-90))) && t < lim * CPS) { m.runCycles(5000); t += 5000; } };
  const type = c => { m.keys(Array.from(c, ch => ch.charCodeAt(0))); };
  prompt(60); m.runCycles(CPS / 2);
  if (before) { out = []; type(before + '\r'); m.runCycles(CPS / 2); prompt(60); }
  out = []; type(cmd); m.runCycles(CPS); out = []; type('\r'); const t0 = m.cpu.cycles;
  let first = null, last = t0, n = 0, esc = 0, at = 0;
  while (m.cpu.cycles - t0 < 120 * CPS) {
    m.runCycles(2500);
    for (; n < out.length; n++) {
      const [c, b] = out[n]; last = c;
      if (esc) { if (b === 0x5b && esc === 1) esc = 2; else if (b >= 0x40) esc = 0; continue; }
      if (b === 27) { esc = 1; continue; }
      if (b > 32 && first === null) { first = c; at = n; }
    }
    if (first !== null && m.cpu.cycles - last > QUIET * CPS) break;
  }
  res.push({ cmd: (before ? before + '; ' : '') + cmd, first: first === null ? null : (first - t0) / CPS, full: (last - t0) / CPS, text: text(out.slice(at, at + 60)).replace(/\x1b\[[0-9;?]*[A-Za-z]/g, '').trim(), all: text(out) });
}
process.stdout.write(JSON.stringify(res));
