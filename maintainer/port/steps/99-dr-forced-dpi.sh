#!/bin/sh
# Step dr (BUGS 324, 2026-12-16): the physical DPI follows Screen resolution Standard (forced size 1440x2304), like the
# stock real display mode switch: 247 ppi at Standard, 309 at High. Before, apps that size by inches (Gboard, OPPO
# Gallery dialogs, lock screen clock) saw an 8.8" screen at Standard instead of 11" and used smaller-screen layouts.
# Fix: maintainer/services/patch_forced_dpi.sh on system/framework/services.jar (DisplayContent.updateBaseDisplayMetrics,
# display 0 only; ratio 1 at High = unchanged). Live test 2026-12-16 (bind mount on pt238): Gboard 43.2 % of the height
# at both resolutions (was 37 % at Standard), tablet layout with Tab and arrow keys; switch both ways, no crash.
#NEEDS: "$HERE/services/patch_forced_dpi.sh"
set -eu
. "$PORT/lib.sh"
STEP=dr
echo "== dr services.jar: DPI follows the forced display size (BUGS 324)"
J=$T/system/system/framework/services.jar
[ -f "$J" ] || die "no $J"
if ls "$T/system/system/framework/oat"/*/services.* >/dev/null 2>&1; then die "prebuilt oat for services exists (4h removes it)"; fi
ANDROID_HOME=${ANDROID_HOME:-/home/${OWNER%%:*}/Android/Sdk} bash "$HERE/services/patch_forced_dpi.sh" "$J" "$R/services.jar.new"
[ -s "$R/services.jar.new" ] || die "patch failed"
cat "$R/services.jar.new" > "$J"   # in place: owner, mode and SELinux label stay
rm -f "$R/services.jar.new"
md5sum "$J"
set_layer "$STEP"
