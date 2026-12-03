#!/bin/sh
# Step b8 (user 2026-12-03, v11: "make it show the accurate one"): Settings > About > Version "Android security update"
# showed 2026-09-01 on the C.09 build (C.09 = 2026-11-01).
# * Cause: apply_port_edits.py builds system/build.prop and my_manifest/build.prop from the port's frozen copies and
#   takes only the "churn" keys (dates, fingerprint, incremental) from the donor. ro.build.version.security_patch is
#   not one of them, so it kept the value of the last frozen copy (C.07: 2026-09-01). my_manifest loads last and wins.
# * Fix: the donor's own value, read from product/etc/build.prop (a donor file the port does not edit), goes into both
#   files. Only ro.build.version.security_patch (what Settings shows); ro.vendor.build.security_patch stays.
# * Keystore: the system patch level only goes up (2026-09 -> 2026-11). Test (pt203 <-> pt204 with a PIN):
#   see BUGS 249 / DEVICE-STATE.
set -eu
. "$PORT/lib.sh"
STEP=b8
SRC=$T/product/etc/build.prop
[ -f "$SRC" ] || die "no $SRC"
want=$(sed -n 's/^ro\.build\.version\.security_patch=//p' "$SRC" | tail -1)
case $want in 20[0-9][0-9]-[01][0-9]-[0-3][0-9]) ;; *) die "donor security_patch not found in $SRC: '$want'" ;; esac
for BP in "$T/system/system/build.prop" "$T/system/my_manifest/build.prop"; do
    [ -f "$BP" ] || die "no $BP"
    need_grep '^ro.build.version.security_patch=' "$BP"
    sed "s/^ro\.build\.version\.security_patch=.*/ro.build.version.security_patch=$want/" "$BP" > "$R/bp.b8"
    cat "$R/bp.b8" > "$BP"; rm -f "$R/bp.b8"     # in place: label, owner and mode stay
    need_grep "^ro.build.version.security_patch=$want\$" "$BP"
    echo "$BP: ro.build.version.security_patch=$want"
done
set_layer "$STEP"
