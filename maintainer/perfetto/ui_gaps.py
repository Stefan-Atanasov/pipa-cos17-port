#!/usr/bin/env python3
# ui_gaps.py TRACE [-v]: per OPEN_i / CLOSE_i window (ui_actions.sh / open_close.sh markers), what the eye sees:
#  * delay: first touch DOWN (InputDispatcher) -> next SF present
#  * runs: SF presents split at gaps > 120 ms (= motion stopped); inside a run a gap > 1.5 refresh = hitch
#  WIN_MS=700: only the first 700 ms after the touch (skips 60 fps tails of frame-rate-category "normal")
#  * jank: SF frametimeline jank types of the presents in the window (who missed)
import sys, os, statistics
WIN = float(os.environ.get('WIN_MS', '0')) * 1e6   # count hitches only this long after the touch DOWN (0 = whole window)
from collections import Counter
from perfetto.trace_processor import TraceProcessor
tp = TraceProcessor(trace=sys.argv[1]); q = lambda s: list(tp.query(s)); V = '-v' in sys.argv
sfu = (q("select upid from process where name like '%surfaceflinger%' limit 1") or q("select upid from thread where name = 'surfaceflinger' and upid is not null limit 1"))[0].upid
win = q("select ts, dur, name from slice where name glob 'OPEN_*' or name glob 'CLOSE_*' order by ts")
pres = q(f"""select a.ts + a.dur p, a.jank_type j from actual_frame_timeline_slice a join process_track t on a.track_id=t.id
  where t.upid={sfu} and a.present_type != 'Dropped Frame' order by p""")
downs = sorted(r.ts for r in q("select ts from slice where name glob 'dispatchMotion:DOWN*'"))
exp = sorted(r.ts for r in q(f"select ts from expected_frame_timeline_slice e join process_track t on e.track_id=t.id where t.upid={sfu}"))
out = {"OPEN": [], "CLOSE": []}; jank = {"OPEN": Counter(), "CLOSE": Counter()}
for w in win:
    k = w.name.split('_')[0]
    P = [r for r in pres if w.ts <= r.p < w.ts + w.dur]
    if len(P) < 3: out[k].append(None); continue
    e = [x for x in exp if w.ts <= x < w.ts + w.dur]; per = sorted(b - a for a, b in zip(e, e[1:])); per = per[len(per)//4] if per else 8.33e6
    p = [r.p for r in P]; hz = 1e9 / per
    d0 = next((x for x in downs if w.ts <= x < w.ts + w.dur), w.ts)
    gaps = [(a, b - a) for a, b in zip(p, p[1:]) if 1.5 * per < b - a <= 120e6 and (not WIN or a < d0 + WIN)]
    for r in P:
        if r.j and r.j != 'None' and (not WIN or r.p < d0 + WIN): jank[k][r.j] += 1
    p1 = next((x for x in p if x > d0), p[0])
    out[k].append((len(gaps), sum(round(g / per) - 1 for _, g in gaps), (p1 - d0) / 1e6, len(p), hz))
    if V and gaps: print(f"  {w.name} {hz:.0f}Hz: " + ", ".join(f"+{(a - w.ts)/1e6:.0f}ms {g/1e6:.1f}ms" for a, g in gaps))
for k in ("OPEN", "CLOSE"):
    r = [x for x in out[k] if x]
    if not r: continue
    h = sum(x[0] for x in r); m = sum(x[1] for x in r)
    print(f"{k:5} x{len(r)} (no frames: {len(out[k]) - len(r)}): hitches {h} ({h/len(r):.2f}/action, {m} missed refreshes), clean {sum(1 for x in r if x[0]==0)}/{len(r)}; "
          f"delay med {statistics.median(x[2] for x in r):.0f} ms; frames med {statistics.median(x[3] for x in r):.0f}; Hz {Counter(round(x[4]) for x in r).most_common(3)}")
    print(f"      SF jank: {dict(jank[k].most_common(6))}")
