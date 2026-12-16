#!/bin/bash
# services.jar patch (2026-12-16, BUGS 205): keep SurfaceFlinger's bootanimation display projection untouched while
# bootanimation is running on display 0.
# Cause: bootanimation sets its own native 1800x2880 landscape projection (ro.bootanim.set_orientation_* = 90). Mid-boot,
# system_server applies the Low forced size (1440x2304 -> 1.25x down-right shift) and/or rotates to portrait (clipping
# the landscape bootanim and exposing the lockscreen wallpaper strip underneath, especially during OTA app optimisation).
# Fix (zero effect after boot):
#  1. LogicalDisplay.configureDisplayLocked (classes2.dex): wrap DisplayDevice.setProjectionLocked in
#     pipaSetProjectionLocked; while displayId == 0 and init.svc.bootanim == "running" (including OPPO's
#     OtaBootAnimGate 60 s hold after sys.boot_completed=1 during OTA "Updating ColorOS 81%-100%"),
#     set sPipaProjHeld = true and skip setProjectionLocked. Once bootanim stops, clear sPipaProjHeld and run
#     setProjectionLocked normally.
#  2. DisplayManagerService.performTraversalInternal (classes2.dex): do not return early while sPipaProjHeld is true.
#  3. WindowManagerService.performEnableScreen (classes4.dex): right after SurfaceControl.bootFinished succeeds
#     (inside mGlobalLock), call mWindowPlacerLocked.requestTraversal() for normal boots, and if sPipaProjHeld is
#     still true (OTA OtaBootAnimGate), schedule PipaBootAnimWatcher on mH every 250 ms until init.svc.bootanim
#     stops, then requestTraversal() under mGlobalLock and stop.
#   patch_bootanim_proj.sh <services.jar in> <services.jar out>
# Needs JDK 21, ~/Android/Sdk build-tools 37, tools/smali (2.5.2). Stops on anything unexpected. smali/baksmali -j 1.
set -euo pipefail
IN=$(realpath "$1"); OUT=$(realpath -m "$2")
HERE=$(cd "$(dirname "$0")" && pwd)
SMALI=$HERE/../../../tools/smali
SDK=${ANDROID_HOME:-$HOME/Android/Sdk}; BT=$SDK/build-tools/37.0.0
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
LD=com/android/server/display/LogicalDisplay.smali
DMS=com/android/server/display/DisplayManagerService.smali
WMS=com/android/server/wm/WindowManagerService.smali
unzip -q "$IN" 'classes*.dex' -d "$W"

DEX_DISP=
DEX_WM=
for d in "$W"/classes*.dex; do
    n=$(basename "$d" .dex)
    java -jar "$SMALI/baksmali-2.5.2.jar" d -j 1 -a 36 "$d" -o "$W/sm_$n"
    keep=0
    if [ -f "$W/sm_$n/$LD" ] && [ -f "$W/sm_$n/$DMS" ]; then DEX_DISP=$n; keep=1; fi
    if [ -f "$W/sm_$n/$WMS" ]; then DEX_WM=$n; keep=1; fi
    [ "$keep" = 1 ] || rm -rf "$W/sm_$n"
done
[ -n "$DEX_DISP" ] || { echo "LogicalDisplay/DisplayManagerService not found"; exit 1; }
[ -n "$DEX_WM" ] || { echo "WindowManagerService not found"; exit 1; }

python3 -I - "$W/sm_$DEX_DISP/$LD" "$W/sm_$DEX_DISP/$DMS" "$W/sm_$DEX_WM/$WMS" "$W/sm_$DEX_WM/com/android/server/wm/PipaBootAnimWatcher.smali" <<'PY'
import sys

ld_path, dms_path, wms_path, watcher_path = sys.argv[1:5]

# 1. LogicalDisplay.smali
s = open(ld_path).read()
assert 'sPipaProjHeld' not in s, 'LogicalDisplay already patched'
field_anchor = '.field private static final TAG:Ljava/lang/String; = "LogicalDisplay"\n'
assert s.count(field_anchor) == 1, 'LogicalDisplay TAG field not found once'
s = s.replace(field_anchor, field_anchor + '\n.field public static volatile sPipaProjHeld:Z\n', 1)

