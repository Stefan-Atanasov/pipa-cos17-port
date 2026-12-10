#!/bin/sh
# Step c1 (BUGS 251, 2026-12-08): video in Opera/Chrome stuttered at 120, 144 Hz and Auto (fine in the 60 Hz mode).
# OPPO touch idle (OTI, HW strategy) puts the panel to 60 Hz ~2.5 s after the last touch when the content runs below
# 45 fps (a playing video). With "ignore_emitevent": true SurfaceFlinger does not send this mode change to the apps:
# Display.getRefreshRate() still says 120/144. Chromium picks its video frames for the rate it was told, gets vsyncs at
# 60 and shows a 24 fps video at 20 fps (one frame of six dropped; perfetto frametimeline 2026-12-07: 20.0 fps in
# Auto, High and 144; 24.0 fps in the 60 Hz mode). false = the AOSP behaviour (every mode change goes to the apps).
# Live test (bind mount, reboot): 24/25/30 fps videos at their full rate in Auto, High and 144 (2:3 / 2:2 cadence as
# in the 60 Hz mode); Settings scroll from idle 0.44-0.65 % janky frames vs 0.44-0.71 % without (no change). The
# panel switches as before (same OTI decisions): no battery change.
set -eu
. "$PORT/lib.sh"
STEP=c1
J=$T/system/my_product/etc/oplus_vrr_config.json
[ -f "$J" ] || die "no $J"
echo "== c1 oplus_vrr_config: ignore_emitevent false"
if grep -q '"ignore_emitevent": false' "$J"; then
    echo "already false"
else
    replace_once "$J" '"ignore_emitevent": true,' '"ignore_emitevent": false,'
fi
need_grep '"ignore_emitevent": false,' "$J"
python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' "$J"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
