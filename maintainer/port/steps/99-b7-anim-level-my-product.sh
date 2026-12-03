#!/bin/sh
# Step b7 (2026-12-03, v11 clean-flash test, user: "gesture to go home broken"): after a clean install the home gesture
# did nothing until one swipe finished a Recents transition.
# * Cause: OPPO's my_product/build.prop sets persist.sys.oplus.anim_level=1, and init loads my_product after
#   system_ext, so 7q's =3 never applied. At the first boot the launcher (and SystemUI) started at tier 1; the
#   pipa_port service (anim_check) then set 3 and force-stopped the launcher while the setup wizard was on screen
#   (log "launcher animation tier -> 3 (boot, launcher restarted)", a launcher transition aborted just before). The new
#   launcher's gesture service kept a stuck Recents state: each swipe became TYPE_RESET_GESTURE / TYPE_NO_OP.
# * Fix: my_product's default is 3 too, so every process starts at tier 3 from the first boot and anim_check has
#   nothing to change (no launcher restart). A value in /data/property (persistent) still wins, as before.
set -eu
. "$PORT/lib.sh"
STEP=b7
BP=$T/system/my_product/build.prop
[ -f "$BP" ] || die "no $BP"
need_grep '^persist.sys.oplus.anim_level=' "$BP"
sed 's/^persist\.sys\.oplus\.anim_level=.*/persist.sys.oplus.anim_level=3/' "$BP" > "$R/bp.b7"
cat "$R/bp.b7" > "$BP"; rm -f "$R/bp.b7"     # in place: label, owner and mode stay
forbid_grep '^persist.sys.oplus.anim_level=[0124]' "$BP"
need_grep '^persist.sys.oplus.anim_level=3$' "$BP"
grep -n '^persist.sys.oplus.anim_level=' "$BP"
set_layer "$STEP"
