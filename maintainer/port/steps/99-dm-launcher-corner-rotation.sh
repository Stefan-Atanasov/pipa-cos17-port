#!/bin/sh
# Step dm (BUGS 304, 2026-12-15): fix stadium corners during app open/close after portrait<->landscape rotations.
# Cause: OplusLauncher RoundCornerLoader (com.oplus.quickstep.utils.b.a()) uses currentSize.x on tablets and
# multiplies its cached corner radius in place by currentSize.x / getStableDisplaySize().x when
# oplus.software.display.resolution_switch_support is enabled (step db). pipa's panel is native portrait
# (stableDisplaySize.x = 1800), so landscape (2880) multiplies by 1.6x on every rotation (57.5 -> 91.25 -> 145
# -> 231.25 -> 370 -> 591 px).
# Fix: patch_launcher_corner_rot.py (same-size in-place dex edit, signing block kept) makes RoundCornerLoader
# always use min(currentSize.x, currentSize.y) (1800 at High, 1440 at Low in both orientations).
set -eu
. "$PORT/lib.sh"
STEP=dm
#NEEDS: "$HERE/launcher-corner/patch_launcher_corner_rot.py"
L=$T/system_ext/priv-app/OplusLauncher
[ -f "$L/OplusLauncher.apk" ] || die "no $L/OplusLauncher.apk"
echo "== launcher: RoundCornerLoader uses min(w,h) so rotations do not inflate window corner radius (BUGS 304)"
python3 -I "$HERE/launcher-corner/patch_launcher_corner_rot.py" "$L/OplusLauncher.apk" "$R/OplusLauncher.apk.new"
cat "$R/OplusLauncher.apk.new" > "$L/OplusLauncher.apk"   # in place: owner, mode and label stay
rm -f "$R/OplusLauncher.apk.new"
rm -rf "$L/oat"   # prebuilt oat would not match the dex
md5sum "$L/OplusLauncher.apk"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
