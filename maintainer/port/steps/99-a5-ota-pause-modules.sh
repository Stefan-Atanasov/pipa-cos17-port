#!/bin/sh
# Step a5 (2026-12-02, BUGS 221): root modules stop the first start after an OTA. Repro on the maintainer tablet
# (NeoZygisk 2.4 + Vector 2.2 + AlwaysStrong 1.0.6.1, OTA pt189 -> pt192): the snapshot merge stalled at once (2040 of
# 1.1 M ops), every read of the new system hung (IO pressure full 98 %), no touch, two forced restarts froze the same
# way; the next start with the modules disabled merged in 131 s. service.sh (copied by step 2e): after a good install
# ota_mods_off sets "disable" on each enabled module and keeps the list (/data/misc/pipa_port/ota.mods); after the
# restart ota_mods_boot waits for the merge (update_engine_client --merge, event driven) and removes only these flags
# (at once after a fallback to the old slot). Global pipa_ota_mods_off / pipa_ota_mods_on for Pipa Helper 4.1.
# SELinux: maintainer/sepolicy/rules_a5_system_ext.cil (write in /data/adb/modules). Tablet secilc 2026-12-02: exit 0
# with init flags (-N); neverallow check 79 (was 77: system_file and adb_data_file writes, as 9x).
#NEEDS: "$HERE/sepolicy/rules_a5_system_ext.cil"
set -eu
. "$PORT/lib.sh"
STEP=a5
SE=$T/system_ext
need_grep 'ota_mods_off$' "$SE/pipa_port/service.sh"
need_grep 'update_engine_client --merge' "$SE/pipa_port/service.sh"
for f in system_ext_sepolicy.cil system_ext_sepolicy_debug.cil; do
    [ -f "$SE/etc/selinux/$f" ] || continue
    forbid_grep "pipa port a5" "$SE/etc/selinux/$f"
    { cat "$SE/etc/selinux/$f"; cat "$HERE/sepolicy/rules_a5_system_ext.cil"; } > "$R/$f.new"
    cat "$R/$f.new" > "$SE/etc/selinux/$f"; rm -f "$R/$f.new"
    need_grep "pipa port a5" "$SE/etc/selinux/$f"
done
echo "ota_mods_off/ota_mods_boot in service.sh, /data/adb/modules rules"
set_layer "$STEP"
