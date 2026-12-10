#!/bin/sh
# Step c3 (BUGS 259, 2026-12-08): the first frames of a gesture skipped a refresh after a short pause.
# OPPO touch idle (OTI) keeps 120/144 Hz for "timeout" 3500 ms after the last touch, but drops to 60 Hz early when
# the content is idle (< "content_threshold" 10 fps for "content_gap_ms" 800 ms). So ~0.8 s after an animation ends
# the panel is at 60 Hz, and the next touch pays the switch back up: the Xiaomi panel needs ~32 ms (two 60 Hz vsyncs),
# then SurfaceFlinger's vsync model stays on the 60 Hz timeline until hardware vsync confirms the new rate, so one
# 120 Hz slot is skipped. c3 = content_gap_ms 2000: after an animation the panel stays up for 2 s (still never longer
# than the 3.5 s touch timeout, so at most +1.2 s at 120/144 Hz per interaction; the user agreed 2026-12-08).
# Live A/B (bind mount, kgest real touch, 1.5 s pauses): shade close hitches 1.53 -> 0.27 per close, touch -> first
# moving frame 55 -> 34 ms; shade open unchanged (its hitch is SystemUI's first frame, BUGS 260).
set -eu
. "$PORT/lib.sh"
STEP=c3
J=$T/system/my_product/etc/oplus_vrr_config.json
[ -f "$J" ] || die "no $J"
echo "== c3 oplus_vrr_config: content_gap_ms 800 -> 2000"
if grep -q '"content_gap_ms":2000,' "$J"; then
    echo "already 2000"
else
    replace_once "$J" '"content_gap_ms":800,' '"content_gap_ms":2000,'
fi
need_grep '"content_gap_ms":2000,' "$J"
python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' "$J"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
