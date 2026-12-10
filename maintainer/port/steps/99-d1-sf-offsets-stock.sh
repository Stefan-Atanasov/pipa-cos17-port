#!/bin/sh
# Step d1 (BUGS 275, 2026-12-09): SurfaceFlinger gets the stock OPPO time budget at 120/144 Hz: one SF phase offset
# -5 ms for late, early and earlyGl (c2 had -2.5 ms; app offsets stay +1 ms, so there is still no late/early switch).
# Stock: the user's ColorOS 17 phone (PMX110 17.0.1.204) runs SF phase -4.77 ms = SF duration 13.1 ms at 120 Hz for all
# three modes (debug.sf.*.sf.duration). With -2.5 ms SF had 10.8 ms: CPU ~1.5 ms + full-screen blur composition on the
# GPU (kgsl SF ctx: p50 1.1, p90 4.4, max 6 ms) + display prefill did not fit while launcher and apps also drew.
# Rapid open/close test (rapid_run.sh, Rich + live blur, Vulkan apps of c9), visible hitches per open/close
# (open_close_gaps.py): -2.5 ms 0.49/0.82 (2 runs) -> -5 ms 0.29/0.20 (4 runs); SF janky 1.17/2.14 -> 0.28/0.54.
# Cost: slow single opens (open_close_run.sh calc, 2.5 s apart) 0.20 -> 0.51 hitches per open, all at the first
# animation frame: idle HWC frames present one refresh early with the larger offset (SDM ignores the expected present
# time; debug.sf.hwc.min.duration 2 ms / -1 ms did not change it), the first GPU frame lands on target = one repeat.
# Tried and rejected: early-only -5 (late -2.5 or -1): late<->early switch hitches; early app -3 ms: worse in rapid.
set -eu
. "$PORT/lib.sh"
STEP=d1
BP=$T/product/etc/build.prop
need_grep '^debug.sf.high_fps_late_sf_phase_offset_ns=-2500000$' "$BP"
need_grep '^debug.sf.high_fps_early_phase_offset_ns=-2500000$' "$BP"
need_grep '^debug.sf.high_fps_early_gl_phase_offset_ns=-2500000$' "$BP"

echo "== d1 product build.prop: SF phase offset -5 ms in all modes (stock OPPO budget)"
replace_once "$BP" 'debug.sf.high_fps_late_sf_phase_offset_ns=-2500000' '# d1 (BUGS 275): stock OPPO SF budget (13.3 ms at 120 Hz), same in all modes
debug.sf.high_fps_late_sf_phase_offset_ns=-5000000'
replace_once "$BP" 'debug.sf.high_fps_early_phase_offset_ns=-2500000' 'debug.sf.high_fps_early_phase_offset_ns=-5000000'
replace_once "$BP" 'debug.sf.high_fps_early_gl_phase_offset_ns=-2500000' 'debug.sf.high_fps_early_gl_phase_offset_ns=-5000000'
forbid_grep 'phase_offset_ns=-2500000' "$BP"
grep -n 'debug.sf.high_fps' "$BP"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