call_old = '    invoke-virtual/range {v1 .. v6}, Lcom/android/server/display/DisplayDevice;->setProjectionLocked(Landroid/view/SurfaceControl$Transaction;ILandroid/graphics/Rect;Landroid/graphics/Rect;Lcom/android/server/display/utils/DebugTransactionDetails;)V\n'
assert s.count(call_old) == 1, f'setProjectionLocked call count={s.count(call_old)}'
call_new = '    invoke-direct/range {v0 .. v6}, Lcom/android/server/display/LogicalDisplay;->pipaSetProjectionLocked(Lcom/android/server/display/DisplayDevice;Landroid/view/SurfaceControl$Transaction;ILandroid/graphics/Rect;Landroid/graphics/Rect;Lcom/android/server/display/utils/DebugTransactionDetails;)V\n'
s = s.replace(call_old, call_new, 1)

helper = '''
.method private pipaSetProjectionLocked(Lcom/android/server/display/DisplayDevice;Landroid/view/SurfaceControl$Transaction;ILandroid/graphics/Rect;Landroid/graphics/Rect;Lcom/android/server/display/utils/DebugTransactionDetails;)V
    .registers 10

    iget v0, p0, Lcom/android/server/display/LogicalDisplay;->mDisplayId:I
    if-nez v0, :pipa_apply

    const-string v0, "init.svc.bootanim"
    invoke-static {v0}, Landroid/os/SystemProperties;->get(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    const-string v1, "running"
    invoke-virtual {v1, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v0
    if-eqz v0, :pipa_clear

    const/4 v0, 0x1
    sput-boolean v0, Lcom/android/server/display/LogicalDisplay;->sPipaProjHeld:Z
    return-void

    :pipa_clear
    const/4 v0, 0x0
    sput-boolean v0, Lcom/android/server/display/LogicalDisplay;->sPipaProjHeld:Z

    :pipa_apply
    invoke-virtual/range {p1 .. p6}, Lcom/android/server/display/DisplayDevice;->setProjectionLocked(Landroid/view/SurfaceControl$Transaction;ILandroid/graphics/Rect;Landroid/graphics/Rect;Lcom/android/server/display/utils/DebugTransactionDetails;)V
    return-void
.end method
'''
s = s.rstrip('\n') + '\n' + helper
open(ld_path, 'w').write(s)
print('LogicalDisplay: pipaSetProjectionLocked added (holds through OtaBootAnimGate)')

# 2. DisplayManagerService.smali
s = open(dms_path).read()
assert 'sPipaProjHeld' not in s, 'DisplayManagerService already patched'
dms_old = '''    iget-boolean v1, p0, Lcom/android/server/display/DisplayManagerService;->mPendingTraversal:Z

    if-nez v1, :cond_d

    iget-boolean v1, p0, Lcom/android/server/display/DisplayManagerService;->mPendingTraversalCompleted:Z

    if-eqz v1, :cond_d
'''
assert s.count(dms_old) == 1, f'DisplayManagerService performTraversalInternal pattern count={s.count(dms_old)}'
dms_new = dms_old + '''
    sget-boolean v1, Lcom/android/server/display/LogicalDisplay;->sPipaProjHeld:Z

    if-nez v1, :cond_d
'''
s = s.replace(dms_old, dms_new, 1)
open(dms_path, 'w').write(s)
print('DisplayManagerService: performTraversalInternal honors sPipaProjHeld')

# 3. WindowManagerService.smali + PipaBootAnimWatcher.smali
s = open(wms_path).read()
wms_old = '    iput-boolean v6, v0, Lcom/android/server/wm/TransitionController;->mIsWaitingForDisplayEnabled:Z\n'
assert s.count(wms_old) == 1, f'WindowManagerService mIsWaitingForDisplayEnabled count={s.count(wms_old)}'
wms_new = wms_old + '''
    iget-object v0, p0, Lcom/android/server/wm/WindowManagerService;->mWindowPlacerLocked:Lcom/android/server/wm/WindowSurfacePlacer;

    invoke-virtual {v0}, Lcom/android/server/wm/WindowSurfacePlacer;->requestTraversal()V

    sget-boolean v0, Lcom/android/server/display/LogicalDisplay;->sPipaProjHeld:Z

    if-eqz v0, :pipa_no_watch

    invoke-static {p0}, Lcom/android/server/wm/PipaBootAnimWatcher;->start(Lcom/android/server/wm/WindowManagerService;)V

    :pipa_no_watch
'''
s = s.replace(wms_old, wms_new, 1)
open(wms_path, 'w').write(s)

