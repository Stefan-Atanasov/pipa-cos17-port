#!/bin/sh
# Step df (2026-12-10): helper "Install from file" (BUGS 289) and the old SukiSU-Ultra manager cleanup.
# * port-rom service.sh ota_check: payload "local:<path below /data/media/0>": the zip the user picked in Pipa Helper is
#   copied to /data/ota_package (update_engine reads only ota_package_file) and removed after the attempt.
#   system_ext CIL: pipa_port reads shared storage (media_rw_data_file) and writes /data/ota_package.
# * port-rom service.sh ksu_old_manager: com.sukisu.ultra (cannot talk to our SukiSU Nova kernel, shows "Not
#   installed") is removed at every boot when present, not only once after the Nova install (two reports, v12).
set -eu
. "$PORT/lib.sh"
STEP=df

SE=$T/system_ext
#NEEDS: "$HERE/../helper/out/PipaHelper.apk"
# helper 4.5 has System > Install from file (LocalOta)
unzip -p "$T/system/system/priv-app/PipaHelper/PipaHelper.apk" classes.dex | grep -qa 'LocalOta' || die "helper without LocalOta (4.5)"
need_grep 'ota_local_copy' "$SE/pipa_port/service.sh"
need_grep 'ksu_old_manager' "$SE/pipa_port/service.sh"
for f in system_ext_sepolicy.cil system_ext_sepolicy_debug.cil; do
    [ -f "$SE/etc/selinux/$f" ] || continue
    forbid_grep "pipa port df" "$SE/etc/selinux/$f"
    need_grep '^(type pipa_port)' "$SE/etc/selinux/$f"
    cat >> "$SE/etc/selinux/$f" <<'CIL'

; pipa port df (BUGS 289): local OTA zip from shared storage -> /data/ota_package for update_engine
(allow pipa_port media_userdir_file (dir (search getattr)))
(allow pipa_port media_rw_data_file (dir (search getattr open read)))
(allow pipa_port media_rw_data_file (file (getattr open read)))
(allow pipa_port ota_package_file (dir (search getattr open read write add_name remove_name)))
(allow pipa_port ota_package_file (file (create getattr setattr open write unlink)))
CIL
    echo "edited  system_ext/etc/selinux/$f"
done
need_grep "pipa port df" "$SE/etc/selinux/system_ext_sepolicy.cil"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
