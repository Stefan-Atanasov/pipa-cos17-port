#!/bin/sh
# Step c8 (BUGS 271, 2026-12-09): prime core (cpu7) available while the screen is on.
# The Xiaomi vendor post_boot parks cpu7 via core_ctl (min_cpus 0); stock QTI/OPPO hints never raise it on this port
# (only a short scroll/launch boost touches the big cluster). Sampling during open/close: prime parked ~89 %, only 2
# big cores active -> launcher UI thread 64 % / RenderThread 44 % of long-frame time on the A55s.
# Live A/B 2x20 open/close (Rich + live blur, c7 live): prime min 1 + big min 3: open 6/6, close 0/0 hitches
# (before 8-9 / 2); launcher long frames 1242 -> 602, A55 share 64 % -> 6 %. Big min 3 alone: open 8/13, close 1/3 =
# no gain, so only the prime core is kept. Idle cost: 60 s static screen with cpu7 unparked = 97 % in power collapse,
# 0.11 s busy, ~2 wakeups/s. pipa_port.rc (copied by step 2e): screen_state 2 and boot_completed -> 1 (screen_state is empty until the first screen change), 1/3/4 -> 0.
# pt215: init was denied the write in pt213/pt214 (avc sysfs_devices_system_cpu) -> rules_c8_system_ext.cil (secilc:
# no new neverallow hits, 79 = baseline). Verified pt215: boot 1, screen off 0, on 1.
#NEEDS: "$ROM/pipa_port.rc" "$HERE/sepolicy/rules_c8_system_ext.cil"
set -eu
. "$PORT/lib.sh"
STEP=c8
SE=$T/system_ext
need_grep 'c8 (BUGS 271)' "$SE/etc/init/pipa_port.rc"
need_grep 'cpu7/core_ctl/min_cpus 1' "$SE/etc/init/pipa_port.rc"
need_grep 'sys.boot_completed=1 && property:vendor.post_boot.parsed=1' "$SE/etc/init/pipa_port.rc"
echo "== system_ext sepolicy: init may write core_ctl min_cpus"
for f in system_ext_sepolicy.cil system_ext_sepolicy_debug.cil; do
    [ -f "$SE/etc/selinux/$f" ] || continue
    forbid_grep "pipa port c8" "$SE/etc/selinux/$f"
    { cat "$SE/etc/selinux/$f"; cat "$HERE/sepolicy/rules_c8_system_ext.cil"; } > "$R/$f.new"
    cat "$R/$f.new" > "$SE/etc/selinux/$f"; rm -f "$R/$f.new"
    need_grep "pipa port c8" "$SE/etc/selinux/$f"
done
echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
