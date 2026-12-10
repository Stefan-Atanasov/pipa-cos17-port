#!/bin/sh
# Step c2 (BUGS 258 + 257, 2026-12-08 smoothness pass; user goal: Smooth = 0 dropped frames, only the GPU may limit).
# * product build.prop: one SurfaceFlinger timing for every frame at 120/144 Hz: late = early = earlyGl SF offset
#   -2.5 ms, app offsets 1 ms (2l had late -4 (vendor), early/earlyGl -6.5, early app -1.5). Each late<->early switch
#   and each "early present" (HW frame done before the previous vsync at -4 ms) <-> on-target change slipped one refresh
#   inside the open/close animations. maintainer/perfetto/open_close_run.sh (20 icon taps + home gestures, warm),
#   hitches per open/close at 120 Hz, Smooth: 2l 1.05/0.30, -4 0.35/0.20, -2.5 0.10-0.20/0.15-0.20 (19/20 clean);
#   Rich: 2l 2.44/0.63, -2.5 1.21/1.05 (GPU-bound). Present delay 12.1 -> 10.6 ms (less latency).
# * pipa_port.rc (step 2e copies it): sys.oplus.cpuctl_extension=true at post-fs-data = what stock does with an empty
#   OPPO reserve1 partition (pipa has none): SystemUI, display (SF + composer), mem (kswapd) cpuctl groups as stock.
set -eu
. "$PORT/lib.sh"
STEP=c2
SE=$T/system_ext
BP=$T/product/etc/build.prop
V=-2500000
need_grep 'debug.sf.high_fps_early_phase_offset_ns=-6500000' "$BP"
echo "== product build.prop: SF offsets $V everywhere (replaces the 2l values)"
grep -v -e '^debug.sf.high_fps_early_phase_offset_ns=' -e '^debug.sf.high_fps_early_gl_phase_offset_ns=' \
    -e '^debug.sf.high_fps_early_app_phase_offset_ns=' -e '^debug.sf.high_fps_early_gl_app_phase_offset_ns=' \
    -e '^debug.sf.high_fps_late_sf_phase_offset_ns=' -e '^debug.sf.high_fps_late_app_phase_offset_ns=' \
    -e '^# pipa port 2l: SF timing' "$BP" > "$BP.c2"
printf '%s\n' '# pipa port c2 (BUGS 258): one SF timing for all frames at 120/144 Hz (no late/early switch, no early present)' \
    "debug.sf.high_fps_late_sf_phase_offset_ns=$V" "debug.sf.high_fps_early_phase_offset_ns=$V" \
    "debug.sf.high_fps_early_gl_phase_offset_ns=$V" 'debug.sf.high_fps_late_app_phase_offset_ns=1000000' \
    'debug.sf.high_fps_early_app_phase_offset_ns=1000000' 'debug.sf.high_fps_early_gl_app_phase_offset_ns=1000000' >> "$BP.c2"
cat "$BP.c2" > "$BP"; rm -f "$BP.c2"   # in place: owner, mode and label stay
need_grep "debug.sf.high_fps_late_sf_phase_offset_ns=$V" "$BP"
need_grep 'debug.sf.predict_hwc_composition_strategy=1' "$BP"
forbid_grep 'phase_offset_ns=-6500000' "$BP"
grep -n 'debug.sf' "$BP"

echo "== pipa_port.rc: cpuctl extension"
need_grep 'setprop sys.oplus.cpuctl_extension true' "$SE/etc/init/pipa_port.rc"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
