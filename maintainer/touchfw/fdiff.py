#!/usr/bin/env python3
"""Show / diff functions.  fdiff.py show v25 0xc5ca   |  fdiff.py diff 0xc54a 0xc5ca
Reads out/<v>.full.dis (annotated) and out/<v>.full.dis.json"""
import sys, os, re, json, difflib
OUT = os.path.join(os.environ.get('TOUCHFW_WORK', os.getcwd()), 'out')  # work dir: v18/v25 .bin/.ilm/.dlm + out/


def load(v):
    lines = open(os.path.join(OUT, v + '.full.dis')).read().splitlines()
    byaddr = {}
    for l in lines:
        m = re.match(r'^\s*([0-9a-f]+):\t', l)
        if m:
            byaddr[int(m.group(1), 16)] = l
    return byaddr


def body(v, e):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import funcs
    if not hasattr(body, 'cache'):
        body.cache = {}
    if v not in body.cache:
        d, fs, gp = funcs.build(os.path.join(OUT, '..', v + '.ilm'))
        body.cache[v] = fs
    return body.cache[v][e]['body']


def text(v, e):
    ba = load(v)
    out = []
    for a in body(v, e):
        l = ba[a]
        out.append(l)
    return out


def strip(l):
    # remove address/bytes/targets/gp offsets for diffing, keep mnemonic+ops+annotation
    p = l.split('\t')
    s = '\t'.join(p[2:])
    s = re.sub(r'0x[0-9a-f]{3,}', 'ADDR', s) if re.search(r'\b(j|j8|jal|b\w+|ifcall9?)\b', s.split('=>')[-1]) else s
    s = re.sub(r'\[ \+ #-?\d+\]', '[gp+X]', s)
    s = re.sub(r'<[fi][a-z]*_[0-9a-f]+>', '', s)
    s = re.sub(r'ex9.it #\d+\t=> ', '', s)
    return s.strip()


if __name__ == '__main__':
    if sys.argv[1] == 'show':
        print('\n'.join(text(sys.argv[2], int(sys.argv[3], 16))))
    else:
        a = text('v18', int(sys.argv[2], 16))
        b = text('v25', int(sys.argv[3], 16))
        sa = [strip(x) for x in a]
        sb = [strip(x) for x in b]
        sm = difflib.SequenceMatcher(None, sa, sb, autojunk=False)
        for tag, i1, i2, j1, j2 in sm.get_opcodes():
            if tag == 'equal':
                if i2 - i1 > 6:
                    print('   ... %d equal ...' % (i2 - i1))
                    continue
                for k in range(i1, i2):
                    print('  ' + b[j1 + k - i1])
            else:
                for k in range(i1, i2):
                    print('- ' + a[k])
                for k in range(j1, j2):
                    print('+ ' + b[k])
