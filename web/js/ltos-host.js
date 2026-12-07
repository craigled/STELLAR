// Copyright (C) 2026 Craig Ledbetter
// SPDX-License-Identifier: GPL-3.0-or-later
// ltos-host.js - the emulator's half of LTOS's CPU command (LTOS/cpu.asm, hostq.inc), for the LTOS page and for
// elf2k on the Mac (tools/elf2kmac.mjs).
//
// CPU n% asks for its speed with an APC the screen never shows: ESC _ LTOS;CPU;words ESC \. filter() takes the
// 1802's output, keeps the APC off the screen, and answers on the UART the way elf2k-term does:
//   ACK, then a line for LTOS to run - here an ECHO saying what the speed is now - and CR. hostq echoes each
//   character back; those echoes are dropped here too, so only ECHO's own line is seen.
//   NAK: refused (the reason written on the screen first); the command's exit status is 1.
// Other requests (PRINT, PUT ...: elf2k-term's) get no answer, so their programs say "No Mac terminal".
//
//   var host = LtosHost({ keys: function (bytes) {...},   the 1802's UART input
//                         say: function (text) {...},      a line for the screen (CR LF added)
//                         clock: function () {...} });     the clock setting's name ('Elf2K', '10×' ...), or null
//                                                          when it is not paced (a percentage of it means nothing)
//                         unpaced: '...',                  (optional) what to say then
//                         changed: function (n) {...} })   (optional) told the new percentage
//   shown = host.filter(bytes)     -> the bytes for the screen (an array of numbers)
//   host.percent                   -> the speed now, 1..100; the emulator multiplies its pace by percent / 100
//   host.reset()                   -> back to 100% (a new clock chosen)
//
// Browser + Node.
(function (root, factory) {
  var api = factory();
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  if (typeof window !== 'undefined') window.LtosHost = api;
})(this, function () {
  'use strict';
  var ESC = 0x1B, ACK = 0x06, NAK = 0x15;

  return function LtosHost(o) {
    var host = { percent: 100 };
    var pend = [];          // output held back: maybe the start of an APC
    var drop = 0;           // the answer's echoes still to come (dropped)

    function answer(line) {
      var k = [ACK];
      for (var i = 0; i < line.length; i++) k.push(line.charCodeAt(i) & 0xFF);
      k.push(13);
      drop = line.length + 1;               // hostq echoes each character and the CR
      o.keys(k);
    }
    function refuse(why) { o.say(why); o.keys([NAK]); }

    function cpu(words) {
      var w = words.trim(), clock = o.clock();
      if (!w) return answer('ECHO CPU ' + host.percent + '%' + (clock ? ' of ' + clock : ''));
      var m = /^(\d{1,3})\s*%?$/.exec(w), n = m ? Number(m[1]) : NaN;
      if (!(n >= 1 && n <= 100)) return refuse('CPU: give a percentage from 1% to 100%, as CPU 25% (CPU 100%: full speed).');
      if (!clock) return refuse(o.unpaced || 'CPU: this clock is not paced (it runs as fast as it can) - choose a clock first.');
      host.percent = n;
      if (o.changed) o.changed(n);
      answer('ECHO CPU ' + n + '% of ' + clock + (n === 100 ? ': full speed' : ''));
    }

    function request(body) {                // "LTOS;NAME;words"
      if (body.slice(0, 5) !== 'LTOS;') return;
      var rest = body.slice(5), i = rest.indexOf(';');
      var name = (i < 0 ? rest : rest.slice(0, i)).toUpperCase(), words = i < 0 ? '' : rest.slice(i + 1);
      if (name === 'CPU') cpu(words);
    }

    host.reset = function () { host.percent = 100; };

    host.filter = function (bytes) {
      var out = [];
      for (var i = 0; i < bytes.length; i++) {
        var b = bytes[i];
        if (drop > 0) { drop--; continue; }
        if (!pend.length) {
          if (b === ESC) pend.push(b); else out.push(b);
          continue;
        }
        pend.push(b);
        if (pend.length === 2 && b !== 0x5F) { out.push.apply(out, pend); pend = []; continue; }   // not ESC _
        var n = pend.length;
        if (n >= 4 && pend[n - 2] === ESC && b === 0x5C) {             // ESC \ : the APC's end
          var body = String.fromCharCode.apply(null, pend.slice(2, n - 2));
          pend = [];
          request(body);
        } else if (n > 600) { out.push.apply(out, pend); pend = []; }  // (not an APC after all)
      }
      return out;
    };
    return host;
  };
});
