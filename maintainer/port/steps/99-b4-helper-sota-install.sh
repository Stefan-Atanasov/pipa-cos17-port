#!/bin/sh
# Step b4 (user 2026-12-02, decision "B": OPPO SOTA app updates in Pipa Helper): helper 4.2 installs the SOTA APKs
# itself (Sota.java: PackageInstaller session, no user prompt). That needs android.permission.INSTALL_PACKAGES
# (signature|privileged). The port has no ro.control_privapp_permissions, so the permission is granted without an
# allowlist entry, but the allowlist stays the complete list of the helper's privileged permissions (2e wrote it).
# The helper APK itself comes from 2e (helper/out/PipaHelper.apk): this step checks that it is 4.2 or later.
# Not done (user 2026-12-02): helper self-update. The helper is persistent and OTA ships it (BUGS 247).
set -eu
. "$PORT/lib.sh"
STEP=b4
X=$T/system/system/etc/permissions/privapp-permissions-pipa-helper.xml
A=$T/system/system/priv-app/PipaHelper/PipaHelper.apk
[ -f "$X" ] || die "no $X (step 2e)"
[ -f "$A" ] || die "no $A (step 2e)"

echo "== b4 helper: SOTA install (Sota.java) in the image"
if ! unzip -p "$A" 'classes*.dex' | grep -aq '/sotaUpdate/v1'; then die "$A: no Sota.java (helper older than 4.2)"; fi
md5sum "$A"

echo "== b4 privapp allowlist: INSTALL_PACKAGES"
if grep -q 'android.permission.INSTALL_PACKAGES' "$X"; then
    echo "already in $X"
else
    need_grep 'android.permission.WRITE_SECURE_SETTINGS' "$X"
    need_grep '</privapp-permissions>' "$X"
    # 2e writes <permission name="..."/> lines: add one before the end of the helper's block
    awk '!d && /<\/privapp-permissions>/ { print "        <!-- b4: SOTA app updates (helper 4.2 Sota.java) -->";
        print "        <permission name=\"android.permission.INSTALL_PACKAGES\" />"; d = 1 } { print }' "$X" > "$R/privapp.xml"
    cat "$R/privapp.xml" > "$X"      # in place (cat >): owner, mode and SELinux label stay
    rm -f "$R/privapp.xml"
fi
need_grep 'android.permission.INSTALL_PACKAGES' "$X"
python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' "$X" || die "$X: not valid XML"
cat "$X"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
