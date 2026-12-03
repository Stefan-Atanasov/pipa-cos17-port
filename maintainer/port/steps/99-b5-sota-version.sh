#!/bin/sh
# Step b5 (BUGS 247, user 2026-12-02 with a stock phone screenshot: "why do I not have this", Settings > About >
# Version "SOTA version"): OPPO Settings shows that row only when persist.sys.oplus.sota_ver_curr has a value
# (SOTAVersionPreferenceController -> DeviceInfoUtils.getFormattedSOTAVersion). On stock the OPPO updater writes it after
# a SOTA install; the port has no OPPO updater. Helper 4.2 (Sota.java) stores global pipa_sota_ver =
# "<ro.build.version.ota>|<SOTA version>" when every SOTA app it may update is at the server's level, and service.sh
# sota_ver_check sets the property (priv_app cannot set properties; pipa_port already has system_prop set).
# Both files come from 2e (port-rom/pipa_port, helper/out): this step checks them. Live test pt198: the property set
# by hand shows "SOTA version C30P01(BRA3CN01)" under Kernel version, as on stock.
set -eu
. "$PORT/lib.sh"
STEP=b5
SE=$T/system_ext
A=$T/system/system/priv-app/PipaHelper/PipaHelper.apk
need_grep 'sota_ver_check' "$SE/pipa_port/service.sh"
need_grep 'persist.sys.oplus.sota_ver_curr' "$SE/pipa_port/service.sh"
need_grep '"|"} ;; esac' "$SE/pipa_port/service.sh"   # pt200: an unquoted | in ${v#*|} stripped nothing in mksh
if ! unzip -p "$A" 'classes*.dex' | grep -aq 'pipa_sota_ver'; then die "$A: helper without pipa_sota_ver (older than 4.2)"; fi
need_grep '(allow pipa_port system_prop (property_service (set)))' "$SE/etc/selinux/system_ext_sepolicy.cil"
echo "SOTA version row: helper pipa_sota_ver + service sota_ver_check"
set_layer "$STEP"
