#!/bin/bash
# Mi Canvas (com.miui.creation, Xiaomi) for the ColorOS 17 port, as a normal user app. Tested 3.1.7 on pt189 (2026-11-29).
#   bash maintainer/micanvas/build_micanvas.sh [Creation.apk] [out.apk]
# Input default: reference/iqraos_v1.0/product/data-app/Creation/Creation.apk (3.1.7, md5 aeb6f4b8...).
# Changes (no Xiaomi code in git; the input APK stays outside the repo):
#  1. Manifest: uses-library micloud-sdk -> required=false (axml_optlib.py). Without it: INSTALL_FAILED_MISSING_SHARED_LIBRARY.
#  2. classes5.dex = stubs/ (our own code): the miui.* framework and micloud-sdk classes the app calls (miui.os.Build is
#     the "is MIUI" check: missing -> the app exits, "not miui devices"; no Xiaomi account, sync off, no MIUI haptics),
#     and pipa.micanvas.Compat (public-API versions of hidden framework calls).
#  3. classes..classes4: patch_smali.py (baksmali/smali 2.5.2, -j 1). Hidden APIs (MIUI allows them for its apps, a
#     normal app gets NoSuchFieldError = crash: Outline.mMode in the MIUI blur tint, damageInParent, getViewRootImpl,
#     UserHandle(int), getContentResolverForUser) -> Compat; MIUI-only ActivityOptions transitions -> AOSP scale-up;
#     the privacy check returns "accepted" (as on Xiaomi global builds; else MIUI Security Center screen -> crash).
#  4. Signed with helper/keys/micanvas.jks (not in git). Same key for every build, so updates install over it.
# Not working: Xiaomi Cloud sync, MIUI haptics, MIUI backdrop blur (panels are solid instead), MIUI second space picker.
# Optional Xiaomi pen libraries (*.touch.so: stroke prediction, shape recognition) are absent; the app runs without them.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../.." && pwd)
IN=${1:-$ROOT/reference/iqraos_v1.0/product/data-app/Creation/Creation.apk}
OUT=${2:-$ROOT/port-work/release/MiCanvas-3.1.7-cos17.apk}
BT=${BT:-$HOME/Android/Sdk/build-tools/37.0.0}
AJAR=${AJAR:-$HOME/Android/Sdk/platforms/android-37.0/android.jar}
SM=$ROOT/tools/smali
KS=$ROOT/COS17/helper/keys/micanvas.jks
PASS=$ROOT/COS17/helper/keys/micanvas.pass
W=$(mktemp -d "${TMPDIR:-$ROOT/port-work/tmp}/micanvas.XXXXXX")
trap 'rm -rf "$W"' EXIT

[ "$(md5sum "$IN" | cut -d' ' -f1)" = aeb6f4b85af90d41f36ccee3a0af550e ] || { echo "not the tested 3.1.7 APK: check patch_smali.py"; exit 1; }
if [ ! -f "$KS" ]; then
	head -c 24 /dev/urandom | base64 | tr -d '/+=' > "$PASS"; chmod 600 "$PASS"
	keytool -genkeypair -keystore "$KS" -storepass:file "$PASS" -keypass:file "$PASS" -alias micanvas -keyalg RSA \
		-keysize 3072 -validity 20000 -dname "CN=pipa cos17 micanvas" >/dev/null
fi

# 2. stubs + Compat
mkdir -p "$W/cls" "$W/stub"
javac -source 11 -target 11 -nowarn -cp "$AJAR" -d "$W/cls" $(find "$HERE/stubs" -name '*.java') 2>&1 | grep -v -E '^(warning|Note)' || true
"$BT/d8" --release --min-api 30 --lib "$AJAR" --output "$W/stub" $(find "$W/cls" -name '*.class')

# 1 + 3
unzip -q -o "$IN" AndroidManifest.xml 'classes*.dex' -d "$W"
python3 -I "$HERE/axml_optlib.py" "$W/AndroidManifest.xml" "$W/AM.xml" micloud-sdk
for i in 1 2 3 4; do
	n=$([ $i = 1 ] && echo classes.dex || echo classes$i.dex)
	java -jar "$SM/baksmali-2.5.2.jar" d -j 1 -o "$W/sm$i" "$W/$n"
done
python3 -I "$HERE/patch_smali.py" "$W"
mkdir -p "$W/new"
for i in 1 2 3 4; do
	n=$([ $i = 1 ] && echo classes.dex || echo classes$i.dex)
	java -jar "$SM/smali-2.5.2.jar" a -j 1 --api 30 -o "$W/new/$n" "$W/sm$i"
done
cp "$W/stub/classes.dex" "$W/new/classes5.dex"

python3 -I - "$IN" "$W" <<'EOF'
import sys, zipfile
src, w = sys.argv[1], sys.argv[2]
rep = {'AndroidManifest.xml': w + '/AM.xml'}
for n in ('classes.dex', 'classes2.dex', 'classes3.dex', 'classes4.dex'):
    rep[n] = w + '/new/' + n
zi, zo = zipfile.ZipFile(src), zipfile.ZipFile(w + '/unsigned.apk', 'w')
assert 'classes5.dex' not in zi.namelist()
for e in zi.infolist():
    n = e.filename
    if n.startswith('META-INF/') and (n.endswith(('.SF', '.RSA', '.EC', '.DSA')) or n == 'META-INF/MANIFEST.MF'):
        continue
    ne = zipfile.ZipInfo(n, e.date_time); ne.compress_type = e.compress_type; ne.external_attr = e.external_attr
    zo.writestr(ne, open(rep[n], 'rb').read() if n in rep else zi.read(n))
ne = zipfile.ZipInfo('classes5.dex', (2009, 1, 1, 0, 0, 0)); ne.compress_type = zipfile.ZIP_DEFLATED
zo.writestr(ne, open(w + '/new/classes5.dex', 'rb').read()); zo.close()
EOF
"$BT/zipalign" -P 16 -f 4 "$W/unsigned.apk" "$W/aligned.apk"
"$BT/apksigner" sign --ks "$KS" --ks-pass "file:$PASS" --out "$OUT" "$W/aligned.apk"
rm -f "$OUT.idsig"
md5sum "$OUT"
