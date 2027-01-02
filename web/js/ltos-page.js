// Copyright (C) 2026 Craig Ledbetter
// SPDX-License-Identifier: GPL-3.0-or-later
// Glue for ltos.html: the Elf2K (elf2k.js) with the web BIOS and the demo card, the VT100, the clock, the
// card kept in this browser (IndexedDB: only the sectors LTOS has written), and the "Things to try" list.
(function () {
  'use strict';

  var V = '291';                                    // the ?v= the card is fetched with
  var KEY = null;                                   // what saved changes are kept under: this card's fingerprint
  var ELF2K = 170000;                               // 1802 instructions a second on Craig's 3 MHz Elf2K
  var CPS = 375000;                                 // its machine cycles a second (3 MHz / 8)
  var qAudio = window.QAudio ? new window.QAudio() : null;
  var SPEEDS = [
    { label: 'Elf2K', ips: ELF2K, title: 'Real time: a 3 MHz Elf2K' },
    { label: '2×', ips: ELF2K * 2 },
    { label: '10×', ips: ELF2K * 10 },
    { label: '50×', ips: ELF2K * 50 },
    { label: 'flat out', ips: 0, title: 'As fast as this browser can go' }
  ];
  var TRY = [
    ['HELP', 'every command'],
    ['TYPE README.TXT', 'what is on this card'],
    ['DIR /BIN', 'the programs, and the STELLAR apps (.STL)'],
    ['LC', 'LTOS Commander: two folders side by side - Tab the other pane, 3 View, 5 Copy, 9 or Enter Run, E Edit with NANO (it comes back after); ? every key, Ctrl-Q quits'],
    ['SH -x TEST', 'each line shown as it runs'],
    ['SPLASH', 'the Stellar LTOS welcome screen: each group of programs in turn, the names dropping in (about 40 s; SPLASH -l goes round and round until Esc or Ctrl-X); what it shows is the text file /BIN/SPLASH.DEF, so NANO /BIN/SPLASH.DEF changes it'],
    ['CAL', 'a calendar, as Unix cal lays it out: this month, today reversed; CAL 2026 a year; CAL 9 1752 the month with 11 days gone'],
    ['VERSE JOHN 3:16', 'the King James Bible at the prompt: a verse, a range (VERSE PS 23:1-3) or a chapter; VERSE -b IRISH JOHN 3:16 for the Irish Bible'],
    ['SEARCH SHEPHERD', 'every verse with the words you give (SEARCH -b IRISH for the Irish Bible)'],
    ['LTWRITER DOCS/LETTER.TXT', 'LTWRITER: a word processor in 1802 code, built on NANO - outlines, undo, find and replace; Alt-S checks the spelling. Alt-x is Esc then x; Ctrl-S saves, Ctrl-Q leaves, Ctrl-K lists every key'],
    ['SPELL DOCS/LETTER.TXT', 'SPELL: the words in a file that are not in its 45,000-word English list (SCOWL), each with the line it is first on'],
    ['NANO DOCS/CHRISTMS.TXT', 'NANO: a small editor in 1802 code - Dickens\' long paragraphs wrapped, Ctrl-B marks, Ctrl-C copies, Ctrl-V pastes; Ctrl-S saves, Ctrl-Q leaves (Ctrl-K: every key)'],
    ['LTCALC DOCS/BUDGET', 'LTCALC: a small spreadsheet in 1802 code; change a number and watch the totals; ^G goes to a cell (try AB120), Home back to A1; ^D the column as bars, ^C and ^V copy and paste, ^K every key, ^Q leaves'],
    ['PLAY -s 3 /MUSIC/ODE', 'music on Q: press Sound first - it sets the clock to Elf2K (-s 3: this Elf2K runs at 3 MHz). Also TWINKLE, GRACE, CHIMES; HELP PLAY'],
    ['COSMO', 'COSMO KID: a platform game in 1802 code - arrows move, Up or Space jumps, Esc quits (Sound on: Q\u2019s tunes)'],
    ['AT-MAN', 'AT-MAN: a maze game in 1802 code - eat the dots, dodge the Glitches; arrows or W A S D, Esc quits (Sound on: its ticks)'],
    ['DESCEND', 'DESCEND: a dungeon crawl in 1802 code - find the Star Crystal on depth 10; arrows or W A S D move and fight, P a potion, > the stairs (Sound on)'],
    ['ZPLAY /GAMES/ZORK1', 'Zork I, the whole 1980 text adventure, played by a Z-machine in 1802 code; also ZORK2, ZORK3, TRISTAM and HORROR in /GAMES. SAVE keeps your place on the card, Esc then Y leaves; MAN ZPLAY'],
    ['GALAXIA', 'a game: arrows, SPACE; Esc back to LTOS'],
    ['ORBIT', 'STELLAR ORBIT: Apollo 7 on three VMs (SPACE: the count, ?: help)'],
    ['FREEFALL', 'more games: SNAKE, BOUNCE, INVADERS, BREAKOUT, MAZE'],
    ['EROFF EROFF.RF', 'a small nroff: plain text made into pages, headings, lists'],
    ['DISKINFO', 'all about the card: model, format, label, space, files and folders'],
    ['DICE', 'a Stellar C app: rand(6) + 1, two dice (S: 600 rolls, Q quits)'],
    ['SORT -r DOCS/SALES.TXT', 'SORT, UNIQ, PWD and more tools'],
    ["AWK '{ s += $2 } END { print s }' DOCS/SALES.TXT", 'awk on the 1802'],
    ['WALK', 'a man in white blocks, on STELLAR; Esc stops him'],
    ['RUNNING', 'the same man in 1802 code (a blur at 10x: choose Elf2K first)'],
    ['MEMVERSE', 'a verse picked at random, wrapped at the words'],
    ['TIMER', 'a countdown: answer 0, 0, 10 and B for a big clock (choose Sound to hear the alarm at the end; Esc stops it). Written in C: TYPE /SRC/TIMER.C'],
    ['TODO Buy stamps', 'a to-do list: add a few (TODO -u -t +2 Ring the bank: urgent, due in 2 days), TODO -l lists them, TODO -l week (or today, tomorrow, nextweek, month, overdue, +7, a date or two) what is due then; TODO alone shows the list on the screen (Space ticks one done, A adds, F shows what is due when, ? every key, Ctrl-Q saves and leaves)'],
    ['AGENDA', 'events and their days, a week on the screen (arrows move, A adds, E edits, D removes, ? every key, Ctrl-Q leaves); AGENDA -t 01-20 15:00 Dentist adds one at the prompt, AGENDA -t weekly Tue 19:30 Choir one for every week, AGENDA -l lists the next seven days'],
    ['TODAY', 'the day on one page: the events from AGENDA, the tasks due or late from TODO and LTPLAN, birthdays from CONTACTS and a verse; TODAY +3 another day'],
    ['LTPLAN', 'a planner: the overview of five example projects with progress bars (Enter opens one; L shows its timeline, R on the overview a report); LTPLAN -c XMAS draws the timeline as text; each project\'s ready tasks go into TODO (Y on the overview syncs), and HELP LTPLAN tells the rest'],
    ['LOG ON', 'starts a log of every program run, with its date and time; it stays on through resets and power-offs until LOG OFF. LOG shows the last 20, LOG -c how many times each was run'],
    ['SNAP LETTER.TXT', 'keeps a version of /DOCS/LETTER.TXT: change it with NANO, then SNAP -l LETTER.TXT lists the versions and SNAP -r LETTER.TXT 1 puts the first back'],
    ['NOTE buy milk', 'a quick note with its date, kept in /DOCS/NOTES.TXT; NOTE shows them all, NOTE -l T those of today, NOTE -l 12-01 12-20 a range of days'],
    ['MAN', 'the user manuals, a line each; MAN ZPLAY or MAN NANO shows one, a page at a time (Ctrl-Q leaves it)'],
    ['CONTACTS', 'an address book: it asks NAME, ADDRESS ... NOTE; then CONTACTS london finds it (-e edits, -d deletes)'],
    ['SC PRIMES', 'Tiny Stellar C, compiled on the 1802: PRIMES.SC made into PRIMES.STL; then type PRIMES (TYPE PRIMES.SC: the program)'],
    ['XRAY', 'watch an 1802 work, from the inside. The menu: 1-9 lessons to watch, A a lesson where you type the program, N an empty 1802 for your own code, P the programs in /BIN/RAW - Space the next beat, B back, R runs it, E types bytes in, W saves them, ? the keys, Esc leaves. Written in assembly too: CD /SRC, ASM -o T.BIN 9TIMES, XRAY T; MAN XRAY has things to try'],
    ['CC /SRC/MEMVERSE', 'CC: C compiled into 1802 code on the 1802 itself - /SRC/MEMVERSE.C made into MEMVERSE.ASM; then ASM /SRC/MEMVERSE makes the program and /SRC/MEMVERSE runs it: a verse at random (at Elf2K speed the two take about 2 1/2 minutes; HELP CC; TYPE /SRC/MEMVERSE.C: the program)'],
    ['RCBASIC', 'Mike Riley\u2019s Rc/Basic: 10 FOR I=1 TO 5: PRINT I*I: NEXT I, then RUN; BYE goes back to LTOS'],
    ['ECHO hello > HI.TXT', 'a file written to the card'],
    ['DELETE HI.TXT', 'moved to /TRASH; EMPTY deletes it for good'],
    ['HIDE HI.TXT', 'hidden from DIR; DIR -h shows it, HIDE -U brings it back'],
    ['FSCK', 'check the card (slow at Elf2K speed)'],
    ['VER', 'the kernel and the card']
  ];

  var termEl = document.getElementById('term');
  var statusEl = document.getElementById('status');
  var vt = window.VT100(termEl);
  var bios = Uint8Array.from(atob(window.LTOS_WEBBIOS), function (c) { return c.charCodeAt(0); });
  var base = null, m = null, speed = SPEEDS[0], halted = false, lastSave = 0, out = [];
  // CPU n% at the LTOS prompt (LTOS/cpu.asm): this clock's pace times host.percent / 100 (js/ltos-host.js)
  var host = window.LtosHost({
    keys: function (k) { if (m) m.keys(k); },
    say: function (t) { vt.write(Array.from('\r\n' + t + '\r\n', function (c) { return c.charCodeAt(0); })); },
    clock: function () { return speed.ips ? speed.label.replace('\u00d7', 'x') : null; },
    changed: function () { showSpeed(); }
  });

  function status(t) { statusEl.textContent = t; }

  // ---- the card in this browser: the sectors written since it was baked ----
  var db = null;
  // A browser can leave IndexedDB unanswered (Safari, coming back to the page): then LTOS boots without
  // the saved changes after 2 s, rather than never.
  function timed(p, v) { return Promise.race([p, new Promise(function (ok) { setTimeout(function () { ok(v); }, 2000); })]); }
  function openDb() {
    return timed(new Promise(function (ok) {
      try {
        var r = indexedDB.open('ltos-card', 1);
        r.onupgradeneeded = function () { r.result.createObjectStore('sectors'); };
        r.onsuccess = function () { db = r.result; db.onversionchange = function () { db.close(); db = null; }; ok(); };
        r.onerror = r.onblocked = function () { ok(); };
      } catch (e) { ok(); }
    }));
  }
  function loadSaved() {
    return timed(new Promise(function (ok) {
      if (!db) return ok(null);
      try {
        var g = db.transaction('sectors').objectStore('sectors').get(KEY);
        g.onsuccess = function () { ok(g.result || null); };
        g.onerror = function () { ok(null); };
      } catch (e) { ok(null); }
    }), null);
  }
  function save() {
    if (!db || !KEY || !m || !m.cf.dirty.size) return;
    var keep = {};
    m.cf.dirty.forEach(function (l) { keep[l] = m.cf.disk.get(l); });
    try { db.transaction('sectors', 'readwrite').objectStore('sectors').put(keep, KEY); } catch (e) {}
  }
  function forget() {
    try { if (db) db.transaction('sectors', 'readwrite').objectStore('sectors').delete(KEY); } catch (e) {}
  }

  // ---- the machine ----
  function power(saved) {
    var map = new Map(base.map);
    var dirty = [];
    if (saved) Object.keys(saved).forEach(function (k) { map.set(+k, saved[k]); dirty.push(+k); });
    m = new window.Elf2K.Machine({ bios: bios, firmware: window.STELLAR_FIRMWARE, sectors: base.sectors, card: map,
                                   onOutput: function (b) { out.push(b); } });
    dirty.forEach(function (l) { m.cf.dirty.add(l); });
    m.authentic = document.getElementById('authentic').checked;
    vt.reset(); vt.dirty = true; halted = false;
    status(saved ? 'Booting LTOS from your card (' + dirty.length + ' sectors changed in this browser)…' : 'Booting LTOS…');
    termEl.focus({ preventScroll: true });
  }

  // the 1802's output to the screen, past host.filter (CPU's request answered there): after every slice it runs -
  // unpaced, a whole frame is more than CPU's ~2 s (Elf2K time) wait for the answer
  function pump() { if (out.length) { var seen = host.filter(out); out = []; if (seen.length) vt.write(seen); quietAt = performance.now(); } }

  // ---- lines typed for the gallery (js/ltos-gallery.js): each one when the screen has gone quiet at a prompt
  // (LTOS> or a program's own >), so CD /SRC, SC OXO, OXO wait for each other ----
  var queue = [], queueAt = 0, quietAt = 0, waitSaid = false;
  function feed(now) {
    if (!queue.length || !m || halted) return;
    var row = vt.grid[vt.cy].slice(0, vt.cx).map(function (c) { return c.ch; }).join('');
    if (now - quietAt < 300 || !/>\s?$/.test(row)) {
      if (!waitSaid && now - queueAt > 2500) { waitSaid = true; status('Waiting for the LTOS> prompt: leave what is running (Esc, or Q in some games), and the program starts.'); }
      return;
    }
    var line = queue.shift(), k = [];
    for (var i = 0; i < line.length; i++) k.push(line.charCodeAt(i));
    k.push(13); m.keys(k); quietAt = now;
    if (waitSaid) { waitSaid = false; status('Running LTOS 0.6 at ' + speed.label + '.'); }
  }
  var last = performance.now(), shown = 0;
  function frame(now) {
    requestAnimationFrame(frame);                   // first: an error below must not stop the machine for good
    // a late frame (up to 250 ms - Q's sound starts over after that) is caught up, not lost: at the Elf2K clock
    // a lost slice of time was a gap in the sound (2026-11-24; was 100 ms for every speed)
    var dt = Math.min(now - last, speed.ips === ELF2K ? 250 : 100); last = now;
    if (m && !halted) try {
      var t0 = performance.now();
      var pc = host.percent / 100;
      if (speed.ips === ELF2K) {                    // real time: by the Elf2K's machine cycles, so Q's sound is right
        if (!m.runCycles(Math.max(1, Math.round(CPS * pc * dt / 1000)))) halted = true;
      } else if (speed.ips) {
        if (!m.run(Math.max(1, Math.round(speed.ips * pc * dt / 1000)))) halted = true;
      } else {
        while (performance.now() - t0 < 14) { if (!m.run(20000)) { halted = true; break; } pump(); }   // (CPU's request answered in time)
      }
      if (qAudio) qAudio.tick(m.cpu, speed.ips === ELF2K && host.percent === 100);   // (slowed: the pitch would drop)
      if (halted) status('The 1802 stopped (IDL). Press Boot to start again.');
      pump();
      feed(now);
      vt.render();
      if (now - lastSave > 2000) { lastSave = now; save(); }
      if (now - shown > 1000) {
        shown = now;
        if (!halted && /Booting/.test(statusEl.textContent) && m.instr > 200000) status('Running LTOS 0.6 at ' + speed.label + '.');
      }
    } catch (e) { halted = true; status('The emulator stopped (' + e.message + '). Press Boot to start again.'); }
  }
  requestAnimationFrame(frame);                     // running from the start: Boot and Restore work whatever the card load does

  // ---- the controls ----
  var sp = document.getElementById('speeds');
  SPEEDS.forEach(function (s) {
    var b = document.createElement('button');
    b.type = 'button'; b.className = 'clock-btn'; b.textContent = s.label; b.title = s.title || ('×' + (s.ips / ELF2K) + ' the Elf2K');
    b.setAttribute('role', 'radio');
    b.addEventListener('click', function () { pick(s, true); });
    s.btn = b; sp.appendChild(b);
  });
  function pick(s, chosen) {
    speed = s;
    SPEEDS.forEach(function (x) { x.btn.classList.toggle('active', x === s); x.btn.setAttribute('aria-checked', x === s); });
    if (chosen) host.reset();                       // a clock chosen: CPU back to 100%
    showSpeed();
    if (chosen) try { localStorage.setItem('ltos-clock', s.label); } catch (e) {}   // only a clock the visitor picked
    if (qAudio && qAudio.enabled && s.ips !== ELF2K) status('Sound is muted at ' + s.label + ': it plays at the Elf2K clock only.');
    else if (/^Running LTOS|^Sound is/.test(statusEl.textContent)) status('Running LTOS 0.6 at ' + s.label + '.');
  }
  function showSpeed() {
    var pc = host.percent;
    document.getElementById('speedLabel').textContent = speed.ips
      ? '≈ ' + Math.round(speed.ips * pc / 100 / 1000) + 'k 1802 instructions a second' + (pc < 100 ? ' (CPU ' + pc + '%)' : '')
      : 'no pacing';
  }
  // Real time to start with, so the games play as on the Elf2K (2026-11-27; was 10×, kept as 'ltos-speed' for
  // everyone - a new key, so earlier visitors start at Elf2K too)
  var want = null; try { want = localStorage.getItem('ltos-clock'); localStorage.removeItem('ltos-speed'); } catch (e) {}
  pick(SPEEDS.filter(function (s) { return s.label === want; })[0] || SPEEDS[0]);

  document.getElementById('boot').addEventListener('click', function () {
    if (!base) return status('The card image is still loading…');
    save(); loadSaved().then(power);
  });
  document.getElementById('fresh').addEventListener('click', function () {
    if (!confirm('Put every file on the card back as it was, and start LTOS again? Anything you changed or saved on it will be gone.')) return;
    if (!base) return status('The card image is still loading…');
    forget(); power(null); status('The card is as it was baked. Booting LTOS…');
  });
  var soundBtn = document.getElementById('sound');
  function soundLabel() {
    var on = qAudio && qAudio.enabled;
    soundBtn.textContent = on ? '\uD83D\uDD0A Sound on' : '\uD83D\uDD08 Sound off';
    soundBtn.setAttribute('aria-pressed', on ? 'true' : 'false');
  }
  if (soundBtn) {
    if (!qAudio) soundBtn.disabled = true;
    else soundBtn.addEventListener('click', function () {
      qAudio.setEnabled(!qAudio.enabled); soundLabel();
      // sound plays in real time only (other clocks would change the pitch), so turning
      // it on brings the clock to Elf2K - left at 10x, PLAY was silent with no clue why
      if (qAudio.enabled && speed.ips !== ELF2K) { pick(SPEEDS[0]); status('Sound is on, and the clock is now Elf2K: sound plays in real time only.'); }
      termEl.focus({ preventScroll: true });
    });
    soundLabel();
  }
  document.getElementById('authentic').addEventListener('change', function (e) { if (m) m.authentic = e.target.checked; });
  document.getElementById('saveImg').addEventListener('click', function () {
    if (!m) return;
    var img = new Uint8Array(base.sectors * 512);
    m.cf.disk.forEach(function (s, l) { img.set(s, l * 512); });
    var a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([img], { type: 'application/octet-stream' }));
    a.download = 'ltos-card.img'; document.body.appendChild(a); a.click(); a.remove();
    setTimeout(function () { URL.revokeObjectURL(a.href); }, 5000);
  });
  var tryEl = document.getElementById('try');
  TRY.forEach(function (t) {
    var b = document.createElement('button');
    b.type = 'button'; b.innerHTML = '';
    b.appendChild(document.createTextNode(t[0]));
    var s = document.createElement('small'); s.textContent = t[1]; b.appendChild(s);
    b.addEventListener('click', function () {
      if (!m) return;
      var k = []; for (var i = 0; i < t[0].length; i++) k.push(t[0].charCodeAt(i));
      k.push(13); m.keys(k); termEl.focus({ preventScroll: true });
    });
    tryEl.appendChild(b);
  });
  window.attachTerminalInput(termEl, function () { return m && m.cpu; });
  window.LTOSPage = {                               // for checking the page by hand (the console)
    machine: function () { return m; },
    type: function (s) { if (m) m.keys(Array.from(s, function (ch) { return ch.charCodeAt(0); })); },
    run: function (lines) {                       // the gallery: these lines, each at a prompt
      queue = lines.slice(); queueAt = performance.now(); waitSaid = false;
      termEl.scrollIntoView({ behavior: 'smooth', block: 'center' }); termEl.focus({ preventScroll: true });
    }
  };
  window.addEventListener('pagehide', save);

  // ---- start ----
  status('Loading the card (32 MB, both Bibles on it: about 5 MB to fetch)…');
  fetch('ltos/ltos-card.bin.gz?v=' + V).then(function (r) {
    if (!r.ok) throw new Error('the card image: ' + r.status);
    return r.arrayBuffer();
  }).then(function (buf) {                                   // gzipped, unless the server has unpacked it already
    var b = new Uint8Array(buf);
    if (b[0] !== 0x1F || b[1] !== 0x8B) return buf;
    if (typeof DecompressionStream === 'undefined') throw new Error('this browser cannot unpack the card (too old)');
    return new Response(new Blob([buf]).stream().pipeThrough(new DecompressionStream('gzip'))).arrayBuffer();
  }).then(function (buf) {
    base = window.Elf2K.parseCard(buf);
    var h = 0x811C9DC5, b = new Uint8Array(buf);             // FNV-1a: changes saved for an older card are not
    for (var i = 0; i < b.length; i++) h = Math.imul(h ^ b[i], 16777619) >>> 0;   //  laid over a new one
    KEY = 'card-' + h.toString(16) + '-' + b.length;
    return openDb();
  }).then(loadSaved).then(function (saved) {
    power(saved);
  }).catch(function (e) { status('Could not start: ' + e.message); });
})();
