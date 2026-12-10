#!/bin/bash
# services.jar patch (2026-12-10, BUGS 296): apps get the initial display density of the Low resolution.
# OPPO Game Turbo (com.oplus.games, rg9.T) sets its panel Configuration.densityDpi to
# IWindowManager.getInitialDisplayDensity(0) on tablets. Stock OPPO switches resolution with a real display mode, so the
# initial density follows the mode (296 at Low). Our Low (9g/db) is a forced size 1440x2304 on top of the 1800x2880
# mode, so the initial density stays at 370 (ro.sf.lcd_density) and the Game Turbo panel is drawn 1.25x too big
# (370 dpi on 2304 px).
# Patch: WindowManagerService.getInitialDisplayDensity(I) is renamed to pipaRawInitialDisplayDensity. The new
# getInitialDisplayDensity returns the raw value scaled by forced/initial short side (1440/1800: 370 -> 296), but only
# for app callers (calling uid % 100000 >= 10000), only on display 0, and only while a forced size is set.
# system_server (OplusResolutionSwitchImpl.resetDensityIfNeed), the system uid (Settings) and shell (wm density) keep
# the raw value. At High (no forced size) nothing changes.
#   patch_initial_density.sh <services.jar in> <services.jar out>
# Needs JDK 21, ~/Android/Sdk build-tools 37, tools/smali (2.5.2). Stops on anything unexpected. smali/baksmali run
# with -j 1.
set -euo pipefail
IN=$(realpath "$1"); OUT=$(realpath -m "$2")
HERE=$(cd "$(dirname "$0")" && pwd)
SMALI=$HERE/../../../tools/smali
SDK=${ANDROID_HOME:-$HOME/Android/Sdk}; BT=$SDK/build-tools/37.0.0
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
CLS=com/android/server/wm/WindowManagerService.smali
unzip -q "$IN" 'classes*.dex' -d "$W"
DEX=
for d in "$W"/classes*.dex; do
    n=$(basename "$d" .dex)
    java -jar "$SMALI/baksmali-2.5.2.jar" d -j 1 -a 36 "$d" -o "$W/sm_$n"
    if [ -f "$W/sm_$n/$CLS" ]; then DEX=$n; break; fi
    rm -rf "$W/sm_$n"
done
[ -n "$DEX" ] || { echo "WindowManagerService not found"; exit 1; }
python3 -I - "$W/sm_$DEX/$CLS" <<'PY'
import sys
f = sys.argv[1]
s = open(f).read()
assert 'pipaRawInitialDisplayDensity' not in s, 'already patched'
head = '.method public getInitialDisplayDensity(I)I\n'
assert s.count(head) == 1, 'getInitialDisplayDensity not found once'
assert s.count('.method public getInitialDisplaySize(ILandroid/graphics/Point;)V\n') == 1
assert s.count('.method public getBaseDisplaySize(ILandroid/graphics/Point;)V\n') == 1
s = s.replace(head, '.method public pipaRawInitialDisplayDensity(I)I\n')
W = 'Lcom/android/server/wm/WindowManagerService;'
helper = '''
.method public getInitialDisplayDensity(I)I
    .registers 8

    invoke-virtual {p0, p1}, WMS->pipaRawInitialDisplayDensity(I)I
    move-result v0
    if-nez p1, :pipa_ret
    if-lez v0, :pipa_ret
    invoke-static {}, Landroid/os/Binder;->getCallingUid()I
    move-result v1
    const v2, 0x186a0
    rem-int/2addr v1, v2
    const/16 v2, 0x2710
    if-lt v1, v2, :pipa_ret

    :try_start_pipa
    new-instance v1, Landroid/graphics/Point;
    invoke-direct {v1}, Landroid/graphics/Point;-><init>()V
    invoke-virtual {p0, p1, v1}, WMS->getInitialDisplaySize(ILandroid/graphics/Point;)V
    new-instance v2, Landroid/graphics/Point;
    invoke-direct {v2}, Landroid/graphics/Point;-><init>()V
    invoke-virtual {p0, p1, v2}, WMS->getBaseDisplaySize(ILandroid/graphics/Point;)V
    iget v3, v1, Landroid/graphics/Point;->x:I
    iget v4, v1, Landroid/graphics/Point;->y:I
    invoke-static {v3, v4}, Ljava/lang/Math;->min(II)I
    move-result v3
    iget v4, v2, Landroid/graphics/Point;->x:I
    iget v5, v2, Landroid/graphics/Point;->y:I
    invoke-static {v4, v5}, Ljava/lang/Math;->min(II)I
    move-result v4
    if-lez v3, :pipa_ret
    if-lez v4, :pipa_ret
    if-eq v3, v4, :pipa_ret
    mul-int/2addr v0, v4
    div-int/2addr v0, v3
    :try_end_pipa
    .catch Ljava/lang/Exception; {:try_start_pipa .. :try_end_pipa} :pipa_ret

    :pipa_ret
    return v0
.end method
'''.replace('WMS', W)
s = s.rstrip('\n') + '\n' + helper
open(f, 'w').write(s)
print('WindowManagerService: getInitialDisplayDensity wrapper added')
PY
java -jar "$SMALI/smali-2.5.2.jar" a -j 1 -a 36 "$W/sm_$DEX" -o "$W/$DEX.dex.new"
python3 -I - "$IN" "$OUT" "$W" "$DEX" <<'PY'
import sys, zipfile, os
src, dst, w, name = sys.argv[1:]
new = {name + '.dex': os.path.join(w, name + '.dex.new')}
with zipfile.ZipFile(src) as zi, zipfile.ZipFile(dst + '.tmp', 'w') as zo:
    for e in zi.infolist():
        data = open(new[e.filename], 'rb').read() if e.filename in new else zi.read(e)
        n = zipfile.ZipInfo(e.filename, e.date_time); n.compress_type = e.compress_type; n.external_attr = e.external_attr
        zo.writestr(n, data)
PY
"$BT/zipalign" -f -p 4 "$OUT.tmp" "$OUT"; rm -f "$OUT.tmp"
"$BT/zipalign" -c -p 4 "$OUT" >/dev/null && echo "ok: $OUT $(md5sum < "$OUT" | cut -c1-32)"
