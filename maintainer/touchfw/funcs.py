#!/usr/bin/env python3
"""Function boundaries, call graph and v18<->v25 function matching.
Usage: funcs.py v18.ilm v25.ilm outdir
Writes outdir/{v18,v25}.funcs.txt, outdir/callgraph.{v18,v25}.txt, outdir/match.txt, outdir/changed.txt
"""
import sys, os, re, difflib, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import nds32dis as N

ADDRLIKE = re.compile(r'0x[0-9a-f]+')


def norm(mn, ops, r):
    """normalised instruction text: drop pc targets and gp offsets"""
    if r.get('tgt') is not None or mn in ('j', 'jal', 'j8'):
        return mn
    if mn.endswith('.gp'):
        return mn + ' ' + ops.split(',')[0]
    o = ops.split('!')[0].strip()
    return mn + ' ' + o


def build(path):
    code = open(path, 'rb').read()
    d = N.Dis(code)
    cset, calls, jt, data = N.analyze(d)
    gp = N.find_gp(d)
    ifct = set()
    for a in cset:
        r = d.insn(a)
        if r['mn'] in ('ifcall9', 'ifcall'):
            ifct.add(r['tgt'])
    entries = sorted(t for t in calls if t in cset and t not in ifct)
    eset = set(entries)
    funcs = {}
    for e in entries:
        body = set()
        callees = []
        consts = []
        seq = []
        gpref = []
        work = [e]
        while work:
            a = work.pop()
            while a not in body and a in cset:
                if a != e and a in eset:
                    break  # ran into another function (shared tail)
                r = d.insn(a)
                body.add(a)
                ft, br, cl, ind = N.flow(r)
                mn, ops = N.eff(r)
                for t in cl:
                    if r['mn'] in ('ifcall9', 'ifcall'):
                        work.append(t)
                    else:
                        callees.append((a, t))
                for t in br:
                    if t in eset and t != e:
                        callees.append((a, t))  # tail call
                    else:
                        work.append(t)
                if ind and a in jt:
                    work.extend(jt[a])
                if not ft:
                    break
                a += r['len']
        for a in sorted(body):
            r = d.insn(a)
            mn, ops = N.eff(r)
            seq.append(norm(mn, ops, r))
            if r.get('tgt') is None:
                for im in re.findall(r'#(-?0x[0-9a-f]+|-?\d+)', ops):
                    v = int(im, 0)
                    if mn.endswith('.gp'):
                        gpref.append((gp + v) & 0xffffffff)
                    else:
                        consts.append(v)
        funcs[e] = dict(entry=e, body=sorted(body), callees=sorted(callees), consts=consts, seq=seq, gpref=gpref,
                        size=len(body), lo=min(body), hi=max(body))
    return d, funcs, gp


def sig(f):
    return '%d:%s' % (f['size'], '|'.join(f['seq'][:6]))


