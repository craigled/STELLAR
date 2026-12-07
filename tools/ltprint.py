#!/usr/bin/env python3
# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/ltprint.py - ltprint: a text file on the Mac's LTOS card (~/Elf2K-Mac/card.img) printed on the Mac's
default printer. The names are the card's own (as lt uses them): no : needed, though one is allowed.

    ltprint /DOCS/LETTER.TXT          print it
    ltprint /PLANS/*.PLN              several (* and ?, any case)
    ltprint -v /DOCS/LETTER.TXT       view it first in Preview (Cmd-P prints from there): just as it prints
    ltprint -k /DOCS/LETTER.TXT       only make the Mac copy and its PDF (no printer, no window)
    ltprint -m 1 /DOCS/LETTER.TXT     a margin of 1 inch all round, for this print (1in, 2.5cm, 25mm, 72pt too)
    ltprint --set-margin 2cm          the margin from now on (kept in ~/Elf2K-Mac/ltprint.conf); at first 0.75in
    ltprint --margins                 what it is, and the paper

Every file becomes a PDF (NAME.pdf, beside the copy in ~/Documents/Elf2K/) on the printer's own paper (A4, Letter
...), Courier, with the margin all round; that PDF is what prints. A line too long for the width makes the type
smaller, down to 8 pt; longer still, it is wrapped at its words - nothing is cut off; EROFF's output (EROFF DOC.RF > DOC.TXT) keeps its \\fB bold and \\fI italic, and a
page of EROFF's stays one page. An .RF file (EROFF's own input) prints as it is. Reading the card needs no LTOS
running, and changes nothing on it.
"""
import fnmatch, os, re, subprocess, sys, textwrap
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import cardsync as CS

CARD = os.path.expanduser('~/Elf2K-Mac/card.img')
OUT = os.path.expanduser('~/Documents/Elf2K')
CONF = os.path.expanduser('~/Elf2K-Mac/ltprint.conf')
PAPER = {'A4': (595, 842), 'Letter': (612, 792), 'Legal': (612, 1008), 'A5': (420, 595), 'Executive': (522, 756)}
FONTS = {'R': 'Courier', 'B': 'Courier-Bold', 'I': 'Courier-Oblique'}
MAXPT, MINPT = 10, 8                          # the type 10 pt at most (Courier: 6 pt a character), 1.2 lines; plain
                                              # text no smaller than 8 pt (longer lines wrapped)


def fail(msg):
    print('ltprint: ' + msg, file=sys.stderr); sys.exit(1)


def points(m):
    """'1', '1in', '2.5cm', '25mm', '72pt' -> points (an inch is 72)."""
    x = re.fullmatch(r'\s*([0-9]*\.?[0-9]+)\s*(in|inch|inches|"|cm|mm|pt)?\s*', m or '')
    if not x: fail('a margin as 1, 1in, 2.5cm, 25mm or 72pt - not %r' % m)
    v, u = float(x.group(1)), x.group(2) or 'in'
    pt = v * {'cm': 72 / 2.54, 'mm': 72 / 25.4, 'pt': 1}.get(u, 72)
    if pt > 216: fail('a margin of %s is more than 3 inches' % m)
    return pt


def paper():
    """The default printer's paper -> (name, width, height) in points (A4 if it cannot be told)."""
    try: out = subprocess.run(['lpoptions', '-l'], capture_output=True, text=True).stdout
    except OSError: out = ''
    m = re.search(r'^PageSize/[^:]*:.*?\*([A-Za-z0-9]+)', out, re.M)
    name = m.group(1) if m and m.group(1) in PAPER else 'A4'
    return (name,) + PAPER[name]


def saved_margin():
    try:
        for ln in open(CONF):
            if ln.strip().startswith('margin'): return ln.split('=', 1)[1].strip()
    except OSError: pass
    return '0.75in'


def pdf(text, eroff, size, margin):
    """The text -> (a PDF, pages, the type's size). EROFF's \\fB \\fI \\fR change the font; a form feed starts a page."""
    w, h = size
    chunks = [c.split('\n') for c in text.expandtabs(8).split('\f')]
    for c in chunks:
        if c and c[-1] == '': c.pop()
    plain = lambda ln: re.sub(r'\\f[BIR]', '', ln) if eroff else ln
    cols = max([len(plain(ln)) for c in chunks for ln in c] + [1])
    pt = min(MAXPT, (w - 2 * margin) / (0.6 * cols))               # the longest line fits the width
    if not eroff and pt < MINPT:                                   # plain text: no smaller than 8 pt - longer lines
        pt = MINPT; wide = int((w - 2 * margin) / (0.6 * pt))      # wrapped at the words (their indent kept)
        def wrap(ln):
            if len(ln) <= wide: return [ln]
            ind = ' ' * min(len(ln) - len(ln.lstrip(' ')), wide // 2)
            return textwrap.wrap(ln, wide, subsequent_indent=ind, break_on_hyphens=False) or ['']
        chunks = [[x for ln in c for x in wrap(ln)] for c in chunks]
    per = 0
    if len(chunks) > 1:                                            # EROFF's pages: its page (the length most
        ns = [len(c) for c in chunks[:-1] if c]                    # full pages have - the last is short) fits; a
        per = max(set(ns), key=lambda n: (ns.count(n), n))         # longer one (two run together) is split at it
        pt = min(pt, (h - 2 * margin) / (1.2 * per))
    lead = pt * 1.2
    per = per or max(1, int((h - 2 * margin) // lead))
    pages = []
    for c in chunks:
        for k in range(0, max(len(c), 1), per): pages.append(c[k:k + per])
    pages = [p for p in pages if p] or [['']]
    def esc(s): return s.replace('\\', '\\\\').replace('(', '\\(').replace(')', '\\)')
    font, streams = 'R', []
    for p in pages:
        ops = ['BT', '/%s %.2f Tf' % (font, pt), '%.2f TL' % lead, '%.2f %.2f Td' % (margin, h - margin - pt)]
        for ln in p:
            for k, part in enumerate(re.split(r'\\f([BIR])', ln) if eroff else [ln]):
                if k % 2: font = part; ops.append('/%s %.2f Tf' % (font, pt))
                elif part: ops.append('(%s) Tj' % esc(part))
            ops.append('T*')
        ops.append('ET')
        streams.append('\n'.join(ops).encode('latin1', 'replace'))
    objs = [b'<< /Type /Catalog /Pages 2 0 R >>', None]
    fobj = {}
    for k, name in FONTS.items():
        objs.append(('<< /Type /Font /Subtype /Type1 /BaseFont /%s /Encoding /WinAnsiEncoding >>' % name).encode())
        fobj[k] = len(objs)
    res = '<< /Font << %s >> >>' % ' '.join('/%s %d 0 R' % (k, n) for k, n in fobj.items())
    kids = []
    for st in streams:
        objs.append(b'<< /Length %d >>\nstream\n' % len(st) + st + b'\nendstream')
        objs.append(('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %d %d] /Resources %s /Contents %d 0 R >>'
                     % (w, h, res, len(objs))).encode())
        kids.append(len(objs))
    objs[1] = ('<< /Type /Pages /Kids [%s] /Count %d >>' % (' '.join('%d 0 R' % k for k in kids), len(kids))).encode()
    out, offs = b'%PDF-1.4\n', []
    for i, o in enumerate(objs):
        offs.append(len(out)); out += b'%d 0 obj\n' % (i + 1) + o + b'\nendobj\n'
    x = len(out)
    out += b'xref\n0 %d\n0000000000 65535 f \n' % (len(objs) + 1) + b''.join(b'%010d 00000 n \n' % o for o in offs)
    out += b'trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n' % (len(objs) + 1, x)
    return out, len(pages), pt


def make(p, data, mpt=None, pap=None, copy=True):
    """A card file's bytes -> (the PDF's path, what it is): NAME.pdf in ~/Documents/Elf2K, and the text's copy
    beside it (copy=False: the PDF alone - elf2k-term's PRINT, so a PUT's exact copy is never written over)."""
    if mpt is None: mpt = points(saved_margin())
    pname, pw, ph = pap or paper()
    data = data.split(b'\x1a')[0].replace(b'\r\n', b'\n').replace(b'\r', b'\n')
    if data and not data.endswith(b'\n'): data += b'\n'
    os.makedirs(OUT, exist_ok=True)
    dest = os.path.join(OUT, p.rsplit('/', 1)[-1].upper())
    if copy: open(dest, 'wb').write(data)
    eroff = not p.upper().endswith('.RF') and any(b'\\f' + c in data for c in (b'B', b'I', b'R'))
    doc, n, pt = pdf(data.decode('latin1'), eroff, (pw, ph), mpt)
    show = dest + '.pdf'; open(show, 'wb').write(doc)
    return show, '%d page%s, %s, %.1f pt type' % (n, '' if n == 1 else 's', pname, pt)


def lp(p, show):
    """The PDF to the default printer -> None, or why not."""
    if subprocess.run(['lpstat', '-d'], capture_output=True).returncode:
        return 'no default printer on this Mac (System Settings > Printers & Scanners)'
    r = subprocess.run(['lp', '-t', p.rsplit('/', 1)[-1], '-o', 'fit-to-page=false', show], capture_output=True, text=True)
    if r.returncode: return 'the printer refused it: %s' % (r.stderr or r.stdout).strip()
    return None


def main(argv):
    card, mode, margin = CARD, 'print', None
    while argv and argv[0].startswith('-'):
        a = argv.pop(0)
        if a == '--card' and argv: card = argv.pop(0)
        elif a == '-v': mode = 'view'
        elif a == '-k': mode = 'keep'
        elif a == '-m' and argv: margin = argv.pop(0)
        elif a == '--set-margin' and argv:
            m = argv.pop(0); points(m)
            open(CONF, 'w').write('margin = %s\n' % m)
            print('The margin is now %s all round (%s).' % (m, CONF)); return 0
        elif a == '--margins':
            n, w, h = paper()
            print('margin %s all round; paper %s (%.0f x %.0f mm), from the default printer'
                  % (saved_margin(), n, w * 25.4 / 72, h * 25.4 / 72)); return 0
        else: argv = []; break
    if not argv: print(__doc__.split('\n', 2)[2].rstrip()); return 0
    mpt = points(margin or saved_margin())
    pname, pw, ph = paper()
    img = CS.Image(card, check=False)
    if CS.run(img.open(lambda s: None)) is None: fail('no card image at ' + card)
    files, dirs = CS.run(img.walk(lambda s: None))
    up = {f.upper(): f for f in files}
    want = []
    for a in argv:
        p = '/' + a.lstrip(':').strip('/')
        if p.upper() in {d.upper() for d in dirs}: fail('%s is a folder: give its files (%s/*.TXT)' % (p, p))
        hits = [up[f] for f in sorted(up) if fnmatch.fnmatchcase(f, p.upper())]
        if not hits: fail('nothing on the card is called ' + p)
        want += hits
    jobs = []
    for p in want:
        data = CS.run(img.get(p, lambda s: None))
        if b'\0' in data.split(b'\x1a')[0]: fail('%s is not a text file (nothing printed)' % p)
        jobs.append((p,) + make(p, data, mpt, (pname, pw, ph)))
    for p, show, what in jobs:
        if mode == 'print':
            why = lp(p, show)
            if why: fail('%s: %s' % (p, why))
            print('printing %-24s (%s)' % (p, what))
        else:
            print('%-24s -> %s (%s)' % (p, show, what))
            if mode == 'view': subprocess.call(['open', show])
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
