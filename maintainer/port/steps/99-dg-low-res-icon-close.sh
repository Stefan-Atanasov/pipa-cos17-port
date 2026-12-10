#!/bin/sh
# Step dg (BUGS 208, 2026-12-10): Screen resolution Low: the app close animation landed as a square-ish icon that
# snapped round after the animation (user: Calculator and other apps, Low only).
# Cause (launcher debug log, persist.sys.assert.panic): OplusLauncher's IconDrawableLoader marks an icon "support1px"
# when the corner radius measured from its bitmap matches the calculated one; the close then uses the 1px-exact
# floating icon (IconDrawableView, supportIconExtended). At Low (fake resolution, SurfaceFlinger scales 1.25x) the
# Calculator icon matches (support1px true) and the 1px path lands square; at High it does not match and the scaled
# floating icon (IconScaleDrawable) is used: no jump. Window corner radii are the same at both (end 31 % of the icon).
# Fix: maintainer/launcher-1px/patch_launcher_1px.py (same-size dex edit, signing block kept): the match result is
# always false, so every app icon takes the scaled floating icon, as at High.
# Live test 2026-12-10 (bind mount, pt223, Low): support1px false, supportIconExtended false, frames round to the end.
set -eu
. "$PORT/lib.sh"
STEP=dg
#NEEDS: "$HERE/launcher-1px/patch_launcher_1px.py"
L=$T/system_ext/priv-app/OplusLauncher
[ -f "$L/OplusLauncher.apk" ] || die "no $L/OplusLauncher.apk"
echo "== launcher: close animation uses the scaled floating icon (Low resolution square-to-round jump)"
python3 -I "$HERE/launcher-1px/patch_launcher_1px.py" "$L/OplusLauncher.apk" "$R/OplusLauncher.apk.new"
cat "$R/OplusLauncher.apk.new" > "$L/OplusLauncher.apk"   # in place: owner, mode and label stay
rm -f "$R/OplusLauncher.apk.new"
rm -rf "$L/oat"   # prebuilt oat would not match the dex
md5sum "$L/OplusLauncher.apk"   # pt223 base 88f9d1bb... -> 1f3e3739... (the live-tested APK)

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
