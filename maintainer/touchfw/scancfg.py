#!/usr/bin/env python3
"""scancfg.py [bank A|B] - dump the 21 scan-config descriptors (0xa4 bytes) of v25 DLM.
Index table at DLM 0x100040 (bank A, used when 0x114a8f==1) or 0x109440 (bank B).
Prints one row per word offset, one column per descriptor."""
import os, struct, sys
WORK = os.environ.get('TOUCHFW_WORK', os.getcwd())  # work dir with v25.ilm / v25.dlm
d = open(os.path.join(WORK, 'v25.dlm'), 'rb').read()
bank = sys.argv[1] if len(sys.argv) > 1 else 'A'
base = 0x40 if bank == 'A' else 0x9440
ptrs = [0x100000 + 4 * struct.unpack_from('<H', d, base + 4 * i)[0] for i in range(21)]
SZ = 0xa4
print('bank', bank, 'descs', ' '.join('%d:%x' % (i, p) for i, p in enumerate(ptrs)))
print('off  ' + ' '.join('%8d' % i for i in range(21)))
for o in range(0, SZ, 4):
    ws = [struct.unpack_from('<I', d, p - 0x100000 + o)[0] for p in ptrs]
    mark = ' ' if len(set(ws)) == 1 else '*'
    print('%02x%s ' % (o, mark) + ' '.join('%08x' % w for w in ws))

# ---- per-unit decode (f_16074: 6-bit unit type at +0x04.. (5/word), class via jtab @0x160b8;
#      nibble N24 at +0x24.. (8/word, f_15dae; N24 in 2..5,10..12 -> unit bit set in report mask);
#      nibble N34 at +0x34.. (8/word, meaning unknown)
JT = open(os.path.join(WORK, 'v25.ilm'), 'rb').read()[0x160b8:0x160b8 + 39]
CLS = {40: 1, 96: 0, 146: 10, 104: 5, 110: 2, 116: 7, 122: 8, 128: 3, 134: 4, 90: 6, 84: 1, 140: 9}
def w(p, o): return struct.unpack_from('<I', d, p - 0x100000 + o)[0]
NAMES = {0: 'e0 m1A', 9: 'e9 m1B', 3: 'e3 m2A', 11: 'e11 m2B', 5: 'e5 m5A', 13: 'e13 m5B', 6: 'e6 m6A', 14: 'e14 m6B',
         1: 'e1 m3A', 10: 'e10 m3B', 4: 'e4 m4A', 12: 'e12 m4B', 7: 'e7 m7A', 15: 'e15 m7B', 8: 'e8 m8A', 16: 'e16 m8B',
         2: 'e2 m0xb', 17: 'e17 m0xc', 18: 'e18 m0xe', 19: 'e19 m1(np)', 20: 'e20 m2(np)'}
print('\nper-unit: type6/class/N24/N34   (mask = units with N24 in {2..5,10..12})')
for i, p in enumerate(ptrs):
    n = w(p, 0x20) & 0x3f
    cells, mask = [], 0
    for u in range(n):
        t = (w(p, 4 + 4 * (u // 5)) >> (6 * (u % 5))) & 0x3f
        c = CLS[JT[t]] if t < 39 else 10
        n24 = (w(p, 0x24 + 4 * (u // 8)) >> (4 * (u % 8))) & 0xf
        n34 = (w(p, 0x34 + 4 * (u // 8)) >> (4 * (u % 8))) & 0xf
        if n24 in (2, 3, 4, 5, 10, 11, 12): mask |= 1 << u
        cells.append('%2d/%d/%x/%x' % (t, c, n24, n34))
    print('%-11s n=%2d mask=%05x  %s' % (NAMES.get(i, 'e%d' % i), n, mask, ' '.join(cells)))
