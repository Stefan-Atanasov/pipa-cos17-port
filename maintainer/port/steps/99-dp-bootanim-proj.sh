#!/bin/sh
# Step dp (BUGS 205, 2026-12-16): hold SurfaceFlinger display projection while bootanimation runs on display 0.
# Prevents both the 1.25x down-right logo shift at Low resolution (1440x2304 forced size applied mid-boot) and
# mid-boot landscape->portrait clipping / lockscreen strip during OTA updates ("Updating ColorOS XX%").
# Fix: maintainer/services/patch_bootanim_proj.sh on system/framework/services.jar (LogicalDisplay,
# DisplayManagerService, WindowManagerService). Event-driven, zero polling, inactive once bootanim stops or boot completes.
#NEEDS: "$HERE/services/patch_bootanim_proj.sh"
set -eu
. "$PORT/lib.sh"
STEP=dp
echo "== dp services.jar: hold display projection during bootanimation (BUGS 205)"
J=$T/system/system/framework/services.jar
[ -f "$J" ] || die "no $J"
if ls "$T/system/system/framework/oat"/*/services.* >/dev/null 2>&1; then die "prebuilt oat for services exists (4h removes it)"; fi
ANDROID_HOME=${ANDROID_HOME:-/home/${OWNER%%:*}/Android/Sdk} bash "$HERE/services/patch_bootanim_proj.sh" "$J" "$R/services.jar.new"
[ -s "$R/services.jar.new" ] || die "patch failed"
cat "$R/services.jar.new" > "$J"   # in place: owner, mode and SELinux label stay
rm -f "$R/services.jar.new"
md5sum "$J"
set_layer "$STEP"
