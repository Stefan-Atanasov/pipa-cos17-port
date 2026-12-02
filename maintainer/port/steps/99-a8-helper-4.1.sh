#!/bin/sh
# Step a8 (2026-12-02): helper 4.1 + custom game identity.
# * Updates (user 2026-12-02: testers opened the browser downloads instead of "Install update"): "Check for updates"
#   opens the install dialog (Install now / Release notes / Later) when an OTA exists; the PC package page only for
#   builds that cannot install (noenc, no payload). "Install update" sits right below "Check for updates".
# * BUGS 221 (service step a5): texts and a notification for the root modules paused over the update.
# * BUGS 240 (user 2026-11-29): Games > app > identity > "Custom…": own BRAND, MANUFACTURER, DEVICE, PRODUCT, MODEL for
#   one app (Global pipa_app_identity_custom_<pkg>, choice "custom"); framework PipaAppIdentity.custom() (step 3o
#   compiles it). "Fill from a profile" uses GameIdentity.VALUES: checked here against the framework arrays.
# The APK comes in with the copy step 2d (helper/out); this step checks it.
#NEEDS: "$HERE/../helper/out/PipaHelper.apk" "$HERE/propspoof/src/com/android/internal/util/pipa/PipaAppIdentity.java"
set -eu
. "$PORT/lib.sh"
STEP=a8
python3 -I - "$HERE/../helper/out/PipaHelper.apk" "$T/system/system/priv-app/PipaHelper/PipaHelper.apk" \
    "$T/system/system/framework/framework.jar" "$HERE/propspoof/src/com/android/internal/util/pipa/PipaAppIdentity.java" \
    "$HERE/../helper/src/com/port/pipa/helper/GameIdentity.java" <<'PY'
import sys, re, zipfile, hashlib
src, img, jar, fw, gi = sys.argv[1:]
dex = lambda p: b''.join(zipfile.ZipFile(p).read(n) for n in zipfile.ZipFile(p).namelist() if n.endswith('.dex'))
d = dex(src)
for s in (b'pipa_ota_mods_off', b'pipa_ota_mods_on', b'pipa_app_identity_custom_', b'customIdentity'):
    assert s in d, 'PipaHelper.apk without %s (helper 4.1)' % s.decode()
assert b'pipa_app_identity_custom_' in dex(jar), 'framework.jar without the custom identity (3o with old source?)'
a = hashlib.md5(open(src, 'rb').read()).hexdigest(); b = hashlib.md5(open(img, 'rb').read()).hexdigest()
assert a == b, 'image helper %s != helper/out %s' % (b, a)
f = open(fw).read(); h = open(gi).read()
n = 0
for k, c in re.findall(r'case "(\w+)": return (\w+);', f):
    toks = re.findall(r'"[^"]*"|null', re.search(r'String\[\] %s = \{(.*?)\};' % c, f, re.S).group(1))[:5]
    want = [t.strip('"') if t != 'null' else '' for t in toks]
    row = re.search(r'\{ "%s", ((?:"[^"]*"(?:, )?){5}) \}' % k, h)
    assert row, 'GameIdentity.VALUES has no row for %s' % k
    got = re.findall(r'"([^"]*)"', row.group(1))
    assert got == want, '%s: helper %s, framework %s' % (k, got, want)
    n += 1
print('helper 4.1 in the image', a, '; framework custom identity; %d preset rows match' % n)
PY
set_layer "$STEP"
