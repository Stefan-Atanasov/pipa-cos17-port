#!/bin/bash
# Auto-brightness continuous lux stream fix (BUGS 322).
# Patches oplus-services.jar classes.dex via edit_autobrightness.py:
#   - DisplayManagerServiceExtImpl: use continuous tcs3701 front_cct_strm (33171089, 5 Hz) instead of on-change type 5
#   - LuxEvent$1: copy values[0] into a fresh float[7] (avoids array aliasing + keeps mIRRatio values[6] = 0)
#   - OplusBrightnessPhoneStateManager: disable screen-off light sensor always-on (0 wakeups while screen is off)
# Usage: patch_autobrightness.sh <oplus-services.jar in> <oplus-services.jar out>
set -euo pipefail
IN=$(realpath "$1"); OUT=$(realpath -m "$2")
HERE=$(cd "$(dirname "$0")" && pwd)
SMALI=$HERE/../../../tools/smali
SDK=${ANDROID_HOME:-$HOME/Android/Sdk}; BT=$SDK/build-tools/37.0.0
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
D=com/android/server/display

unzip -q "$IN" classes.dex -d "$W"
java -jar "$SMALI/baksmali-2.5.2.jar" d -j 1 -a 36 "$W/classes.dex" -o "$W/sm"
python3 -I "$HERE/edit_autobrightness.py" \
    "$W/sm/$D/DisplayManagerServiceExtImpl.smali" \
    "$W/sm/$D/feature/ambience/events/event/LuxEvent\$1.smali" \
    "$W/sm/$D/feature/ambience/events/OplusBrightnessPhoneStateManager.smali"
java -jar "$SMALI/smali-2.5.2.jar" a -j 1 -a 36 "$W/sm" -o "$W/classes.dex"

python3 - "$IN" "$OUT" "$W/classes.dex" <<'PY'
import sys, zipfile
src, dst, dex = sys.argv[1:]
with zipfile.ZipFile(src) as zi, zipfile.ZipFile(dst + ".tmp", "w") as zo:
    for e in zi.infolist():
        data = open(dex, "rb").read() if e.filename == "classes.dex" else zi.read(e)
        n = zipfile.ZipInfo(e.filename, e.date_time); n.compress_type = e.compress_type; n.external_attr = e.external_attr
        zo.writestr(n, data)
PY
"$BT/zipalign" -f -p 4 "$OUT.tmp" "$OUT"; rm -f "$OUT.tmp"
"$BT/zipalign" -c -p 4 "$OUT" >/dev/null && echo "ok: $OUT $(md5sum < "$OUT" | cut -c1-32)"
