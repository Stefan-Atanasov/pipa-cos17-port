#!/bin/sh
# Step dh (BUGS 294, 2026-12-10): calls from an iPhone through O+ Connect / plain Bluetooth hands-free work since d8
# (BUGS 285), but the caller hears an echo of themselves.
# Cause: the tablet is the hands-free unit; on connect AOSP HeadsetClientStateMachine sends AT+NREC=0 to the phone
# ("I cancel the echo myself, switch yours off"). Our HFP audio is a DSP loopback (d8): it never passes the audio
# HAL, so neither the DSP EC (does not work on pipa, BUGS 27) nor the software AEC (aecshim, 5w) sees it.
# Fix: maintainer/hfpfix/patch_bt_nrec.py (same-size dex edit in Bluetooth.apk, signing block kept): AT+NREC is
# never sent, so the phone keeps its own echo canceller / noise reduction on, as with a simple car kit.
# OPPO phones use OPPO call relay over Wi-Fi (aecshim path): not affected.
# Live test 2026-12-10 (bind mount, pt225): Bluetooth starts, odex skipped (patched dex runs), no crash.
set -eu
. "$PORT/lib.sh"
STEP=dh
#NEEDS: "$HERE/hfpfix/patch_bt_nrec.py"
B=$T/system/system/app/Bluetooth
[ -f "$B/Bluetooth.apk" ] || die "no $B/Bluetooth.apk"
echo "== Bluetooth: hands-free client keeps the phone's echo canceller (no AT+NREC=0)"
python3 -I "$HERE/hfpfix/patch_bt_nrec.py" "$B/Bluetooth.apk" "$R/Bluetooth.apk.new"
cat "$R/Bluetooth.apk.new" > "$B/Bluetooth.apk"   # in place: owner, mode and label stay
rm -f "$R/Bluetooth.apk.new"
rm -rf "$B/oat"   # prebuilt oat would not match the dex
md5sum "$B/Bluetooth.apk"   # pt225 base bad4002c... -> 58f80a73... (the live-tested APK)

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
