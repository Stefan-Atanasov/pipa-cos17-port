#!/bin/sh
# Step b3 (BUGS 246, user 2026-12-02 on pt197: "Recents with floating bugged?"): at the port's animation level 3 a
# floating window stayed big on top of Recents, over its own card (Rich = level 2 was fine, user test). Cause
# (launcher debug log, persist.sys.assert.panic): OplusLauncher runs swipe-to-Recents through its animation engine
# only when anim_level is not 3/4 (xy.s0() on C.09). Only the engine path ends the floating windows' animation with
# SWIPE_TO_TILE (finish type TYPE_ENTER_TILE -> system_server keeps them as panorama cards); the old path finishes
# with TYPE_KEEP_STATE_SAME and system_server puts the window back at its floating position. OPPO ships tablet
# panorama only at level 1/2; the port runs level 3 with panorama (9v/9w). maintainer/flexwin/patch_recents_engine.py
# makes that one switch ignore the level (same-size in-place dex patch, like 9w). Other level-3 savings stay.
# Live test (pt197 + bind mount, level 3): two floating windows -> Recents shows both as cards, log SWIPE_TO_TILE /
# TYPE_ENTER_TILE / switchStateByFinishType TYPE_ENTER_RECENT. 7l keeps guarding the APK (versionCode 179999012).
#NEEDS: "$HERE/flexwin/patch_recents_engine.py" "$HERE/jar-edits/venv/bin/python"
set -eu
. "$PORT/lib.sh"
STEP=b3
echo "== b3 launcher: swipe-to-Recents animation engine at anim level 3 (panorama floating windows)"
A=system_ext/priv-app/OplusLauncher/OplusLauncher.apk
F=$T/$A
[ -f "$F" ] || die "no $F"
"$HERE/jar-edits/venv/bin/python" -I "$HERE/flexwin/patch_recents_engine.py" "$F" "$R/recents.apk"
[ -s "$R/recents.apk" ] || die "patch failed for $A"
cat "$R/recents.apk" > "$F"          # in place (cat >): owner, mode and SELinux label stay
rm -f "$R/recents.apk"
rm -rf "$(dirname "$F")/oat"
unzip -tq "$F" >/dev/null || die "$A: zip test failed"
md5sum "$F"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