def main():
    p18, p25, out = sys.argv[1:4]
    res = {}
    for tag, p in (('v18', p18), ('v25', p25)):
        d, funcs, gp = build(p)
        res[tag] = (d, funcs, gp)
        with open(os.path.join(out, '%s.funcs.txt' % tag), 'w') as fo:
            fo.write('; entry  lo-hi  ninsn  ncallees  callers\n')
            callers = {}
            for e, f in funcs.items():
                for a, t in f['callees']:
                    callers.setdefault(t, set()).add(e)
            for e in sorted(funcs):
                f = funcs[e]
                fo.write('f_%x\t%x-%x\t%d\t%d\t%s\n' % (e, f['lo'], f['hi'], f['size'], len(set(t for a, t in f['callees'])),
                                                       ' '.join('f_%x' % c for c in sorted(callers.get(e, ())))))
        with open(os.path.join(out, 'callgraph.%s.txt' % tag), 'w') as fo:
            for e in sorted(funcs):
                fo.write('f_%x -> %s\n' % (e, ' '.join('f_%x' % t for t in sorted(set(t for a, t in funcs[e]['callees'])))))
    f18 = res['v18'][1]
    f25 = res['v25'][1]
    l18 = sorted(f18)
    l25 = sorted(f25)
    # 1) exact normalized-sequence hash, unique
    def h(f):
        return hash(tuple(f['seq']))
    H18, H25 = {}, {}
    for e in l18:
        H18.setdefault(h(f18[e]), []).append(e)
    for e in l25:
        H25.setdefault(h(f25[e]), []).append(e)
    m = {}
    for k, v in H18.items():
        if len(v) == 1 and len(H25.get(k, [])) == 1:
            m[v[0]] = H25[k][0]
    # 2) order alignment of the remaining runs between anchors
    s18 = [sig(f18[e]) for e in l18]
    s25 = [sig(f25[e]) for e in l25]
    sm = difflib.SequenceMatcher(None, s18, s25, autojunk=False)
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag == 'equal':
            for k in range(i2 - i1):
                m.setdefault(l18[i1 + k], l25[j1 + k])
        elif tag == 'replace' and (i2 - i1) == (j2 - j1):
            for k in range(i2 - i1):
                a, b = l18[i1 + k], l25[j1 + k]
                if a not in m and b not in m.values():
                    r = difflib.SequenceMatcher(None, f18[a]['seq'], f25[b]['seq'], autojunk=False).ratio()
                    if r > 0.5:
                        m[a] = b
    # 3) call-graph propagation (callee position in matched callers)
    for _ in range(4):
        inv = {v: k for k, v in m.items()}
        for a, b in list(m.items()):
            ca = [t for x, t in f18[a]['callees']]
            cb = [t for x, t in f25[b]['callees']]
            if len(ca) == len(cb):
                for x, y in zip(ca, cb):
                    if x in f18 and y in f25 and x not in m and y not in inv:
                        m[x] = y
                        inv[y] = x
    # 4) greedy similarity for leftovers (similar size)
    inv = {v: k for k, v in m.items()}
    u18 = [e for e in l18 if e not in m]
    u25 = [e for e in l25 if e not in inv]
    cands = []
    for a in u18:
        for b in u25:
            sa, sb = f18[a]['size'], f25[b]['size']
            if min(sa, sb) < 0.6 * max(sa, sb):
                continue
            r = difflib.SequenceMatcher(None, f18[a]['seq'], f25[b]['seq'], autojunk=False).ratio()
            if r > 0.6:
                cands.append((r, a, b))
    for r, a, b in sorted(cands, reverse=True):
        if a not in m and b not in inv:
            m[a] = b
            inv[b] = a
    inv = {v: k for k, v in m.items()}
    rows = []
    for a in l18:
        if a in m:
            b = m[a]
            sa, sb = f18[a]['seq'], f25[b]['seq']
            r = 1.0 if sa == sb else difflib.SequenceMatcher(None, sa, sb, autojunk=False).ratio()
            cdiff = sorted(set(f25[b]['consts']) ^ set(f18[a]['consts']))
            rows.append((r, a, b, len(sa), len(sb), cdiff))
    with open(os.path.join(out, 'match.txt'), 'w') as fo:
        fo.write('; v18 -> v25  similarity  ninsn18 ninsn25\n')
        for r, a, b, n1, n2, cd in sorted(rows, key=lambda x: x[1]):
            fo.write('f_%x\tf_%x\t%.3f\t%d\t%d\n' % (a, b, r, n1, n2))
        for a in l18:
            if a not in m:
                fo.write('f_%x\t-\tremoved\t%d\n' % (a, f18[a]['size']))
        for b in l25:
            if b not in inv:
                fo.write('-\tf_%x\tnew\t%d\n' % (b, f25[b]['size']))
    with open(os.path.join(out, 'changed.txt'), 'w') as fo:
        fo.write('; matched functions whose normalised code changed (similarity<1), sorted by size of change\n')
        fo.write('; sim  v18  v25  n18 n25  const-diff(sym. diff of immediates)\n')
        ch = [x for x in rows if x[0] < 1.0]
        for r, a, b, n1, n2, cd in sorted(ch, key=lambda x: (x[0] * max(x[3], x[4]) - max(x[3], x[4]))):
            fo.write('%.3f\tf_%x\tf_%x\t%d\t%d\t%s\n' % (r, a, b, n1, n2, ' '.join(str(c) for c in cd[:24])))
        fo.write('; unmatched v18: %s\n' % ' '.join('f_%x(%d)' % (a, f18[a]['size']) for a in l18 if a not in m))
        fo.write('; unmatched v25: %s\n' % ' '.join('f_%x(%d)' % (b, f25[b]['size']) for b in l25 if b not in inv))
    ident = sum(1 for x in rows if x[0] == 1.0)
    print('functions v18=%d v25=%d matched=%d identical(normalised)=%d changed=%d new=%d removed=%d' % (
        len(f18), len(f25), len(m), ident, len(rows) - ident, len(l25) - len(inv), len(l18) - len(m)))
    json.dump({'%x' % a: '%x' % b for a, b in m.items()}, open(os.path.join(out, 'match.json'), 'w'))


if __name__ == '__main__':
    main()
