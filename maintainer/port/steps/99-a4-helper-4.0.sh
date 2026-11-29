#!/bin/sh
# Step a4 (2026-11-29): helper 4.0.
# * BUGS 231: System > External display > USB-C monitor: Extend (own desktop with a taskbar, needs a mouse) or
#   Mirror (same picture as the tablet) = Settings.Secure mirror_built_in_display 0/1 (AOSP DisplayManager reads it
#   when the monitor connects: unplug and plug in again; live-tested 2026-11-28). 5b still sets Extend once per install.
# * BUGS 236: Mi Canvas (com.miui.creation) in the default pen app list (pen buttons near the screen go to the app).
# * BUGS 233: Keyboard > Touchpad settings opens OPPO's touchpad page (Settings TrackpadActivity, action
#   oplus.intent.action.settings.TRACKPAD; ColorOS shows its entry only for OPPO keyboards). The activity needs
#   com.oplus.permission.safe.SETTINGS (signature|privileged): added to the helper's privapp list here.
# The APK comes in with the copy step 2d (helper/out); this step checks it.
#NEEDS: "$HERE/../helper/out/PipaHelper.apk"
set -eu
. "$PORT/lib.sh"
STEP=a4
python3 -I - "$HERE/../helper/out/PipaHelper.apk" "$T/system/system/priv-app/PipaHelper/PipaHelper.apk" <<'PY'
import sys, zipfile, hashlib
src, img = sys.argv[1:]
d = b''.join(zipfile.ZipFile(src).read(n) for n in zipfile.ZipFile(src).namelist() if n.endswith('.dex'))
for s in (b'mirror_built_in_display', b'chooseExtDisplay', b'com.miui.creation', b'oplus.intent.action.settings.TRACKPAD'):
    assert s in d, 'PipaHelper.apk without %s (helper 4.0)' % s.decode()
a = hashlib.md5(open(src, 'rb').read()).hexdigest(); b = hashlib.md5(open(img, 'rb').read()).hexdigest()
assert a == b, 'image helper %s != helper/out %s' % (b, a)
print('helper 4.0 (external display switch, Mi Canvas pen preset, touchpad link) in the image', a)
PY
X=$T/system/system/etc/permissions/privapp-permissions-pipa-helper.xml
[ -f "$X" ] || die "no $X"
forbid_grep 'com.oplus.permission.safe.SETTINGS' "$X"
replace_once "$X" '        <permission name="android.permission.REBOOT" />\n' \
    '        <permission name="android.permission.REBOOT" />\n        <permission name="com.oplus.permission.safe.SETTINGS" />\n'
need_grep 'com.oplus.permission.safe.SETTINGS' "$X"
grep -n 'permission name' "$X"
set_layer "$STEP"
