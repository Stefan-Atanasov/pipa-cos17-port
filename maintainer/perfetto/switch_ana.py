#!/usr/bin/env python3
"""switch_ana.py trace: at each 60->high refresh switch (SF frame interval drops from ~16.7 ms), show the display
commits around it: HWC DRMAtomicReq::Commit duration and crtc_commit kthread running/blocked time (BUGS 266)."""
import sys
from perfetto.trace_processor import TraceProcessor
tp = TraceProcessor(trace=sys.argv[1]); q = lambda s: list(tp.query(s))
cm = q("select s.ts, s.dur from slice s where s.name like 'DRMAtomicReq::Commit%' order by ts")
cc = q("select utid from thread where name like 'crtc_commit%'")
pres = [r.ts for r in q("select s.ts from slice s join thread_track tt on s.track_id=tt.id join thread using(utid) join process p using(upid) where p.name like '%surfaceflinger%' and s.name like 'HwcPresentOrValidateDisplay%' order by ts")]
sw = [i for i in range(2, len(pres) - 3) if pres[i] - pres[i - 1] > 14e6 and pres[i - 1] - pres[i - 2] > 14e6 and pres[i + 2] - pres[i + 1] < 10e6]
print('switch candidates', len(sw))
for i in sw[:10]:
    t0 = pres[i]
    seq = [round((pres[j] - pres[j - 1]) / 1e6, 1) for j in range(i - 1, i + 6)]
    cmts = [round(c.dur / 1e6, 2) for c in cm if t0 - 20e6 <= c.ts <= t0 + 60e6]
    st = []
    for u in cc:
        for r in q(f"select state, sum(min(ts+dur,{int(t0+60e6)})-max(ts,{int(t0-20e6)})) d from thread_state where utid={u.utid} and ts<{int(t0+60e6)} and ts+dur>{int(t0-20e6)} group by state"):
            st.append((r.state, round(r.d / 1e6, 1)))
    print(f'switch at +{(t0-pres[0])/1e9:.2f}s: present intervals {seq} | commits ms {cmts[:8]} | crtc_commit {st}')
