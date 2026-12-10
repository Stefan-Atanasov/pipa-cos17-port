#!/usr/bin/env python3
"""kgsl_fence.py kf.txt: display commit fence waits (crtc_commit) vs the kgsl GPU job they wait for (BUGS 265).
Per wait-length bucket: when the job was queued / submitted relative to the wait, GPU run time, who submitted it,
sync dependencies and preemption around it."""
import re, sys, statistics as st, bisect
from collections import Counter
pat = re.compile(r'^\s*(.+?)-(\d+)\s+\[(\d+)\]\s+\S+\s+([\d.]+): (\w+): (.*)$')
kv = lambda s: dict(re.findall(r'(\w+)=(\S+)', s))
ev = []
for l in open(sys.argv[1], errors='replace'):
    m = pat.match(l)
    if m: ev.append((float(m.group(4)), m.group(1), m.group(5), m.group(6)))
print(Counter(n for _, _, n, _ in ev))
q, sub, ret, subth, syn = {}, {}, {}, {}, {}
for t, th, n, a in ev:
    d = kv(a); k = (d.get('ctx') or d.get('id'), d.get('ts') or d.get('timestamp'))
    if n == 'adreno_cmdbatch_queued': q.setdefault(k, t)
    elif n == 'adreno_cmdbatch_submitted': sub[k] = t; subth[k] = th
    elif n == 'adreno_cmdbatch_retired': ret[k] = (t, d)
    elif n.startswith('syncpoint') or n == 'adreno_cmdbatch_sync': syn.setdefault(k, []).append((t, n, a))
ws, waits = {}, []
for t, th, n, a in ev:
    if n == 'dma_fence_wait_start': ws[th] = (t, kv(a))
    elif n == 'dma_fence_wait_end' and th in ws:
        t0, d = ws.pop(th); waits.append((t0, (t - t0) * 1e3, d))
print('waits', len(waits), Counter(re.sub(r'\(\d+\)', '', w[2].get('timeline', '?')) for w in waits).most_common(4))
pre = [(t, n, a) for t, th, n, a in ev if n.startswith('adreno_preempt')]
pts = [p[0] for p in pre]
sig = [(t, kv(a)) for t, th, n, a in ev if n == 'dma_fence_signaled']; sts = [s[0] for s in sig]
for lo, hi in [(0, 2), (2, 4), (4, 50)]:
    rows = []
    for t0, dur, d in waits:
        if not lo <= dur < hi: continue
        ctx = re.search(r'kgsl-3d0_(\d+)', d.get('timeline', '')); k = (ctx.group(1) if ctx else None, d.get('seqno'))
        if k in sub and k in ret and k in q:
            r, dr = ret[k]
            rows.append(((q[k] - t0) * 1e3, (sub[k] - q[k]) * 1e3, (int(dr['retire']) - int(dr['start'])) / 19.2e3, subth[k], k))
    if not rows: continue
    med = lambda i: st.median(x[i] for x in rows)
    print(f'wait {lo}-{hi} ms: n={len(rows)} queued-after-wait {med(0):.2f}  queued->submitted {med(1):.2f}  GPU run {med(2):.2f}  submitters {dict(Counter(x[3] for x in rows))}')
    if lo >= 4:
        for x in rows[:8]:
            k = x[4]; s0, s1 = q[k], sub[k]
            sy = [(round((t - s0) * 1e3, 2), n, a[:90]) for t, n, a in syn.get(k, [])]
            pr = [(round((pre[i][0] - s0) * 1e3, 2), pre[i][1], pre[i][2][:60]) for i in range(bisect.bisect_left(pts, s0 - 0.001), bisect.bisect_right(pts, s1))][:4]
            i = bisect.bisect_right(sts, s1) - 1
            last = re.sub(r'\(\d+\)', '', sig[i][1].get('timeline', '?')) if i >= 0 and s1 - sig[i][0] < 0.0005 else None
            print(f'   job {k}: queued->sub {x[1]:.2f} ms; sync {sy[:3]}; preempt {pr}; signalled just before submit: {last}')
