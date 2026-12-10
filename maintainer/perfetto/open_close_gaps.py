#!/usr/bin/env python3
# open_close_gaps.py TRACE: what the eye sees in an open_close_run.sh trace. Per OPEN_i / CLOSE_i window:
#  * motion delay: action start -> first present of a moving window leash (transition-leash layer frames)
#  * hitches: inside the animation (first to last leash frame) a gap between two SF presents longer than 1.5 refresh
#    periods = the screen kept the same picture for one or more extra refreshes.
#  * REAL line (BUGS 280, 2026-12-09): the same gaps counted on the display's present fences (OPLUS SF logs each
#    signalled present time as VsyncPredictionError actualNs, CLOCK_MONOTONIC; the clock snapshot maps it to trace
#    time). FrameTimeline misses frames now and then (gap that was never on screen) and logs an early-presented frame
#    at its early time, so trust REAL; the FrameTimeline lines stay for comparison with older notes.
import sys, re, statistics
from collections import Counter
from perfetto.trace_processor import TraceProcessor
tp = TraceProcessor(trace=sys.argv[1]); q = lambda s: list(tp.query(s))
sfu = (q("select upid from process where name like '%surfaceflinger%' limit 1") or q("select upid from thread where name = 'surfaceflinger' and upid is not null limit 1"))[0].upid
win = q("select ts, dur, name from slice where name glob 'OPEN_*' or name glob 'CLOSE_*' order by ts")
pres = sorted(r.p for r in q(f"""select a.ts + a.dur p from actual_frame_timeline_slice a join process_track t on a.track_id=t.id
  where t.upid={sfu} and a.present_type != 'Dropped Frame'"""))
leash = sorted(r.p for r in q(f"""select a.ts + a.dur p from actual_frame_timeline_slice a join process_track t on a.track_id=t.id
  where t.upid!={sfu} and a.layer_name glob '*transition-leash*'"""))
exp = sorted(r.ts for r in q(f"select ts from expected_frame_timeline_slice e join process_track t on e.track_id=t.id where t.upid={sfu}"))
out = {"OPEN": [], "CLOSE": []}
for w in win:
    k = w.name.split('_')[0]
    L = [x for x in leash if w.ts <= x < w.ts + w.dur]
    if len(L) < 3: out[k].append(None); continue
    e = [x for x in exp if w.ts <= x < w.ts + w.dur]; per = sorted(b - a for a, b in zip(e, e[1:])); per = per[len(per)//4]
    p = [x for x in pres if L[0] - per/2 <= x <= L[-1] + per/2]
    # the gap from the last still frame to the first moving frame is start delay, not a hitch: start at the first leash frame
    p = [x for x in p if x >= L[0] - 1e6]
    gaps = [b - a for a, b in zip(p, p[1:]) if b - a > 1.5 * per]
    out[k].append((len(gaps), sum(round(g / per) - 1 for g in gaps), (L[0] - w.ts) / 1e6, (L[-1] - L[0]) / 1e6, len(p)))
for k in ("OPEN", "CLOSE"):
    r = [x for x in out[k] if x]
    if not r: continue
    h = sum(x[0] for x in r); m = sum(x[1] for x in r)
    print(f"{k:5} x{len(r)} (no leash: {len(out[k]) - len(r)}): hitches {h} ({h/len(r):.2f}/action, {m} missed refreshes), clean {sum(1 for x in r if x[0]==0)}/{len(r)}; "
          f"motion delay med {statistics.median(x[2] for x in r):.0f} ms; animation {statistics.median(x[3] for x in r):.0f} ms, {statistics.median(x[4] for x in r):.0f} frames")


# present-fence truth (see header)
snap = {}
for r in q("select snapshot_id sid, clock_id cid, clock_value v from clock_snapshot where clock_id in (3, 6)"):
    snap.setdefault(r.sid, {})[r.cid] = r.v
offs = sorted(d[6] - d[3] for d in snap.values() if 3 in d and 6 in d)
fen = sorted(set(int(m.group(1)) for r in q("select name from slice where name glob 'VsyncPredictionError*'")
                 if (m := re.search(r'actualNs= (\d+)', r.name))))
if offs and fen:
    off = offs[len(offs) // 2]; fen = [f + off for f in fen]
    real = {"OPEN": [], "CLOSE": []}
    for w in win:
        k = w.name.split('_')[0]
        L = [x for x in leash if w.ts <= x < w.ts + w.dur]
        if len(L) < 3: continue
        e = [x for x in exp if w.ts <= x < w.ts + w.dur]; per = sorted(b - a for a, b in zip(e, e[1:])); per = per[len(per)//4]
        f = [x for x in fen if L[0] - per/2 - 1e6 <= x <= L[-1] + per/2]
        real[k].append(sum(1 for a, b in zip(f, f[1:]) if b - a > 1.5 * per))
    for k in ("OPEN", "CLOSE"):
        r = real[k]
        if r: print(f"REAL {k:5} x{len(r)}: repeats {sum(r)} ({sum(r)/len(r):.2f}/action), clean {sum(1 for x in r if x == 0)}/{len(r)} (present fences)")
else:
    print("REAL: no present fences in this trace (needs OPLUS SF VsyncPredictionError slices, gfx atrace)")
