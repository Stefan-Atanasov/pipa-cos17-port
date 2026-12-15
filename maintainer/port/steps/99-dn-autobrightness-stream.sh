#!/bin/sh
# Step dn (BUGS 322, 2026-12-15): fix auto-brightness stalling after light step changes.
# Cause: Xiaomi's android.sensor.light (tcs3701, type 5) is on-change: after a drop to 0 lx (or any steady level) it
# emits a single event and goes silent. ColorOS OplusBrightnessAmbientAdapter (LuxQueueProcess / StabilityProcess)
# expects continuous lux samples over its 2-4 s trend window, so brightness stayed frozen for 35-78+ s.
# Fix: maintainer/ambientlux/patch_autobrightness.sh patches oplus-services.jar:
#   - DisplayManagerServiceExtImpl: use continuous tcs3701 front_cct_strm (33171089, 5 Hz, same calibrated lux in
#     values[0], already open when Adaptive tone is on) with fallback to type 5.
#   - LuxEvent$1: copy only values[0] into a fresh float[7] (avoids array aliasing + keeps mIRRatio slot 6 = 0).
#   - OplusBrightnessPhoneStateManager: disable screen-off light sensor always-on (0 wakeups while screen is off).
#NEEDS: "$HERE/ambientlux/patch_autobrightness.sh" "$HERE/ambientlux/edit_autobrightness.py" "$PIPA_ROOT/tools/smali/baksmali-2.5.2.jar"
set -eu
. "$PORT/lib.sh"
STEP=dn
echo "== auto-brightness: continuous tcs3701 lux stream + screen-off unregister (BUGS 322)"

J=$T/system/system/framework/oplus-services.jar
[ -f "$J" ] || die "no $J"
if ls "$T/system/system/framework/oat"/*/oplus-services.* >/dev/null 2>&1; then die "prebuilt oat for oplus-services exists"; fi
ANDROID_HOME=${ANDROID_HOME:-/home/${OWNER%%:*}/Android/Sdk} bash "$HERE/ambientlux/patch_autobrightness.sh" "$J" "$R/oplus-services.jar.new"
[ -s "$R/oplus-services.jar.new" ] || die "patch failed"
cat "$R/oplus-services.jar.new" > "$J"   # in place: owner, mode and SELinux label stay
rm -f "$R/oplus-services.jar.new"
md5sum "$J"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
