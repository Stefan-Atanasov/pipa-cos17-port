#!/bin/sh
# Step da (2026-12-10, v12 release check, BUGS 288): three faults found by device_check / the crash buffer on v12.
#
# * Contacts: StackOverflowError in its "preInflate" thread on every boot (OPPO AI-unit library: the settings read
#   returns -1.0f before the app context exists and NightModeUtils reloads endlessly). contacts/patch_settings_default.py:
#   same-size dex edit, the read returns the caller's default instead (OPPO signature block kept, as 5t).
# * com.oplus.subsys crashes at midnight (date change): RegionLockController sets gsm.sim.oplus.radio.fnoticetime,
#   which falls under the platform "gsm." = radio_prop that system_app may not set (on OPPO hardware the OPPO vendor
#   policy labels it). system_ext_property_contexts: gsm.sim.oplus.radio. -> system_oplus_radio_prop (OPPO's type for
#   sys/persist.sys.oplus.radio.*, set: system_app + radio; read: system_server, radio, apps).
# * pipa_port: the two subsys_daemon services that 2e/B9 run in the pipa_port domain search /mnt/vendor at start
#   (hal_radio_default may; 3 denials per boot). system_ext CIL: allow pipa_port mnt_vendor_file dir search.
#NEEDS: "$HERE/contacts/patch_settings_default.py"
set -eu
. "$PORT/lib.sh"
STEP=da

C=$T/system/my_stock/priv-app/Contacts
[ -f "$C/Contacts.apk" ] || die "Contacts.apk missing: $C"
python3 -I "$HERE/contacts/patch_settings_default.py" "$C/Contacts.apk" "$R/Contacts.patched.apk"
cat "$R/Contacts.patched.apk" > "$C/Contacts.apk"    # in place (cat >): owner, mode and SELinux label stay
rm -f "$R/Contacts.patched.apk"
md5sum "$C/Contacts.apk"

SE=$T/system_ext/etc/selinux
PC=$SE/system_ext_property_contexts
forbid_grep '^gsm.sim.oplus.radio.' "$PC"
need_grep 'system_oplus_radio_prop' "$PC"
printf '\n# pipa port da (BUGS 288): OPPO region lock (com.oplus.subsys) sets this; platform default radio_prop is radio-only\ngsm.sim.oplus.radio.     u:object_r:system_oplus_radio_prop:s0\n' >> "$PC"
echo "edited  system_ext/etc/selinux/system_ext_property_contexts"

for f in system_ext_sepolicy.cil system_ext_sepolicy_debug.cil; do
    [ -f "$SE/$f" ] || continue
    forbid_grep "pipa port da" "$SE/$f"
    need_grep '^(type pipa_port)' "$SE/$f"
    printf '\n; pipa port da (BUGS 288): subsys_daemon (pipa_subsys0/1) searches /mnt/vendor\n(allow pipa_port mnt_vendor_file (dir (search)))\n' >> "$SE/$f"
    echo "edited  system_ext/etc/selinux/$f"
done
need_grep "pipa port da" "$SE/system_ext_sepolicy.cil"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
