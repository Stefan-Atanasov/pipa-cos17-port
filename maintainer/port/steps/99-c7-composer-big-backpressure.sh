#!/bin/sh
# Step c7 (BUGS 273, 2026-12-08): late-frame runs in app open/close (SF one refresh behind for the rest of the animation).
# * pipa_port.rc + composer_big.sh (copied by step 2e from port-rom): display composer HAL threads on CPUs 4-6 each time
#   the service starts. Its validate on the A55s (up to 3.5 ms) started 24 of 34 late runs. A/B 2x20 open/close:
#   late frames 437-488 -> 139-186, late runs 8-10 -> 3; scroll 1.15/0.75 -> 0.40/0.50 hitches per fling, recents and
#   shade down or equal. SELinux: maintainer/sepolicy/rules_c7_system_ext.cil (setsched on the composer).
# * product build.prop debug.sf.disable_backpressure=0: OPLUS SurfaceFlinger's built-in default is "1" (AOSP "0"), so it
#   never skipped one frame to catch up after a slip. =0: late frames ~460 -> 9-24 per 20 open/close. Without the
#   composer pin the user saw a close-animation glitch once; with the pin 10 recorded closes were clean and the user's
#   feel test was fine (2026-12-08).
#NEEDS: "$HERE/sepolicy/rules_c7_system_ext.cil" "$ROM/pipa_port/composer_big.sh" "$ROM/pipa_port.rc"
set -eu
. "$PORT/lib.sh"
STEP=c7
SE=$T/system_ext
BP=$T/product/etc/build.prop
need_grep 'COMPOSER_BIG_CORES' "$SE/pipa_port/composer_big.sh"
need_grep 'COMPOSER_BIG_CORES=1' "$SE/pipa_port/config.prop"
need_grep 'start pipa_composer_big' "$SE/etc/init/pipa_port.rc"
chmod 644 "$SE/pipa_port/composer_big.sh"
echo "== product build.prop: debug.sf.disable_backpressure=0"
if ! grep -q '^debug.sf.disable_backpressure=' "$BP"; then
    printf '%s\n' '# pipa port c7 (BUGS 273): OPLUS SF defaults this to 1 (no catch-up after a missed frame); AOSP default 0' \
        'debug.sf.disable_backpressure=0' >> "$BP"
fi
need_grep '^debug.sf.disable_backpressure=0$' "$BP"
echo "== system_ext sepolicy: composer setsched"
for f in system_ext_sepolicy.cil system_ext_sepolicy_debug.cil; do
    [ -f "$SE/etc/selinux/$f" ] || continue
    forbid_grep "pipa port c7" "$SE/etc/selinux/$f"
    { cat "$SE/etc/selinux/$f"; cat "$HERE/sepolicy/rules_c7_system_ext.cil"; } > "$R/$f.new"
    cat "$R/$f.new" > "$SE/etc/selinux/$f"; rm -f "$R/$f.new"
    need_grep "pipa port c7" "$SE/etc/selinux/$f"
done
echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
