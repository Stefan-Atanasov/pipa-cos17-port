#!/bin/bash
# services.jar patch (2026-12-16, BUGS 324): the physical DPI follows the forced display size (Screen resolution Low).
# Our Low (9g/db) is a forced size 1440x2304 on the 1800x2880 mode (OPPO OplusResolutionSwitchImpl -> WMS
# setForcedDisplaySize -> DisplayContent.setForcedSize(II), which passes DPI 0 = keep the physical DPI). Density goes
# 370 -> 296, but DisplayInfo.physicalXDpi/YDpi stay 308.9 ppi, so apps that size by inches (Gboard layout, OPPO
# Gallery dialogs, lock screen clock) see an 8.8" screen at Low and the real 11" at High and pick other layouts.
# Stock OPPO switches with a real display mode, where the DPI follows the mode (fewer pixels on the same panel).
# Patch: DisplayContent.updateBaseDisplayMetrics(IIIFF), the one place all paths (setForcedSize, clearForcedDisplaySize,
# DisplayWindowSettings at boot, display changes) store the base metrics: on display 0, baseXDpi = initial physical
# xDpi * baseWidth / initial width (same for y). Without a forced size the ratio is 1 (the physical DPI, unchanged).
#   patch_forced_dpi.sh <services.jar in> <services.jar out>
# Needs JDK 21, ~/Android/Sdk build-tools 37, tools/smali (2.5.2). Stops on anything unexpected. smali/baksmali -j 1.
set -euo pipefail
IN=$(realpath "$1"); OUT=$(realpath -m "$2")
HERE=$(cd "$(dirname "$0")" && pwd)
SMALI=$HERE/../../../tools/smali
SDK=${ANDROID_HOME:-$HOME/Android/Sdk}; BT=$SDK/build-tools/37.0.0
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
CLS=com/android/server/wm/DisplayContent.smali
unzip -q "$IN" 'classes*.dex' -d "$W"
DEX=
for d in "$W"/classes*.dex; do
    n=$(basename "$d" .dex)
    java -jar "$SMALI/baksmali-2.5.2.jar" d -j 1 -a 36 "$d" -o "$W/sm_$n"
    if [ -f "$W/sm_$n/$CLS" ]; then DEX=$n; break; fi
    rm -rf "$W/sm_$n"
done
[ -n "$DEX" ] || { echo "DisplayContent not found"; exit 1; }
python3 -I - "$W/sm_$DEX/$CLS" <<'PY'
import sys
f = sys.argv[1]
s = open(f).read()
assert 'pipa_dpi_done' not in s, 'already patched'
C = 'Lcom/android/server/wm/DisplayContent;'
for fld in ('mDisplayId:I', 'mInitialDisplayWidth:I', 'mInitialDisplayHeight:I', 'mInitialPhysicalXDpi:F',
            'mInitialPhysicalYDpi:F'):
    assert ('\n.field ' in s) and any(l.startswith('.field') and l.endswith(' ' + fld) for l in s.split('\n')), fld
head = ('.method updateBaseDisplayMetrics(IIIFF)V\n    .registers 10\n    .param p1, "baseWidth"    # I\n'
        '    .param p2, "baseHeight"    # I\n    .param p3, "baseDensity"    # I\n    .param p4, "baseXDpi"    # F\n'
        '    .param p5, "baseYDpi"    # F\n')
assert s.count(head) == 1, 'updateBaseDisplayMetrics(IIIFF) header not found once'
code = f'''
    iget v0, p0, {C}->mDisplayId:I
    if-nez v0, :pipa_dpi_done
    iget v0, p0, {C}->mInitialDisplayWidth:I
    if-lez v0, :pipa_dpi_done
    iget v1, p0, {C}->mInitialPhysicalXDpi:F
    const/4 v2, 0x0
    cmpg-float v3, v1, v2
    if-lez v3, :pipa_dpi_done
    int-to-float v2, p1
    mul-float/2addr v1, v2
    int-to-float v2, v0
    div-float/2addr v1, v2
    move p4, v1
    iget v0, p0, {C}->mInitialDisplayHeight:I
    if-lez v0, :pipa_dpi_done
    iget v1, p0, {C}->mInitialPhysicalYDpi:F
    const/4 v2, 0x0
    cmpg-float v3, v1, v2
    if-lez v3, :pipa_dpi_done
    int-to-float v2, p2
    mul-float/2addr v1, v2
    int-to-float v2, v0
    div-float/2addr v1, v2
    move p5, v1
    :pipa_dpi_done
'''
s = s.replace(head, head + code, 1)
open(f, 'w').write(s)
print('DisplayContent.updateBaseDisplayMetrics: DPI follows the forced size on display 0')
PY
java -jar "$SMALI/smali-2.5.2.jar" a -j 1 -a 36 "$W/sm_$DEX" -o "$W/$DEX.dex.new"
python3 -I - "$IN" "$OUT" "$W/$DEX.dex.new" "$DEX.dex" <<'PY'
import sys, zipfile
src, dst, newdex, name = sys.argv[1:]
with zipfile.ZipFile(src) as zi, zipfile.ZipFile(dst + '.tmp', 'w') as zo:
    for e in zi.infolist():
        data = open(newdex, 'rb').read() if e.filename == name else zi.read(e)
        n = zipfile.ZipInfo(e.filename, e.date_time); n.compress_type = e.compress_type; n.external_attr = e.external_attr
        zo.writestr(n, data)
PY
"$BT/zipalign" -f -p 4 "$OUT.tmp" "$OUT"; rm -f "$OUT.tmp"
