#!/bin/sh
# Step do (2026-12-16, BUGS 317, BUGS 184, Helper 4.9 Russian UI):
# * BUGS 317 (battery_report.sh + collect_logs.sh + pipa_port_rules.cil):
#   - pipa_port_rules.cil (applied by 3g): allow pipa_port find battery_service/batterystats_service and read
#     sysfs_suspend_stats + vendor_sysfs_kgsl.
#   - battery_report.sh: read settings via `settings get` -> /data/local/tmp (Android 12+ settings_*.xml is binary ABX),
#     redirect dumpsys and wm stdout to /data/local/tmp (shell_data_file, writable by system_server) instead of
#     pipa_logs_file, and record CPU policy floors + high-perf props.
#   - collect_logs.sh: redirect wm size/density to /data/local/tmp (shell_data_file) instead of pipa_logs_file.
# * BUGS 184 (service.sh log_check): remember the last pipa_verbose_logs value so unrelated settings_global.xml writes
#   do not re-run setprop persist.log.tag (LSPosed lspd reverts persist.log.tag and spawns logd-reinit on every set).
# * Helper 4.9: Russian UI (values-ru/strings.xml, locales_config.xml ru, PageActivity 4-option picker; first boot uses
#   System default = Russian / Chinese / else English).
#NEEDS: "$HERE/../helper/out/PipaHelper.apk"
set -eu
. "$PORT/lib.sh"
STEP=do
echo "== do battery report SELinux/ABX fix, BUGS 184 log_check, Helper 4.9 (ru)"
SE=$T/system_ext
need_grep 'pipa_batrep-' "$SE/pipa_port/battery_report.sh"
forbid_grep 'settings_\$1\.xml' "$SE/pipa_port/battery_report.sh"
need_grep 'pipa_logs_wm-' "$SE/pipa_port/collect_logs.sh"
need_grep 'LOG_LAST=' "$SE/pipa_port/service.sh"
for f in system_ext_sepolicy.cil system_ext_sepolicy_debug.cil; do
    [ -f "$SE/etc/selinux/$f" ] || continue
    need_grep 'allow pipa_port batterystats_service' "$SE/etc/selinux/$f"
    need_grep 'allow pipa_port battery_service' "$SE/etc/selinux/$f"
    need_grep 'allow system_server pipa_port (fifo_file' "$SE/etc/selinux/$f"
    need_grep 'allow pipa_port sysfs_suspend_stats' "$SE/etc/selinux/$f"
    need_grep 'allow pipa_port vendor_sysfs_kgsl' "$SE/etc/selinux/$f"
done
A=$T/system/system/priv-app/PipaHelper/PipaHelper.apk
cmp -s "$A" "$HERE/../helper/out/PipaHelper.apk" || die "$A: not the current helper build"
unzip -p "$A" 'resources.arsc' | grep -aq 'Русский' || die "$A: missing Russian strings (helper < 4.9)"
set_layer "$STEP"
