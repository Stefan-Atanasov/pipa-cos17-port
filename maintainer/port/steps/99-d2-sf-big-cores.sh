#!/bin/sh
# Step d2 (BUGS 276, 2026-12-09): SurfaceFlinger main thread + RenderEngine on the big cores (CPUs 4-7).
# In rapid app open/close (Rich + live blur) 14 of 16 late SF frames had the main thread's commit on a little core
# (5-7 ms vs 1.1-1.3 ms on a big core): composition started ~6.5 ms into the 13.3 ms budget and the GPU finished ~1 ms
# after the present deadline ("SF GPU Deadline Missed"). Stock OPLUS SF tags these threads for the OPLUS UX scheduler
# (im_flag 1/3), which the Xiaomi kernel lacks. Live A/B on pt215, 5 interleaved rapid runs each (same warm system, no
# restarts): hitches per open/close 0.43/0.34 -> 0.12/0.07. Same pattern as c7 (composer). SF_BIG_CORES=0 in
# config.prop turns it off; rollback = drop this step.
# * pipa_port.rc + sf_big.sh (copied by step 2e from port-rom): runs once each time surfaceflinger reaches "running".
# * SELinux: maintainer/sepolicy/rules_d2_system_ext.cil (setsched on surfaceflinger; secilc: no new neverallow hits).
#NEEDS: "$HERE/sepolicy/rules_d2_system_ext.cil" "$ROM/pipa_port/sf_big.sh" "$ROM/pipa_port.rc"
set -eu
. "$PORT/lib.sh"
STEP=d2
SE=$T/system_ext
need_grep 'SF_BIG_CORES' "$SE/pipa_port/sf_big.sh"
need_grep 'SF_BIG_CORES=1' "$SE/pipa_port/config.prop"
need_grep 'start pipa_sf_big' "$SE/etc/init/pipa_port.rc"
chmod 644 "$SE/pipa_port/sf_big.sh"
echo "== system_ext sepolicy: surfaceflinger setsched"
for f in system_ext_sepolicy.cil system_ext_sepolicy_debug.cil; do
    [ -f "$SE/etc/selinux/$f" ] || continue
    forbid_grep "pipa port d2" "$SE/etc/selinux/$f"
    { cat "$SE/etc/selinux/$f"; cat "$HERE/sepolicy/rules_d2_system_ext.cil"; } > "$R/$f.new"
    cat "$R/$f.new" > "$SE/etc/selinux/$f"; rm -f "$R/$f.new"
    need_grep "pipa port d2" "$SE/etc/selinux/$f"
done
echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
