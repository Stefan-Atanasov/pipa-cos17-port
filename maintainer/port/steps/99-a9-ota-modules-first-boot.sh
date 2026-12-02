#!/bin/sh
# Step a9 (2026-12-02, BUGS 221): a5 pauses root modules at the end of an install, but an install from v10.3 or older
# runs the old service without a5. early.sh (copied by step 2e, post-fs-data before zygote): a running snapuserd =
# merge pending; with an enabled module it pauses the modules the a5 way (ota.mods, slot "-": service.sh waits for
# the merge and turns them on again) and restarts once (sys.powerctl; marker ota.mods_reboot: one restart per update).
# The merge starts only at boot_completed, so the restart comes before it.
# SELinux: maintainer/sepolicy/rules_a9_system_ext.cil (snapuserd /proc, powerctl).
#NEEDS: "$HERE/sepolicy/rules_a9_system_ext.cil"
set -eu
. "$PORT/lib.sh"
STEP=a9
SE=$T/system_ext
need_grep 'setprop sys.powerctl reboot,pipa-ota-modules' "$SE/pipa_port/early.sh"
need_grep 'pidof snapuserd' "$SE/pipa_port/early.sh"
for f in system_ext_sepolicy.cil system_ext_sepolicy_debug.cil; do
    [ -f "$SE/etc/selinux/$f" ] || continue
    forbid_grep "pipa port a9" "$SE/etc/selinux/$f"
    { cat "$SE/etc/selinux/$f"; cat "$HERE/sepolicy/rules_a9_system_ext.cil"; } > "$R/$f.new"
    cat "$R/$f.new" > "$SE/etc/selinux/$f"; rm -f "$R/$f.new"
    need_grep "pipa port a9" "$SE/etc/selinux/$f"
done
echo "early.sh first-boot module pause, snapuserd/powerctl rules"
set_layer "$STEP"
