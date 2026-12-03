#!/bin/sh
# Step b6 (BUGS 247, user 2026-12-02 "add it as well / check how opex works / original updater back?"): OPPO hotfix
# 17.0.1.201Patch01 (opex ovl_update_6224, for OPD2515_11.C.09_1090_202611052354 only) in the ROM.
# * On stock the OPPO updater downloads it with the C.09 update; init mounts its opex.img over
#   /system_ext/priv-app/OplusLauncher/ (opex.cfg ovlList). It holds one file: OplusLauncher.apk, same version 17.5.5
#   (versionCode 170050005), same OPPO certificate (SHA-256 e4980240...). Method diff against the C.09 APK: 8 methods
#   changed (folder glass background, page indicator, hotseat/taskbar size, one Recents helper), +1/-3 methods,
#   class names unchanged.
# * Installed as is, the overlay would hide the port's launcher patches (4e 4v 5g 7k 7l 7p 7s 9w b3): that is one reason
#   the port has no OPPO updater. Here the patched APK replaces the donor APK BEFORE the launcher steps (58-4e is the
#   first), so every launcher patch applies on top of OPPO's fix.
# * Source: server reply of the C.07 -> C.09 firmware query (tools/OPlus-Tracker tomboy_pro.py); zip sha256
#   191607ec...cbb36 (port-work/sota/opex-6224/). A new donor stops the step: check its opex (maintainer/sota_check.sh).
# Blob (not in git, 51 MB): $P/blobs/OplusLauncher-17.5.5-opex6224.apk  md5 2d57880ec2b163d39ce451edb5fc0264
# (backup copy: /mnt/reference/pipa/port-work/blobs/)
#NEEDS: "$P/blobs/OplusLauncher-17.5.5-opex6224.apk"
set -eu
. "$PORT/lib.sh"
STEP=b6
NEW=$P/blobs/OplusLauncher-17.5.5-opex6224.apk
[ "$(md5sum < "$NEW" | cut -d' ' -f1)" = 2d57880ec2b163d39ce451edb5fc0264 ] || die "blob md5 mismatch: $NEW"
D=$T/system_ext/priv-app/OplusLauncher
A=$D/OplusLauncher.apk
[ -f "$A" ] || die "no $A"
old=$(md5sum < "$A" | cut -d' ' -f1)
# C.09 donor launcher 17.5.5 before the hotfix
[ "$old" = 8d57ee267d1de93b941b09ecf5e95122 ] || die "$A: md5 $old is not the C.09 launcher: new donor? check its opex, update or drop b6"
echo "== b6 OplusLauncher: C.09 17.5.5 -> 17.0.1.201Patch01 (opex ovl_update_6224)"
cat "$NEW" > "$A"          # in place (cat >): owner, mode and SELinux label stay
rm -rf "$D/oat"
unzip -tq "$A" >/dev/null || die "$A: zip test failed"
md5sum "$A"
set_layer "$STEP"
