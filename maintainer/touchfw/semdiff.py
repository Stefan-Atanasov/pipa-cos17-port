#!/usr/bin/env python3
"""semantic diff of matched functions: registers/gp offsets/pc targets normalised.
prints only functions with residual differences, with the differing lines."""
import sys, os, re, json, difflib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import funcs, nds32dis as N
OUT = os.path.join(os.environ.get('TOUCHFW_WORK', os.getcwd()), 'out')  # work dir: v18/v25 .bin/.ilm/.dlm + out/
def lines(v):
    ba = {}
    for l in open(os.path.join(OUT, v + '.full.dis')):
        m = re.match(r'^\s*([0-9a-f]+):\t', l)
        if m: ba[int(m.group(1), 16)] = l.rstrip('\n')
    return ba
def canon(l):
    p = l.split('\t')
    s = p[2]
    if '=> ' in l:
        s = l.split('=> ')[1].split('\t')[0]
    s = s.split('!')[0]
    s = re.sub(r'\$r\d+|\$fp|\$p0|\$p1|\$ta', 'R', s)
    if re.match(r'^(\w+\.gp)', s) or 'addi.gp' in s:
        s = re.sub(r'#-?(0x)?[0-9a-f]+', '#G', s)
    if re.match(r'^(j|j8|jal|b\w+|ifcall9?)\s', s):
        s = re.sub(r'0x[0-9a-f]+\s*$', 'T', s)
    # ilm addresses (rodata/jtab) in movi
    s = re.sub(r'#0x1c[0-9a-f]{3}\b', '#ILMADDR', s)
    return s.strip()
f18 = funcs.build(os.path.join(OUT, '..', 'v18.ilm'))[1]
f25 = funcs.build(os.path.join(OUT, '..', 'v25.ilm'))[1]
L18, L25 = lines('v18'), lines('v25')
m = {int(k, 16): int(v, 16) for k, v in json.load(open(os.path.join(OUT, 'match.json'))).items()}
res = []
for a, b in sorted(m.items()):
    x = [L18[i] for i in f18[a]['body']]
    y = [L25[i] for i in f25[b]['body']]
    cx = [canon(t) for t in x]; cy = [canon(t) for t in y]
    if cx == cy: continue
    sm = difflib.SequenceMatcher(None, cx, cy, autojunk=False)
    out = []
    nd = 0
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag == 'equal': continue
        nd += max(i2 - i1, j2 - j1)
        for k in range(i1, i2): out.append('  - ' + x[k][:120])
        for k in range(j1, j2): out.append('  + ' + y[k][:120])
    res.append((nd, a, b, out))
print('; %d functions with semantic differences (after register/gp/target normalisation)' % len(res))
for nd, a, b, out in sorted(res, key=lambda r: r[0]):
    print('== f_%x (v18) -> f_%x (v25): %d differing insns' % (a, b, nd))
    if nd <= int(sys.argv[1] if len(sys.argv) > 1 else 40):
        print('\n'.join(out))