watcher = '''.class final Lcom/android/server/wm/PipaBootAnimWatcher;
.super Ljava/lang/Object;
.implements Ljava/lang/Runnable;

.field private static sStarted:Z
.field private final mWms:Lcom/android/server/wm/WindowManagerService;

.method private constructor <init>(Lcom/android/server/wm/WindowManagerService;)V
    .registers 2

    invoke-direct {p0}, Ljava/lang/Object;-><init>()V
    iput-object p1, p0, Lcom/android/server/wm/PipaBootAnimWatcher;->mWms:Lcom/android/server/wm/WindowManagerService;
    return-void
.end method

.method static start(Lcom/android/server/wm/WindowManagerService;)V
    .registers 5

    sget-boolean v0, Lcom/android/server/wm/PipaBootAnimWatcher;->sStarted:Z
    if-eqz v0, :go
    return-void

    :go
    const/4 v0, 0x1
    sput-boolean v0, Lcom/android/server/wm/PipaBootAnimWatcher;->sStarted:Z
    new-instance v0, Lcom/android/server/wm/PipaBootAnimWatcher;
    invoke-direct {v0, p0}, Lcom/android/server/wm/PipaBootAnimWatcher;-><init>(Lcom/android/server/wm/WindowManagerService;)V
    iget-object v1, p0, Lcom/android/server/wm/WindowManagerService;->mH:Lcom/android/server/wm/WindowManagerService$H;
    const-wide/16 v2, 0xfa
    invoke-virtual {v1, v0, v2, v3}, Landroid/os/Handler;->postDelayed(Ljava/lang/Runnable;J)Z
    return-void
.end method

.method public run()V
    .registers 5

    sget-boolean v0, Lcom/android/server/display/LogicalDisplay;->sPipaProjHeld:Z
    if-eqz v0, :done

    const-string v0, "init.svc.bootanim"
    invoke-static {v0}, Landroid/os/SystemProperties;->get(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    const-string v1, "running"
    invoke-virtual {v1, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v0
    if-eqz v0, :release

    iget-object v0, p0, Lcom/android/server/wm/PipaBootAnimWatcher;->mWms:Lcom/android/server/wm/WindowManagerService;
    iget-object v1, v0, Lcom/android/server/wm/WindowManagerService;->mH:Lcom/android/server/wm/WindowManagerService$H;
    const-wide/16 v2, 0xfa
    invoke-virtual {v1, p0, v2, v3}, Landroid/os/Handler;->postDelayed(Ljava/lang/Runnable;J)Z
    return-void

    :release
    iget-object v0, p0, Lcom/android/server/wm/PipaBootAnimWatcher;->mWms:Lcom/android/server/wm/WindowManagerService;
    iget-object v1, v0, Lcom/android/server/wm/WindowManagerService;->mGlobalLock:Lcom/android/server/wm/WindowManagerGlobalLock;
    monitor-enter v1
    :try_start_0
    iget-object v0, v0, Lcom/android/server/wm/WindowManagerService;->mWindowPlacerLocked:Lcom/android/server/wm/WindowSurfacePlacer;
    invoke-virtual {v0}, Lcom/android/server/wm/WindowSurfacePlacer;->requestTraversal()V
    monitor-exit v1
    return-void

    :catchall_0
    move-exception v0
    monitor-exit v1
    :try_end_0
    .catchall {:try_start_0 .. :try_end_0} :catchall_0
    throw v0

    :done
    return-void
.end method
'''
open(watcher_path, 'w').write(watcher)
print('WindowManagerService: performEnableScreen + PipaBootAnimWatcher added')
PY

java -jar "$SMALI/smali-2.5.2.jar" a -j 1 -a 36 "$W/sm_$DEX_DISP" -o "$W/$DEX_DISP.dex.new"
if [ "$DEX_WM" != "$DEX_DISP" ]; then
    java -jar "$SMALI/smali-2.5.2.jar" a -j 1 -a 36 "$W/sm_$DEX_WM" -o "$W/$DEX_WM.dex.new"
fi

python3 -I - "$IN" "$OUT" "$W" "$DEX_DISP" "$DEX_WM" <<'PY'
import sys, zipfile, os
src, dst, w, d1, d2 = sys.argv[1:]
new = {d1 + '.dex': os.path.join(w, d1 + '.dex.new'), d2 + '.dex': os.path.join(w, d2 + '.dex.new')}
with zipfile.ZipFile(src) as zi, zipfile.ZipFile(dst + '.tmp', 'w') as zo:
    for e in zi.infolist():
        data = open(new[e.filename], 'rb').read() if e.filename in new else zi.read(e)
        n = zipfile.ZipInfo(e.filename, e.date_time); n.compress_type = e.compress_type; n.external_attr = e.external_attr
        zo.writestr(n, data)
PY
"$BT/zipalign" -f -p 4 "$OUT.tmp" "$OUT"; rm -f "$OUT.tmp"
