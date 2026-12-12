# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""spell/dicref.py - SPELL's lookup in Python (the same steps as spell.asm), for verify_spell.py"""
def lookup(dic, word):
    nb, d0, b0 = int.from_bytes(dic[4:6], 'big'), int.from_bytes(dic[6:8], 'big'), int.from_bytes(dic[9:11], 'big')
    key = word[:7].encode().ljust(8, b'\0')
    keys = [dic[d0 * 512 + 8 * i: d0 * 512 + 8 * i + 8] for i in range(nb)]
    lo, hi = 0, nb                                  # the last block whose key <= the word's
    if key < keys[0]: return False
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if keys[mid] <= key: lo = mid
        else: hi = mid
    blk, i, cur, w = dic[(b0 + lo) * 512:(b0 + lo + 1) * 512], 0, bytearray(), word.encode()
    while blk[i] != 0xFF:
        n = blk[i]; i += 1; del cur[n:]
        while True:
            c = blk[i]; i += 1; cur.append(c & 0x7F)
            if c & 0x80: break
        if cur == w: return True
        if cur > w: return False
    return False
