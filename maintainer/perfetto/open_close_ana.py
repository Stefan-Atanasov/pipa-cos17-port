#!/usr/bin/env python3
# open_close_ana.py TRACE: SF janky frames (all types except None / Non Animating) per OPEN_i / CLOSE_i marker window,
# plus late app frames (App Deadline Missed) by process, from an open_close_run.sh trace.
import sys
from collections import Counter, defaultdict
from perfetto.trace_processor import TraceProcessor
tp = TraceProcessor(trace=sys.argv[1]); q = lambda s: list(tp.query(s))
sfu = (q("select upid from process where name like '%surfaceflinger%' limit 1") or q("select upid from thread where name = 'surfaceflinger' and upid is not null limit 1"))[0].upid
win = q("select ts, dur, name from slice where name glob 'OPEN_*' or name glob 'CLOSE_*' order by ts")
sf = q(f"""select a.ts, a.jank_type jt from actual_frame_timeline_slice a join process_track t on a.track_id=t.id
  where t.upid={sfu} and a.jank_type not in ('None', 'Non Animating')""")
app = q(f"""select a.ts, a.jank_type jt, p.name pn from actual_frame_timeline_slice a join process_track t on a.track_id=t.id
  join process p using(upid) where t.upid!={sfu} and a.jank_type like '%App Deadline Missed%'""")
tot = {"OPEN": Counter(), "CLOSE": Counter()}; n = Counter(); per = defaultdict(list); apps = {"OPEN": Counter(), "CLOSE": Counter()}
for w in win:
    k = w.name.split('_')[0]; n[k] += 1
    js = [j for j in sf if w.ts <= j.ts < w.ts + w.dur]
    per[k].append(len(js))
    for j in js: tot[k][j.jt.split(',')[0]] += 1
    for a in app:
        if w.ts <= a.ts < w.ts + w.dur: apps[k][(a.pn or '?').split('.')[-1]] += 1
for k in ("OPEN", "CLOSE"):
    if not n[k]: continue
    s = sum(per[k])
    print(f"{k:5} x{n[k]}: SF janky {s} ({s/n[k]:.2f} per action, clean actions {sum(1 for x in per[k] if x == 0)}/{n[k]}) {dict(tot[k].most_common())}")
    print(f"       late app frames: {dict(apps[k].most_common(6))}")
