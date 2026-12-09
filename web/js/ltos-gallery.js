// Copyright (C) 2026 Craig Ledbetter
// SPDX-License-Identifier: GPL-3.0-or-later
// ltos-gallery.js - the LTOS page's gallery: a card per program with its real screen (web/ltos/apps.json, built by
// web/build/gen_ltos_apps.mjs from the web card). A card types its lines into the terminal above, each at a prompt
// (LTOSPage.run in js/ltos-page.js).
(function () {
  'use strict';
  var grid = document.getElementById('lgrid'), chips = document.getElementById('lchips');
  if (!grid) return;
  var ORDER = ['Games', 'Office', 'Programming', 'Sound', 'System', 'Reading'];

  function esc(s) { return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); }

  function screen(app) {                            // 24 rows of 80 columns, reverse video marked
    var rev = {}, out = [];
    app.rev.forEach(function (r) { rev[r[0]] = r.slice(1); });
    for (var r = 0; r < 24; r++) {
      var line = app.rows[r] || '', spans = rev[r];
      if (spans) {
        line = line.padEnd(80);
        var html = '', at = 0;
        spans.forEach(function (sp) {
          html += esc(line.slice(at, sp[0])) + '<span class="rv">' + esc(line.slice(sp[0], sp[1])) + '</span>';
          at = sp[1];
        });
        out.push(html + esc(line.slice(at).replace(/\s+$/, '')));
      } else out.push(esc(line) || ' ');
    }
    return out.join('\n');
  }

  function card(app) {
    var b = document.createElement('button');
    b.type = 'button';
    b.className = 'app-card';
    b.dataset.group = app.group;
    b.setAttribute('aria-label', app.name + ' - run it in the terminal above: ' + app.run.join(', then '));
    b.innerHTML =
      '<div class="app-shot"><pre class="app-scr" aria-hidden="true">' + screen(app) + '</pre>' +
      '<span class="app-play">&#9654; Run it</span></div>' +
      '<div class="app-txt"><div class="app-h"><h3>' + esc(app.name) + '</h3>' +
      '<span class="app-grp">' + esc(app.group) + '</span></div>' +
      '<p>' + esc(app.desc) + '</p>' +
      '<code class="app-run">' + app.run.map(esc).join('<br>') + '</code></div>';
    b.addEventListener('click', function () { if (window.LTOSPage) window.LTOSPage.run(app.run); });
    return b;
  }

  function filter(g) {
    Array.prototype.forEach.call(grid.children, function (c) { c.hidden = g !== 'All' && c.dataset.group !== g; });
    Array.prototype.forEach.call(chips.children, function (b) {
      b.setAttribute('aria-selected', b.dataset.g === g ? 'true' : 'false');
    });
  }

  fetch('ltos/apps.json?v=239')
    .then(function (r) { return r.json(); })
    .then(function (apps) {
      apps.forEach(function (a) { grid.appendChild(card(a)); });
      var counts = { All: apps.length };
      apps.forEach(function (a) { counts[a.group] = (counts[a.group] || 0) + 1; });
      ['All'].concat(ORDER.filter(function (g) { return counts[g]; })).forEach(function (g) {
        var b = document.createElement('button');
        b.type = 'button'; b.setAttribute('role', 'tab'); b.dataset.g = g;
        b.textContent = g + ' ' + counts[g];
        b.addEventListener('click', function () { filter(g); });
        chips.appendChild(b);
      });
      filter('All');
    })
    .catch(function (e) { grid.textContent = 'Could not load the program list: ' + e; });
})();
