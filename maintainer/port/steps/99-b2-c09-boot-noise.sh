#!/bin/sh
# Step b2 (2026-12-02, donor C.09 17.0.1.201): two C.09 additions that need OPPO's own vendor policy and hardware.
# * system_ext/etc/init/oplus_kmsg_wb_helper.rc: "seclabel u:r:oplus_kmsg_wb_helper:s0", started on early-boot. The type
#   is in OPPO's vendor policy, not in pipa's (Xiaomi vendor), so init cannot setexeccon: the forked child aborts at
#   every boot (logcat: Fatal signal 6 (SIGABRT) ... (init); crash_dump cannot ptrace init). The helper writes the kernel
#   log to OPPO's oplusreserve5 partition through /proc/phoenix: pipa has neither. The rc file is removed (the binary
#   stays, nothing starts it).
# * system/etc/ueventd.rc: C.09 adds /data/misc/wifi/rus/ (OPPO RUS Wi-Fi firmware updates) to firmware_directories.
#   pipa's policy does not let ueventd search wifi_data_file: one denial per firmware request (~165 per boot) before
#   the real folders. pipa's Wi-Fi firmware is in the vendor. The path is removed from the line.
# Both are absent on C.07: the step does nothing there.
set -eu
. "$PORT/lib.sh"
STEP=b2
RC=$T/system_ext/etc/init/oplus_kmsg_wb_helper.rc
if [ -f "$RC" ]; then
    need_grep 'seclabel u:r:oplus_kmsg_wb_helper:s0' "$RC"
    rm -f "$RC"
    echo "removed system_ext/etc/init/oplus_kmsg_wb_helper.rc (no oplus_kmsg_wb_helper domain on pipa)"
else
    echo "no oplus_kmsg_wb_helper.rc (donor before C.09)"
fi
U=$T/system/system/etc/ueventd.rc
[ -f "$U" ] || die "no $U"
if grep -q ' /data/misc/wifi/rus/' "$U"; then
    [ "$(grep -c '^firmware_directories .* /data/misc/wifi/rus/' "$U")" = 1 ] || die "$U: rus path not on one firmware_directories line"
    sed 's| /data/misc/wifi/rus/||' "$U" > "$R/ueventd.rc.b2"
    cat "$R/ueventd.rc.b2" > "$U"   # same inode: label, owner and mode kept
    rm -f "$R/ueventd.rc.b2"
    forbid_grep '/data/misc/wifi/rus/' "$U"
    echo "ueventd.rc: /data/misc/wifi/rus/ removed from firmware_directories"
else
    echo "ueventd.rc has no /data/misc/wifi/rus/ (donor before C.09)"
fi
