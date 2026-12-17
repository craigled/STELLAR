// Copyright (C) 2026 Craig Ledbetter
// SPDX-License-Identifier: GPL-3.0-or-later
// webrun.cjs - LTOS commands on a card image in the web Elf2K (../STELLAR/web/js/elf2k.js, the same firmware), run
// under Node: many times faster than the Python simulator, for tests whose programs read a lot (SEARCH).
//   node webrun.cjs IN.img OUT.img < commands.json   ->  JSON {"command": [its lines], ..., "_stuck": "..."}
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
const got = {};
if (!until(/LTOS> $/, 300)) got._stuck = 'no prompt after booting';
for (const c of cmds) {
  if (got._stuck) break;
  txt = '';
  m.keys(Array.from(c + '\r', ch => ch.charCodeAt(0)));
  if (!until(/[\n\r]LTOS> $/, 900, true)) { got._stuck = c; }     // (\r: after a pause at the very end, rubbed out)
  let t = txt.replace(/\r/g, '');
  t = t.split(MORE + '\u0001').join('\u0002');                   // the pause; then the key's echo and the rub-out
  t = t.replace(/\u0002. {35}/g, '');
  const lines = t.split('\n');
  got[c] = lines.slice(1, got._stuck ? lines.length : -1);         // after the command's echo, before the prompt
}
if (outImg) {
  const out = Buffer.alloc(raw.length);
  for (const [l, s] of m.cf.disk) Buffer.from(s).copy(out, l * 512);
  fs.writeFileSync(outImg, out);
}
process.stdout.write(JSON.stringify(got));
