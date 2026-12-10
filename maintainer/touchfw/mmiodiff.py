#!/usr/bin/env python3
"""per matched function: MMIO (0x1f0000-0x1fffff) and 0x12xxxx accesses, diff v18 vs v25"""
import sys, os, re, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import funcs
OUT = os.path.join(os.environ.get('TOUCHFW_WORK', os.getcwd()), 'out')  # work dir: v18/v25 .bin/.ilm/.dlm + out/
def acc(v):
    d, fs, gp = funcs.build(os.path.join(OUT, '..', v + '.ilm'))
    ba = {}
    for l in open(os.path.join(OUT, v + '.full.dis')):
        m = re.match(r'^\s*([0-9a-f]+):\t', l)
        if m:
            ba[int(m.group(1), 16)] = l
    res = {}
    for e, f in fs.items():
        s = set()
        for a in f['body']:
            l = ba.get(a, '')
            for m in re.finditer(r'@0x(1f[0-9a-f]{4}|12[0-9a-f]{4})\b', l):
                mn = l.split('\t')[2].split()[0]
                if mn == 'ex9.it':
                    mn = l.split('=> ')[1].split()[0]
                kind = 'W' if re.match(r's[bhw]|smw', mn) else 'R'
                s.add((m.group(1), kind))
        res[e] = s
    return res
a18 = acc('v18'); a25 = acc('v25')
print(len(a18), sum(len(x) for x in a18.values()), len(a25), sum(len(x) for x in a25.values()), file=sys.stderr)
m = {int(k, 16): int(v, 16) for k, v in json.load(open(os.path.join(OUT, 'match.json'))).items()}
for x, y in sorted(m.items()):
    s1, s2 = a18.get(x, set()), a25.get(y, set())
    if s1 != s2:
        print('f_%x/f_%x  -v18:%s  +v25:%s' % (x, y, ' '.join(sorted(a + k for a, k in s1 - s2)), ' '.join(sorted(a + k for a, k in s2 - s1))))
