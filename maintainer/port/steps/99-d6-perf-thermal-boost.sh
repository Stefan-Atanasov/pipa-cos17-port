#!/bin/sh
# Step d6 (BUGS 282, 2026-12-09): the QTI perf HAL may write Xiaomi's thermal boost node.
# perf@2.2 sends launch/scroll boosts to mi_thermald through /sys/class/thermal/thermal_message/boost
# ("boost:1 cpu0:1804800 cpu4:2419200 cpu7:2457600 cpumask:ff", then "boost:0"): while it is set, mi_thermald keeps
# the CPUs at or above those clocks. SELinux denied every write (~1200 avc vendor_hal_perf_default -> sysfs_thermal
# per test session), so a warm tablet throttled launches too. Live (ksud sepolicy patch): node shows boost:1 during a
# launch, boost:0 after; no denials. secilc of the full policy with the rule: exit 0.
#NEEDS: "$HERE/sepolicy/rules_d6_system_ext.cil"
set -eu
. "$PORT/lib.sh"
STEP=d6
SE=$T/system_ext
echo "== system_ext sepolicy: perf HAL may write the thermal boost node"
for f in system_ext_sepolicy.cil system_ext_sepolicy_debug.cil; do
    [ -f "$SE/etc/selinux/$f" ] || continue
    forbid_grep "pipa port d6" "$SE/etc/selinux/$f"
    { cat "$SE/etc/selinux/$f"; cat "$HERE/sepolicy/rules_d6_system_ext.cil"; } > "$R/$f.new"
    cat "$R/$f.new" > "$SE/etc/selinux/$f"; rm -f "$R/$f.new"
    need_grep "pipa port d6" "$SE/etc/selinux/$f"
done
echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
