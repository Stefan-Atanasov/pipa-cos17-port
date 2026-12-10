#!/usr/bin/env python3
# boost_cov.py TRACE: during OPEN_/CLOSE_ windows (rapid.sh markers): GPU frequency time share (kgsl_pwrlevel or
# gpu_frequency) and the libperfmgr node counters (atrace "power": N:<node>) that were non-default, as time share.
import sys
from perfetto.trace_processor import TraceProcessor
tp=TraceProcessor(trace=sys.argv[1]); q=lambda s: list(tp.query(s))
w=q("select min(ts) a, max(ts+dur) b from slice where name like 'OPEN_%' or name like 'CLOSE_%'")[0]
A,B=w.a,w.b; T=(B-A)/1e9
print(f'window {T:.1f} s')
def share(track_where, label):
    rows=q(f"""select c.ts, c.value, t.name tn from counter c join counter_track t on c.track_id=t.id where {track_where} order by t.name, c.ts""")
    by={}
    for r in rows: by.setdefault(r.tn,[]).append((r.ts,r.value))
    for tn,v in sorted(by.items()):
        acc={}
        for i,(ts,val) in enumerate(v):
            end=v[i+1][0] if i+1<len(v) else B
            s,e=max(ts,A),min(end,B)
            if e>s: acc[val]=acc.get(val,0)+(e-s)
        tot=sum(acc.values()) or 1
        print(f'  {label} {tn[:40]:40}', ', '.join(f'{k:g}:{100*x/tot:.0f}%' for k,x in sorted(acc.items())))
share("t.name like '%gpufreq%' or t.name like 'gpu%freq%' or t.name like '%GPU%Freq%'", 'GPU')
share("t.name like 'N:%'", 'perfmgr')
