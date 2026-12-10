#!/usr/bin/env python3
"""show.py v25 0x14e0 [nlines]  - print annotated disassembly from address"""
import sys, os, re
v, a = sys.argv[1], int(sys.argv[2], 16)
n = int(sys.argv[3]) if len(sys.argv) > 3 else 40
p = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'out', v + '.full.dis')
on = False
for l in open(p):
    m = re.match(r'^\s*([0-9a-f]+):', l)
    if not on and m and int(m.group(1), 16) >= a:
        on = True
    if on:
        sys.stdout.write(l[:160].rstrip('\n') + '\n')
        n -= 1
        if n <= 0:
            break
