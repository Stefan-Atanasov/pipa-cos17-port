#!/bin/sh
# Step dq (BUGS 305, 2026-12-16): set stock SD870 screen recording refresh rate default to 60 Hz
# ("virtual:com.oplus.screenrecorder": 2 in /my_product/etc/oplus_vrr_config.json) so 1440x2304@60 recording
# has 0 freezes >50 ms on Adreno 650, plus Pipa Helper 4.9 Display & Effects toggle (60 Hz default / 120 Hz)
# synced to Settings.System.multi_device_reduce_refresh_rate by service.sh rec_rate_check().
#NEEDS: "$HERE/../helper/out/PipaHelper.apk"
set -eu
. "$PORT/lib.sh"
STEP=dq
echo "== dq screen recording 60 Hz default + Pipa Helper refresh rate toggle (BUGS 305)"
J=$T/system/my_product/etc/oplus_vrr_config.json
[ -f "$J" ] || die "no $J"
need_grep '"virtual:com\.oplus\.screenrecorder": 3' "$J"
sed 's/"virtual:com\.oplus\.screenrecorder": 3/"virtual:com.oplus.screenrecorder": 2/' "$J" > "$R/oplus_vrr_config.json.new"
cat "$R/oplus_vrr_config.json.new" > "$J"   # in place: owner, mode and SELinux label stay
rm -f "$R/oplus_vrr_config.json.new"
need_grep '"virtual:com\.oplus\.screenrecorder": 2' "$J"
forbid_grep '"virtual:com\.oplus\.screenrecorder": 3' "$J"

SE=$T/system_ext
need_grep 'rec_rate_check' "$SE/pipa_port/service.sh"
need_grep 'pipa_rec_120' "$SE/pipa_port/service.sh"

A=$T/system/system/priv-app/PipaHelper/PipaHelper.apk
cmp -s "$A" "$HERE/../helper/out/PipaHelper.apk" || die "$A: not the current helper build"
unzip -p "$A" 'classes*.dex' | grep -aq 'pipa_rec_120' || die "$A: missing pipa_rec_120 toggle"
set_layer "$STEP"
