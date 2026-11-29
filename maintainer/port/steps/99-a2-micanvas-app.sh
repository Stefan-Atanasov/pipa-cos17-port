#!/bin/sh
# Step a2 (BUGS 236, user 2026-11-29): Mi Canvas (Xiaomi drawing app, com.miui.creation 3.1.7) on the first boot.
# The APK is Xiaomi's app patched for ColorOS by maintainer/micanvas/build_micanvas.sh (port-work/release, re-signed
# with the port's Mi Canvas key, so the Drive download installs over it). Same way as the 5u apps:
# system_ext/pipa_port/apps/com.miui.creation/{base.apk,version}; service.sh installs it once as a normal app (the user
# can uninstall it; it is not installed again). Pen buttons: helper 4.0 pen app list has it by default (a4).
#NEEDS: "$HERE/../../port-work/release/MiCanvas-3.1.7-cos17.apk"
set -eu
. "$PORT/lib.sh"
STEP=a2

IN=$HERE/../../port-work/release/MiCanvas-3.1.7-cos17.apk
[ "$(md5sum "$IN" | cut -d' ' -f1)" = 05e08e433f9d828dd07d7fc234b04493 ] || \
    die "$IN is not Mi Canvas build 9 (md5 05e08e43): new build? update this step"
A=$T/system_ext/pipa_port/apps
[ -d "$A" ] || die "no $A (5u)"
P=$A/com.miui.creation
[ ! -e "$P" ] || die "$P exists already"
mkdir "$P"
cp "$IN" "$P/base.apk"
echo 317 > "$P/version"
chown -R 0:0 "$P"
chmod 755 "$P"; chmod 644 "$P/base.apk" "$P/version"
find "$P" -exec setfattr -n security.selinux -v u:object_r:system_file:s0 {} +
need_grep 'bundled_apps()' "$T/system_ext/pipa_port/service.sh"
du -sh "$P"
set_layer "$STEP"
