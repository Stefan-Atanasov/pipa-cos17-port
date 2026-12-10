#!/bin/sh
# Step dj (BUGS 296, 2026-12-10): Screen resolution Low: the Game Turbo panel was 1.25x too big (user screenshots:
# panel 343 px at High, 430 px at Low on the same width).
# Cause: com.oplus.games (rg9.T) uses IWindowManager.getInitialDisplayDensity(0) as the panel density on tablets.
# Stock OPPO switches resolution with a real display mode (initial density 296 at Low). Our Low is a forced size on
# the 1800x2880 mode, so the initial density stays at 370. The app is updated in /data/app, so an app patch would not
# last.
# Fix: maintainer/services/patch_initial_density.sh: WindowManagerService.getInitialDisplayDensity scales the value
# by forced/initial short side for app callers only (uid >= 10000, display 0, forced size set): 370 -> 296 at Low.
# system_server (OPPO resolution switch), Settings (system uid) and shell keep the raw value; High: no change.
# Live test 2026-12-10 (bind mount + zygote restart, pt226): Game Turbo panel at Low = same size as at High (user).
#NEEDS: "$HERE/services/patch_initial_density.sh"
set -eu
. "$PORT/lib.sh"
STEP=dj
echo "== services.jar: initial display density for apps under the Low forced size"
J=$T/system/system/framework/services.jar
[ -f "$J" ] || die "no $J"
if ls "$T/system/system/framework/oat"/*/services.* >/dev/null 2>&1; then die "prebuilt oat for services exists (4h removes it)"; fi
ANDROID_HOME=${ANDROID_HOME:-/home/${OWNER%%:*}/Android/Sdk} bash "$HERE/services/patch_initial_density.sh" "$J" "$R/services.jar.new"
[ -s "$R/services.jar.new" ] || die "patch failed"
cat "$R/services.jar.new" > "$J"   # in place: owner, mode and SELinux label stay
rm -f "$R/services.jar.new"
md5sum "$J"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
