#!/system/bin/sh
# pipa_port post-boot runtime (/system_ext/etc/init/pipa_port.rc); history in docs/ROM-BACKGROUND.md.
# Log: /data/local/tmp/pipa_port.log (daemons keep their own logs).
MODDIR=/system_ext/pipa_port
STATE=/data/misc/pipa_port
LOG=/data/local/tmp/pipa_port.log
. "$MODDIR/config.prop"
[ -f "$STATE/config.prop" ] && . "$STATE/config.prop"   # user overrides

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
}

# b9 (BUGS 254): bound binder calls via /system/bin/cmd so one hung call never stalls the main loop.
settings() { timeout -k 5 "${BINDER_T:-30}" /system/bin/cmd settings "$@"; }
am() { timeout -k 5 "${BINDER_T:-30}" /system/bin/cmd activity "$@"; }
pm() { timeout -k 10 "${PM_T:-600}" /system/bin/cmd package "$@"; }
cmd() { timeout -k 10 "${PM_T:-600}" /system/bin/cmd "$@"; }

# 2t: read a setting via a temp file (`settings get` fails on pipes in the pipa_port SELinux domain).
SGET_F=/data/local/tmp/pipa_port.sget
sget() {
    : > "$SGET_F"
    settings get "$1" "$2" </dev/null >"$SGET_F" 2>/dev/null || return 1
    v=; read -r v < "$SGET_F"
    echo "${v:-null}"
}

[ "$(getprop ro.product.device)" = pipa ] || exit 0

# singleton (a manual test run must not double the watchers)
PIDF=/data/local/tmp/pipa_port.pid
old=$(cat "$PIDF" 2>/dev/null)
if [ -n "$old" ] && [ "$old" != "$$" ] && \
   tr '\0' ' ' < "/proc/$old/cmdline" 2>/dev/null | grep -q 'pipa_port/service.sh'; then
    exit 0
fi
echo $$ > "$PIDF"

if [ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null || echo 0)" -gt 262144 ]; then
    tail -n 400 "$LOG" > "$LOG.tmp" 2>/dev/null && mv -f "$LOG.tmp" "$LOG"
fi

# 9m (BUGS 198): keep E+ and Watchdog:W across reboots in /data/misc/pipa_logs/err.log (2 MB x 3).
# Started before boot_completed; excludes SettingsState and QC2V4l2Codec spam.
ERRLOG=/data/misc/pipa_logs/err.log
if [ "${ERR_LOG:-1}" = 1 ]; then   # ERR_LOG=0 in /data/misc/pipa_port/config.prop turns it off
    o=; read -r o < "$STATE/errlog.pid" 2>/dev/null
    [ -n "$o" ] && tr '\0' ' ' < "/proc/$o/cmdline" 2>/dev/null | grep -q 'pipa_logs/err.log' && kill "$o" 2>/dev/null
    echo "== $(date '+%Y-%m-%d %H:%M:%S') pipa_port start, boot $(cat /proc/sys/kernel/random/boot_id 2>/dev/null)" >> "$ERRLOG"
    logcat -b main,system,crash -v threadtime -f "$ERRLOG" -r 2048 -n 3 'Watchdog:W' 'SettingsState:S' 'QC2V4l2Codec:S' '*:E' </dev/null >/dev/null 2>&1 &
    echo $! > "$STATE/errlog.pid"
fi

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
log "start (build=$(getprop ro.build.display.id))"

# Maintainer test builds only (optional step 5s sets ro.pipa.maintainer_adb=1 next to the host's adb key): ColorOS
# turns USB to charge-only at the first setup, so turn USB debugging on here. Release builds do not have the property.
if [ "$(getprop ro.pipa.maintainer_adb)" = 1 ]; then
    for i in 1 2 3 4 5 6; do
        settings put global development_settings_enabled 1 </dev/null >/dev/null 2>&1
        settings put global adb_enabled 1 </dev/null >/dev/null 2>&1
        [ "$(getprop init.svc.adbd)" = running ] && break
        sleep 5
    done
    log "maintainer build: adb_enabled=1 (adbd $(getprop init.svc.adbd))"
fi

# ------------------------------------------------------------ SurfaceFlinger on big cores
# 2l: set SA_GPU_COMPOSITION (384) to keep SF/RE off little cores; skipped when kernel gpu_comp_static=1 (walt-hi3+).
SA_SCENE=/proc/sys/kernel/sched_assist_scene
GCS=/sys/module/sched_assist_common/parameters/gpu_comp_static
if [ "$(cat "$GCS" 2>/dev/null)" = 1 ]; then
    log "gpu_comp_static=1: kernel keeps SurfaceFlinger on big cores, no scene pin"
elif [ "${SF_BIG_CORES:-1}" = 1 ] && [ -w "$SA_SCENE" ]; then
    echo 384 > "$SA_SCENE" && log "sched_assist scene -> $(cat "$SA_SCENE") (SurfaceFlinger off the little cores)"
fi

# ------------------------------------------------------------ kswapd off the prime core
# 2r: pin kswapd to CPUs 0-6 so zram reclaim does not preempt launcher/SF on cpu7.
if [ "${KSWAPD_NO_PRIME:-1}" = 1 ]; then
    for c in /proc/[0-9]*/comm; do
        read -r n < "$c" 2>/dev/null || continue
        case $n in
            kswapd*) p=${c#/proc/}; p=${p%/comm}
                     taskset -p 7f "$p" >/dev/null 2>&1 && log "kswapd $p -> CPUs 0-6"; break ;;
        esac
    done
fi

# ------------------------------------------------------------ system_server animation threads as UX
# 2n: mark system_server animation threads as animator UX (128|4) via UI First; re-checked if system_server restarts.
UX_TASK=/proc/oplus_scheduler/sched_assist/ux_task
SS_PID=
system_ux() {
    # builtin check first: while the last system_server pid is alive, no pidof process (every 15 s)
    if [ -n "${SS_PID:-}" ] && [ -r "/proc/$SS_PID/cmdline" ]; then
        case $(< "/proc/$SS_PID/cmdline") in system_server*) return ;; esac
    fi
    p=$(pidof system_server) || return
    [ "$p" = "$SS_PID" ] && return
    for d in /proc/$p/task/*; do   # builtin read: one cat per thread (~300) took ~6 s at each start (3v)
        n=; read -r n < "$d/comm" 2>/dev/null
        case "$n" in
            android.anim|android.display|android.ui) echo "p ${d##*/} 132" > "$UX_TASK" 2>/dev/null ;;
        esac
    done
    SS_PID=$p
    log "system_server $p: android.anim/display/ui -> UX"
}
[ "${SYSTEM_UX:-1}" = 1 ] && [ -w "$UX_TASK" ] && system_ux

# ------------------------------------------------------------ full AOT compile of the UI apps
# 2n/4y: compile core UI apps to speed 3 min after boot when ART does not already report status=speed.
speed_compile() {
    sleep 180
    for p in ${SPEED_APPS:-com.android.systemui com.android.settings com.oplus.wirelesssettings com.android.launcher}; do
        pm art dump "$p" </dev/null >"$SGET_F.art" 2>/dev/null
        if grep -q 'arm64: \[status=speed\]' "$SGET_F.art" 2>/dev/null; then continue; fi
        cmd package compile -m speed -f "$p" </dev/null >/dev/null 2>&1 && log "compiled $p (speed)"
    done
    rm -f "$SGET_F.art"
}
[ "${SPEED_COMPILE:-1}" = 1 ] && ( speed_compile ) &

BL=/sys/class/backlight/panel0-backlight/brightness
# nap: wait without a sleep process (each toybox start costs ~17 ms CPU here): mksh `read -t` on a FIFO that
# nobody writes. Falls back to sleep if the FIFO cannot be made.
NAP_FIFO=/data/misc/pipa_port/nap.fifo
rm -f "$NAP_FIFO"
if mkfifo "$NAP_FIFO" 2>/dev/null && exec 7<>"$NAP_FIFO"; then
    nap() { read -t "$1" -u7 _ 2>/dev/null; }
else
    nap() { sleep "$1"; }
fi
screen_on() {   # shell builtins only in the per-second loop (no cat/grep/stat processes): 2q
    b=; read -r b < "$BL" 2>/dev/null
    [ -n "$b" ] && [ "$b" != 0 ]
}

# ------------------------------------------------------------------- face HAL
# Run facehal-rs as root from /data/misc/pipa_port/facehal (system linker allows /data in LD_LIBRARY_PATH,
# hal_face_default lacks camera/GPU access); match OpenCL loader to vendor (819 ICD vs stock monolithic).
FACE=$STATE/facehal
FACE_BIN=$FACE/android.hardware.biometrics.face-service.facehal
face_install() {
    cmp -s "$MODDIR/facehal/VERSION" "$FACE/VERSION" && return
    rm -rf "$FACE"
    cp -a "$MODDIR/facehal" "$FACE" && log "facehal copied to $FACE"
}

face_start() {   # prepares and runs the HAL in the foreground (returns when it exits)
    if [ -f /vendor/Khronos/OpenCL/vendors/adreno.icd ] && [ -f /vendor/lib64/libOpenCL_adreno.so ]; then
        cl=libOpenCL.so.819
    else
        cl=libOpenCL.so.stock
    fi
    [ -f "$FACE/lib64/$cl" ] && cp -f "$FACE/lib64/$cl" "$FACE/lib64/libOpenCL.so"
    # 9u (BUGS 215): user 0 dir here; HAL creates other users' dirs itself (rules_9u).
    mkdir -p /data/vendor_de/0/facedata/facehal/templates
    chmod 0770 /data/vendor_de/0/facedata
    chmod 0700 /data/vendor_de/0/facedata/facehal
    # a face log that grew without end (verbose logging, the retry loop above): cut it once at the HAL start
    for f in /data/vendor_de/0/facedata/facehal.log /data/local/tmp/facehal.log; do
        [ "$(stat -c %s "$f" 2>/dev/null || echo 0)" -gt 8388608 ] && : > "$f"
    done
    chmod 0755 "$FACE_BIN" 2>/dev/null
    # B7: libpipa_facecrop crops the enrollment preview to the square ColorOS view (src/facecrop.c)
    # 8 (3f): libpipa_eyeguard clamps an eye ROI outside the frame in crop_eyes (src/eyeguard.c): no SIGSEGV
    pre=$FACE/lib64/libpipa_facecrop.so
    [ -f "$FACE/lib64/libpipa_eyeguard.so" ] && pre=$pre:$FACE/lib64/libpipa_eyeguard.so
    # 5n: libpipa_camguard refuses the dark-room ANativeWindow retry to avoid SIGABRT (src/camguard.c)
    [ -f "$FACE/lib64/libpipa_camguard.so" ] && pre=$pre:$FACE/lib64/libpipa_camguard.so
    log "facehal started ($cl)"
    LD_PRELOAD=$pre LD_LIBRARY_PATH=$FACE/lib64:$FACE "$FACE_BIN" </dev/null >>/data/local/tmp/facehal.log 2>&1
}

if [ "${FACE_HAL:-1}" = 1 ]; then
    (
        face_install
        sleep 6
        setprop ctl.stop vendor.facehal
        for p in $(pgrep -f android.hardware.biometrics.face-service.facehal); do kill -9 "$p"; done
        sleep 1
        # 110: foreground supervisor with crash-loop backoff (replaces main-loop poll).
        n=0
        while :; do
            t0=$(date +%s)
            face_start
            r=$?
            [ $(( $(date +%s) - t0 )) -gt 60 ] && n=0
            n=$((n + 1))
            log "facehal exited ($r), restart $n"
            if [ $n -gt 5 ]; then sleep 60; else sleep 2; fi
            setprop ctl.stop vendor.facehal
        done
    ) &
fi

# --------------------------------------------------------------- charger shim
# Serve vendor.oplus.hardware.charger.ICharger from qcom power_supply nodes (registered via cross-process proxy).
if [ "${CHARGER_SHIM:-1}" = 1 ] && ! pgrep -f shim.ShimHost >/dev/null 2>&1; then
    (
        sleep 4
        L=/data/local/tmp/chargershim.log
        HALJAR=/system_ext/framework/vendor.oplus.hardware.charger-V12-java.jar
        while true; do
            ( sleep 3; CLASSPATH=$MODDIR/chargershim.jar:$HALJAR \
                app_process /system/bin shim.ShimRegister >> $L 2>&1 ) &
            CLASSPATH=$MODDIR/chargershim.jar:$HALJAR app_process /system/bin shim.ShimHost >> $L 2>&1
            echo "$(date) charger shim host exited, restart in 5s" >> $L
            sleep 5
        done
    ) &
fi

# --------------------------------------------------------------- touch shim
# 4o (BUGS 51): map OPPO touch HAL nodes to xiaomi_touch_ioctl; skipped when HalHost (4r) serves touch.
HAL_SHIMS=$(printf '%s' "${HAL_SHIMS:-}" | tr -d ' \t\r')
case ",${HAL_SHIMS:-}," in *,touch,*) [ -f $MODDIR/halshims.jar ] && TOUCH_SHIM=0 ;; esac
start_touch_loop() {
    [ -f $MODDIR/touchshim.jar ] || return 0
    pgrep -f pipa.touch.TouchHost >/dev/null 2>&1 && return 0
    (
        sleep 4
        L=/data/local/tmp/touchshim.log
        while true; do
            ( sleep 3; CLASSPATH=$MODDIR/touchshim.jar app_process /system/bin pipa.touch.TouchHost register >> $L 2>&1 ) &
            CLASSPATH=$MODDIR/touchshim.jar app_process /system/bin pipa.touch.TouchHost >> $L 2>&1
            echo "$(date) touch shim host exited, restart in 5s" >> $L
            sleep 5
        done
    ) &
}
[ "${TOUCH_SHIM:-1}" = 1 ] && start_touch_loop

# ----------------------------------------------------------------- HAL shims
# 4r: shared OPPO HAL host (gameopt, panel, misc, touch) registered via cross-process proxy; falls back to TouchHost.
if [ -n "${HAL_SHIMS:-}" ] && [ -f $MODDIR/halshims.jar ] && ! pgrep -f pipa.hal.HalHost >/dev/null 2>&1; then
    (
        sleep 4
        L=/data/local/tmp/halshims.log
        quick=0
        while [ $quick -lt 5 ]; do
            ( sleep 3; CLASSPATH=$MODDIR/halshims.jar app_process /system/bin pipa.hal.HalHost register "$HAL_SHIMS" >> $L 2>&1 ) &
            t0=$(date +%s)
            CLASSPATH=$MODDIR/halshims.jar app_process /system/bin pipa.hal.HalHost host "$HAL_SHIMS" >> $L 2>&1
            if [ $(( $(date +%s) - t0 )) -lt 60 ]; then quick=$((quick + 1)); else quick=0; fi
            echo "$(date) HAL shim host exited ($quick quick exits), restart in 5s" >> $L
            sleep 5
        done
        echo "$(date) HAL shim host: 5 quick exits, stopped (see the lines above)" >> $L
        # touch was served by this host: fall back to the stand-alone touch shim (4o)
        case ",$HAL_SHIMS," in *,touch,*) echo "$(date) starting the stand-alone touch shim" >> $L; start_touch_loop ;; esac
    ) &
fi

# ------------------------------------------------------------ cryptoeng shim
# 3a: serve ICryptoeng (privacy password, app lock, hidden apps) for uid 0/1000 with state in $STATE/cryptoeng.
if [ "${CRYPTOENG:-1}" = 1 ] && ! pgrep -f CryptoEngShim >/dev/null 2>&1; then
    (
        L=/data/local/tmp/cryptoeng.log
        while true; do
            CLASSPATH=$MODDIR/cryptoeng.jar app_process /system/bin CryptoEngShim "$STATE/cryptoeng" </dev/null >> $L 2>&1
            echo "$(date) cryptoeng shim exited, restart in 5s" >> $L
            sleep 5
        done
    ) &
fi

# ------------------------------------------------------------------- defaults
# Written only when unset, so the user's own choice wins.
if [ "${BLUR_DEFAULT:-1}" = 1 ] && [ "$(sget system animationBlurrySwitch)" = null ]; then
    settings put system animationBlurrySwitch 0 && log "animation blur default -> 0"
fi
# BUGS 167: the helper's Pen buttons test screen sets global pipa_pen_test 1 while open and 0 when it closes; a reboot
# with the screen open left it at 1 and every pen action went to the (closed) test screen. Nothing is open at boot.
if [ "$(sget global pipa_pen_test)" = 1 ]; then
    settings put global pipa_pen_test 0 </dev/null >/dev/null 2>&1 && log "pipa_pen_test was left at 1 -> 0"
fi
if [ "${STYLUS_BUTTONS_DEFAULT:-1}" = 1 ] && [ "$(sget secure stylus_buttons_enabled)" = null ]; then
    settings put secure stylus_buttons_enabled 1
    touch "$STATE/stylus_default_set"
    log "stylus_buttons_enabled default -> 1"
fi
# 9q: if Low resolution is absent but setting stayed 2, reset size/density back to High once.
if [ -z "$(getprop ro.oplus.resolution.low)" ] && [ "$(sget secure oplus_customize_screen_resolution_adjust)" = 2 ]; then
    LD=$(sget secure display_density_forced)
    case "$LD" in 272) HD=340 ;; 296) HD=370 ;; 328) HD=410 ;; *) HD= ;; esac
    wm size reset </dev/null >/dev/null 2>&1
    if [ "$HD" = 370 ]; then wm density reset </dev/null >/dev/null 2>&1
    elif [ -n "$HD" ]; then wm density "$HD" </dev/null >/dev/null 2>&1; fi
    settings put secure oplus_customize_screen_resolution_adjust 3 </dev/null >/dev/null 2>&1
    settings put secure oplus_customize_screen_resolution_backup 3 </dev/null >/dev/null 2>&1
    log "screen resolution Low removed: size reset, density $LD -> ${HD:-unchanged}"
    RES_FIXED=1
fi
# BUGS 297: repair Low density (272/296/328) left behind at High resolution by helper <= 4.5.
if [ -n "$(getprop ro.oplus.resolution.low)" ] && [ "$(sget secure oplus_customize_screen_resolution_adjust)" != 2 ]; then
    LD=$(sget secure display_density_forced)
    case "$LD" in 272) HD=340 ;; 296) HD=370 ;; 328) HD=410 ;; *) HD= ;; esac
    if [ -n "$HD" ]; then
        if [ "$HD" = 370 ]; then wm density reset </dev/null >/dev/null 2>&1
        else wm density "$HD" </dev/null >/dev/null 2>&1; fi
        log "screen resolution: Low density $LD without Low (BUGS 297) -> ${HD}"
        RES_FIXED=1
    fi
fi
# BUGS 304: restart launcher once after a boot-time resolution repair so it reloads metrics (prevents stadium corners).
if [ "${RES_FIXED:-0}" = 1 ]; then
    am force-stop com.android.launcher </dev/null >/dev/null 2>&1
    am start -a android.intent.action.MAIN -c android.intent.category.HOME </dev/null >/dev/null 2>&1
    log "screen resolution repaired: launcher restarted (BUGS 304)"
fi
# 7m/db (BUGS 93): keep display_density_index_manual synced to the real density (using .fdh in Low mode).
if [ "${SCREENZOOM_SYNC:-1}" = 1 ]; then
    ZL=$(getprop ro.density.screenzoom)
    if [ "$(sget secure oplus_customize_screen_resolution_adjust)" = 2 ] && [ -n "$(getprop ro.density.screenzoom.fdh)" ]; then
        ZL=$(getprop ro.density.screenzoom.fdh)
    fi
    ZI=$(sget system display_density_index_manual)
    if [ -n "$ZL" ]; then
        ZF=$(sget secure display_density_forced)
        ZN=0; ZW=
        for d in $(echo "$ZL" | tr ',' ' '); do
            [ "$d" = "$ZF" ] && ZW=$ZN
            ZN=$((ZN + 1))
        done
        [ "$ZF" = null ] && ZW=$((ZN / 2))
        if [ -n "$ZW" ] && [ "$ZW" != "$ZI" ]; then
            settings put system display_density_index_manual "$ZW" </dev/null >/dev/null 2>&1
            log "display size index $ZI -> $ZW (forced density $ZF, list $ZL)"
        fi
    fi
fi
# beta8: turn OPPO secure password keyboard off once per install (export default; user can re-enable).
if [ "${SECURE_KEYBOARD_OFF:-1}" = 1 ] && [ ! -e "$STATE/secure_keyboard_off_set" ]; then
    settings put secure security_window 0 </dev/null >/dev/null 2>&1
    touch "$STATE/secure_keyboard_off_set"
    log "secure keyboard for passwords off (security_window=0, once)"
fi
# 2q/5t: first-boot blur defaults, once per install (window blur off; visual blur and contour glow on).
if [ "${SMOOTH_DEFAULT:-1}" = 1 ] && [ ! -e "$STATE/smooth_default_set" ]; then
    {
        settings put global disable_window_blurs 1
        settings put system system_material_blur_enable 1
        settings put system system_material_stroke_enable 1
        # 2v: ColorOS writes 1 on first boot before BLUR_DEFAULT checks
        settings put system animationBlurrySwitch 0
    } </dev/null >/dev/null 2>&1
    touch "$STATE/smooth_default_set"
    log "first-boot defaults: window blur off, visual blur + contour glow on, animation blur off"
fi
# beta7.1: set tier 3 + visual blur + contour glow once per install (restarts SystemUI/launcher only if changed).
if [ "${BLUR_TIER_ONCE:-1}" = 1 ] && [ ! -e "$STATE/blur_tier_71_set" ]; then
    old="$(sget global pipa_anim_level) $(sget system system_material_blur_enable) $(sget system system_material_stroke_enable)"
    {
        settings put global pipa_anim_level 3
        settings put system system_material_blur_enable 1
        settings put system system_material_stroke_enable 1
    } </dev/null >/dev/null 2>&1
    touch "$STATE/blur_tier_71_set"
    case "$old" in
        "null 1 1"|"3 1 1") log "beta7.1 once: Fast + visual blur + contour glow already set" ;;
        *)  kill -9 $(pidof com.android.systemui) 2>/dev/null
            am force-stop com.android.launcher </dev/null >/dev/null 2>&1
            am start -a android.intent.action.MAIN -c android.intent.category.HOME </dev/null >/dev/null 2>&1
            log "beta7.1 once: animations Fast (tier 3), visual blur + contour glow on (was: $old); SystemUI + launcher restarted" ;;
    esac
fi
# d9 (BUGS 265-286): one-time migration to Rich animations (tier 2) + live shade blur; user can change in Pipa Helper.
if [ ! -e "$STATE/rich_liveblur_d9_set" ]; then
    old="$(sget global pipa_anim_level) $(sget global pipa_live_blur)"
    {
        settings put global pipa_anim_level 2
        settings put global pipa_live_blur 1
    } </dev/null >/dev/null 2>&1
    setprop persist.sys.oplus.anim_level 2
    setprop persist.sys.oplus.systemui.dynamic_blur true
    touch "$STATE/rich_liveblur_d9_set"
    case "$old" in
        "2 1") log "d9 once: Rich + live blur already set" ;;
        *)  kill -9 $(pidof com.android.systemui) 2>/dev/null
            am force-stop com.android.launcher </dev/null >/dev/null 2>&1
            am start -a android.intent.action.MAIN -c android.intent.category.HOME </dev/null >/dev/null 2>&1
            log "d9 once: animations Rich (tier 2) + live blur on (was: $old); SystemUI + launcher restarted" ;;
    esac
fi
# 4g/5u/7s (BUGS 49): set Pipa Helper as ASSISTANT once Google app is present (Circle to Search); keeps user's own choice.
cts_assistant() {
    [ "${CTS_ASSISTANT:-1}" = 1 ] && [ ! -e "$STATE/cts_assistant_v2" ] || return 0
    pm path com.google.android.googlequicksearchbox </dev/null >/dev/null 2>&1 || return 1
    if [ -e "$STATE/cts_assistant_set" ]; then
        cmd role get-role-holders android.app.role.ASSISTANT </dev/null >"$STATE/role.txt" 2>/dev/null
        if ! grep -qx com.port.pipa.helper "$STATE/role.txt"; then
            touch "$STATE/cts_assistant_v2"; log "assistant: user choice kept ($(cat "$STATE/role.txt"))"; return 0
        fi
        cmd role remove-role-holder android.app.role.ASSISTANT com.port.pipa.helper 0 </dev/null >/dev/null 2>&1
    fi
    cmd role add-role-holder android.app.role.ASSISTANT com.port.pipa.helper 0 </dev/null >/dev/null 2>&1 && \
        touch "$STATE/cts_assistant_set" "$STATE/cts_assistant_v2" && \
        log "assistant: pipa helper (long press: Circle to Search, corner swipe: Gemini)"
}
cts_assistant
# 4l (BUGS 53): re-enable 13 core GMS Quick Share components once on dirty flashes from cn.google.services builds.
QS_PARTS="ReceiveSurfaceService main.MainActivityUnifiedAlias DirectShareService SharingSliceProvider
NotificationActionActivity GcmBroadcastReceiver main.MainActivity SharingTileService SharingSyncService
RemoteCopyShareSheetActivity main.SettingsMainActivity receive.ReceiveActivity suw2.SetupWizardActivity"
if [ "${QUICK_SHARE:-1}" = 1 ] && [ ! -e "$STATE/quick_share_set" ] && \
   pm path com.google.android.gms </dev/null >/dev/null 2>&1; then
    for c in $QS_PARTS; do
        pm enable "com.google.android.gms/com.google.android.gms.nearby.sharing.$c" </dev/null >/dev/null 2>&1
    done
    touch "$STATE/quick_share_set" && log "Quick Share: GMS components enabled once"
fi
# 5b (BUGS 54): extend to USB-C external displays instead of mirroring, once per install.
if [ "${EXT_DISPLAY:-1}" = 1 ] && [ ! -e "$STATE/ext_display_set" ]; then
    settings put secure mirror_built_in_display 0 </dev/null >/dev/null 2>&1 && \
        touch "$STATE/ext_display_set" && log "external display: extend (mirror_built_in_display 0) once"
fi
# a1 (user 2026-11-28): the Android ad services (Privacy Sandbox, APEX: cannot be removed from the image) off, once per
# install; `pm enable com.android.adservices.api` brings them back and stays.
if [ "${ADSERVICES_OFF:-1}" = 1 ] && [ ! -e "$STATE/adservices_off" ]; then
    pm disable-user --user 0 com.android.adservices.api </dev/null >/dev/null 2>&1 && \
        touch "$STATE/adservices_off" && log "ad services: com.android.adservices.api disabled once"
fi
# 4k/7l/8m (BUGS 127): remove /data/app updates over patched ROM system apps so our patches stay active.
if [ "${OSHARE_ROLLBACK:-1}" = 1 ] && [ "${PATCHED_ROLLBACK:-1}" = 1 ]; then
    for P in com.coloros.oshare com.android.systemui com.android.settings com.android.launcher com.oplus.battery \
             com.oplus.eyeprotect com.oplus.wallpapers com.oplus.ipemanager com.oplus.sau; do
        : > "$SGET_F"
        pm path "$P" </dev/null >"$SGET_F" 2>/dev/null
        if grep -q '^package:/data/' "$SGET_F"; then
            pm uninstall-system-updates "$P" </dev/null >/dev/null 2>&1
            log "$P: an app update replaced the patched ROM copy; update removed (7l)"
        fi
    done
fi
# The ROM's default-permissions entry only applies on a first boot.
if [ "${HELPER_GRANTS:-1}" = 1 ] && pm path com.port.pipa.helper >/dev/null 2>&1; then
    pm grant com.port.pipa.helper android.permission.POST_NOTIFICATIONS >/dev/null 2>&1
    appops set com.port.pipa.helper SYSTEM_ALERT_WINDOW allow >/dev/null 2>&1
    log "pipa helper: notification + overlay granted"
fi
# 2w/7u: install bundled SukiSU Nova manager under /data/app once per versionCode (retried in main loop on clean flash).
KSU_WANT=$(cat "$MODDIR/SukiSU.version" 2>/dev/null)
KSU_PKG=com.sukisu.nova
KSU_OLD_PKG=com.sukisu.ultra
KSU_TRY=0
ksu_manager() {
    [ "$(cat "$STATE/ksu_manager_set" 2>/dev/null)" != "$KSU_WANT" ] || return 0
    KSU_TRY=$((KSU_TRY + 1))
    : > "$SGET_F"
    pm list packages --show-versioncode "$KSU_PKG" </dev/null >"$SGET_F" 2>/dev/null
    have=$(sed -n "s/^package:$KSU_PKG versionCode:\([0-9]*\).*/\1/p" "$SGET_F")
    if [ -n "$have" ] && [ "$have" -ge "$KSU_WANT" ]; then
        log "SukiSU manager $have already installed"
    elif pm install -r "$MODDIR/SukiSU.apk" </dev/null >"$SGET_F" 2>&1; then
        log "SukiSU manager ${have:-none} -> $KSU_WANT installed (try $KSU_TRY)"
    else
        log "SukiSU manager install failed (try $KSU_TRY): $(tail -n 1 "$SGET_F" 2>/dev/null)"
        return 1
    fi
    echo "$KSU_WANT" > "$STATE/ksu_manager_set"
}
# df: remove com.sukisu.ultra on every boot (kernel accepts only com.sukisu.nova).
ksu_old_manager() {
    : > "$SGET_F"
    pm list packages "$KSU_OLD_PKG" </dev/null >"$SGET_F" 2>/dev/null
    grep -qx "package:$KSU_OLD_PKG" "$SGET_F" || return 0
    if pm uninstall "$KSU_OLD_PKG" </dev/null >/dev/null 2>&1; then
        log "old SukiSU-Ultra manager removed (our kernel works only with SukiSU Nova)"
    else
        log "old SukiSU-Ultra manager: uninstall failed"
    fi
}
KSU_RETRY=0
if [ "${KSU_MANAGER:-1}" = 1 ] && [ -f "$MODDIR/SukiSU.apk" ] && [ -n "$KSU_WANT" ]; then
    ksu_manager || KSU_RETRY=1
    ksu_old_manager
fi

# 5u: install bundled Play Store, Gboard, and Google app once per install (updates older stubs, respects user uninstalls).
APPS_DIR=$MODDIR/apps
GBOARD=com.google.android.inputmethod.latin
GBOARD_IME=$GBOARD/com.android.inputmethod.latin.LatinIME
APPS_TRY=0
bundled_apps() {
    [ -d "$APPS_DIR" ] || return 0
    rc=0
    for d in "$APPS_DIR"/*; do
        [ -d "$d" ] || continue
        pkg=${d##*/}
        [ -e "$STATE/app_$pkg" ] && continue
        want=$(cat "$d/version" 2>/dev/null)
        : > "$SGET_F"
        pm list packages --show-versioncode "$pkg" </dev/null >"$SGET_F" 2>/dev/null
        have=$(sed -n "s/^package:$pkg versionCode:\([0-9]*\).*/\1/p" "$SGET_F")
        if [ -n "$have" ] && [ -n "$want" ] && [ "$have" -ge "$want" ]; then
            touch "$STATE/app_$pkg"
            log "$pkg $have already installed"
            continue
        fi
        APPS_TRY=$((APPS_TRY + 1))
        if pm install -r "$d"/*.apk </dev/null >"$SGET_F" 2>&1; then
            touch "$STATE/app_$pkg"
            log "$pkg ${have:-none} -> $want installed (try $APPS_TRY)"
            # 7v (beta9 clean flash 2026-11-18): set the default after the setup wizard (gboard_default).
            [ "$pkg" = "$GBOARD" ] && { touch "$STATE/gboard_pending"; gboard_default || :; }
        else
            log "$pkg install failed (try $APPS_TRY): $(tail -n 1 "$SGET_F" 2>/dev/null)"
            rc=1
        fi
    done
    return $rc
}
# a6 (BUGS 242): restore Theme Store via install-existing once per layer if uninstalled on v10.2 (stops install-dialog NPE).
TS_PKG=com.heytap.themestore
ts_existing() {
    l=$(getprop ro.pipa.port.layer)
    [ "$(cat "$STATE/ts_existing" 2>/dev/null)" = "$l" ] && return 0
    : > "$SGET_F"
    pm list packages -u "$TS_PKG" </dev/null >"$SGET_F" 2>/dev/null
    if grep -qx "package:$TS_PKG" "$SGET_F"; then
        : > "$SGET_F"
        pm list packages --user 0 "$TS_PKG" </dev/null >"$SGET_F" 2>/dev/null
        if ! grep -qx "package:$TS_PKG" "$SGET_F"; then
            if cmd package install-existing --user 0 "$TS_PKG" </dev/null >"$SGET_F" 2>&1; then
                log "Theme Store installed again for user 0 (removed on v10.2)"
            else
                log "Theme Store install-existing failed: $(tail -n 1 "$SGET_F" 2>/dev/null)"; return 1
            fi
        fi
    fi
    echo "$l" > "$STATE/ts_existing"
}
[ "${TS_EXISTING:-1}" = 1 ] && { ts_existing || :; }
# 7v: set Gboard as default IME once after setup completes (keeps any non-Sogou user default).
gboard_default() {
    [ -e "$STATE/gboard_pending" ] || return 0
    [ "$(sget secure user_setup_complete)" = 1 ] || return 0
    # `ime` cannot find input_method in the pipa_port domain (no service_manager rule): use the settings,
    # which InputMethodManagerService follows (tested in the domain with runcon, 2026-11-05).
    # Default only over ColorOS's own keyboard (Sogou) or none: a dirty flash keeps the user's keyboard.
    case "$(sget secure default_input_method)" in
        null|com.sohu.inputmethod.sogouoem/*)
            cur=$(sget secure enabled_input_methods)
            case ":$cur:" in
                *":$GBOARD_IME:"*|*":$GBOARD_IME;"*) ;;
                *) [ "$cur" = null ] && cur=$GBOARD_IME || cur="$cur:$GBOARD_IME"
                   settings put secure enabled_input_methods "$cur" </dev/null >/dev/null 2>&1 ;;
            esac
            settings put secure default_input_method "$GBOARD_IME" </dev/null >/dev/null 2>&1
            [ "$(sget secure default_input_method)" = "$GBOARD_IME" ] || { log "Gboard default: not kept, retry"; return 1; }
            log "Gboard is the default keyboard (after setup)" ;;
        *) log "Gboard installed; the user's default keyboard stays" ;;
    esac
    rm -f "$STATE/gboard_pending"
}
APPS_RETRY=0
[ "${BUNDLED_APPS:-1}" = 1 ] && { bundled_apps || APPS_RETRY=1; }
cts_assistant

# ------------------------------------------------- colour / adaptive / bedtime
# ColorOS/Eye Protect reset colour mode, adaptive colour, and Bedtime at boot: save and restore once after boot.
COLOR_STATE=$STATE/color_mode
ADAPTIVE_STATE=$STATE/adaptive_state
BEDTIME_STATE=$STATE/bedtime_state   # + .<key>: one file per Bedtime key (5i); the old combined file is removed
rm -f "$BEDTIME_STATE"
# In the background (3v): the main loop (pen, keyboard guard, lid) starts at once, not 15 s later. The loop saves
# the display choice only after this restore ($DISP_DONE), so the boot reset is never saved as the user's choice.
DISP_DONE=$STATE/display.restored
rm -f "$DISP_DONE"
(
SGET_F=$SGET_F.restore   # own file: the main loop also uses sget
sleep 15
if [ "${COLOR_MODE_RESTORE:-1}" = 1 ] && [ -f "$COLOR_STATE" ]; then
    want=$(cat "$COLOR_STATE"); now=$(sget system display_color_mode)
    case $want in ''|*[!0-9]*) want= ; rm -f "$COLOR_STATE" ;; esac   # 2e-2r stored an error text here
    [ -n "$want" ] && [ "$want" != "$now" ] && \
        settings put system display_color_mode "$want" && log "colour mode $now -> $want restored"
fi
if [ "${ADAPTIVE_RESTORE:-1}" = 1 ]; then
    if [ "$(cat "$ADAPTIVE_STATE" 2>/dev/null)" = 1 ]; then
        for k in setting_enable_color_temperature_regulation oplus_customize_comfort_color_temperature_enable; do
            [ "$(sget system $k)" = 1 ] || settings put system $k 1
        done
        log "adaptive colour restored"
    fi
    # 5i: restore each Bedtime key independently (Settings only toggles comfortable_rhythm).
    for k in oplus_customize_rhythm_health_enable oplus_customize_comfortable_rhythm_enable; do
        [ "$(cat "$BEDTIME_STATE.$k" 2>/dev/null)" = 1 ] || continue
        [ "$(sget system $k)" = 1 ] || { settings put system $k 1; log "bedtime $k restored"; }
    done
fi
rm -f "$SGET_F"
: > "$DISP_DONE"
) &

SYS_XML=/data/system/users/0/settings_system.xml
SYS_STAMP=/data/misc/pipa_port/display.stamp
rm -f "$SYS_STAMP"
remember_display() {
    if [ "${COLOR_MODE_RESTORE:-1}" = 1 ]; then
        cm=$(sget system display_color_mode)
        case "$cm" in ''|null) ;; *) [ "$cm" = "$(cat "$COLOR_STATE" 2>/dev/null)" ] || echo "$cm" > "$COLOR_STATE" ;; esac
    fi
    if [ "${ADAPTIVE_RESTORE:-1}" = 1 ]; then
        av=$(sget system setting_enable_color_temperature_regulation)
        case "$av" in 0|1) [ "$av" = "$(cat "$ADAPTIVE_STATE" 2>/dev/null)" ] || echo "$av" > "$ADAPTIVE_STATE" ;; esac
        for k in oplus_customize_rhythm_health_enable oplus_customize_comfortable_rhythm_enable; do
            bt=$(sget system $k)
            case "$bt" in 0|1) [ "$bt" = "$(cat "$BEDTIME_STATE.$k" 2>/dev/null)" ] || echo "$bt" > "$BEDTIME_STATE.$k" ;; esac
        done
    fi
}

# B7 / BUGS 147: libpipa_facecrop sets persist.vendor.facehal.rotation from the preview transform hint.

# B14: mirror ColorOS smart-case switch (device_case_enabled) into lid_behavior for pipa's SW_LID hall key.
LIDB=$(sget global lid_behavior)
# BUGS 307: gate *_check on settings_global.xml mtime and stamp BEFORE reading so concurrent writes are never missed;
# a failed sget removes the stamp to retry next tick.
GLOBAL_XML=/data/system/users/0/settings_global.xml
# 2s/8s/d9 (BUGS 165): sync pipa_anim_level to persist.sys.oplus.anim_level (2 Rich / 3 Smooth; boot restarts launcher).
ANIM_STAMP=/data/misc/pipa_port/anim.stamp
rm -f "$ANIM_STAMP"
ANIM_FIRST=1
anim_check() {
    [ -e "$ANIM_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$ANIM_STAMP" ] && return
    : > "$ANIM_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    # helper 2.5 (Pipa Helper > Effects > Animation style): global pipa_anim_level 2/3/4; else the config (3)
    want=$(sget global pipa_anim_level) || { rm -f "$ANIM_STAMP"; return; }   # a failed read: try again next time
    case $want in 2|3) ;; *) want=${ANIM_LEVEL:-2} ;; esac   # helper 2.8: Rich 2 / Smooth 3 (a stored Light 4 -> the default; d9: default Rich)
    case $want in 1|2|3|4) ;; *) want=2 ;; esac
    first=$ANIM_FIRST; ANIM_FIRST=0
    [ "$(getprop persist.sys.oplus.anim_level)" = "$want" ] && return
    setprop persist.sys.oplus.anim_level "$want"
    # 8s (BUGS 165): a change from the helper waits for its Apply button (pipa_fx_restart: SystemUI + launcher restart,
    # fx_check); only the first check after boot (config override) restarts the launcher itself.
    if [ "$first" = 1 ]; then
        am force-stop com.android.launcher </dev/null >/dev/null 2>&1
        am start -a android.intent.action.MAIN -c android.intent.category.HOME </dev/null >/dev/null 2>&1
        log "launcher animation tier -> $want (boot, launcher restarted)"
    else
        log "launcher animation tier -> $want (applied with the helper's Apply or at the next launcher start)"
    fi
}
# 5x: default persist.log.tag=I (quiet); pipa_verbose_logs=1 clears it to Android's default.
# BUGS 184: remember last setting value so unrelated settings_global.xml writes do not re-apply persist.log.tag
# (LSPosed lspd reverts persist.log.tag and spawns logd-reinit on every setprop).
LOG_STAMP=/data/misc/pipa_port/log.stamp
LOG_LAST=__unset__
rm -f "$LOG_STAMP"
log_check() {
    [ -e "$LOG_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$LOG_STAMP" ] && return
    : > "$LOG_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    v=$(sget global pipa_verbose_logs) || { rm -f "$LOG_STAMP"; return; }   # a failed read: try again next time
    case $v in 1) want= ;; *) want=I ;; esac
    [ "$want" = "$LOG_LAST" ] && return
    LOG_LAST=$want
    [ "$(getprop persist.log.tag)" = "$want" ] && return
    setprop persist.log.tag "$want"
    log "log level -> ${want:-default (verbose)}"
}
# 7x/d9: map pipa_live_blur (default 1) to persist.sys.oplus.systemui.dynamic_blur (applied on next SystemUI start).
BLUR_STAMP=/data/misc/pipa_port/blur.stamp
blur_check() {
    [ -e "$BLUR_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$BLUR_STAMP" ] && return
    : > "$BLUR_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    v=$(sget global pipa_live_blur) || { rm -f "$BLUR_STAMP"; return; }   # a failed read: try again next time
    case $v in 0) want=false ;; *) want=true ;; esac   # d9: unset = live (new default)
    [ "$(getprop persist.sys.oplus.systemui.dynamic_blur)" = "$want" ] && return
    setprop persist.sys.oplus.systemui.dynamic_blur "$want"
    log "live blur -> $want (SystemUI uses it after a reboot)"
}
# Helper 4.8: map pipa_vol_left (0=right default, 1=left) -> persist.sys.pipa.vol_left (init sets right_volume_key) + restart SystemUI.
VOL_STAMP=/data/misc/pipa_port/vol.stamp
rm -f "$VOL_STAMP"
VOL_FIRST=1
vol_side_check() {
    [ -e "$VOL_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$VOL_STAMP" ] && return
    : > "$VOL_STAMP"
    v=$(sget global pipa_vol_left) || { rm -f "$VOL_STAMP"; return; }
    case $v in 1) want=1 ;; *) want=0 ;; esac
    first=$VOL_FIRST; VOL_FIRST=0
    cur=$(getprop persist.sys.pipa.vol_left)
    [ "${cur:-0}" = "$want" ] && return
    setprop persist.sys.pipa.vol_left "$want"
    if [ "$first" = 0 ]; then
        kill -9 $(pidof com.android.systemui) 2>/dev/null
    fi
    log "volume bar side -> $([ "$want" = 1 ] && echo left || echo right)"
}
# dq (BUGS 305): map pipa_rec_120 (0=60 Hz default, 1=120 Hz) -> system multi_device_reduce_refresh_rate.
REC_STAMP=/data/misc/pipa_port/rec.stamp
rm -f "$REC_STAMP"
rec_rate_check() {
    [ -e "$REC_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$REC_STAMP" ] && return
    : > "$REC_STAMP"
    v=$(sget global pipa_rec_120) || { rm -f "$REC_STAMP"; return; }
    case $v in 1) want=3 ;; *) want=2 ;; esac
    cur=$(sget system multi_device_reduce_refresh_rate) || { rm -f "$REC_STAMP"; return; }
    case ",$cur," in
        *",virtual:com.oplus.screenrecorder,$want,"*) return ;;
        *",virtual:com.oplus.screenrecorder,"*)
            pre=${cur%%virtual:com.oplus.screenrecorder,*}
            rest=${cur#*virtual:com.oplus.screenrecorder,}
            case $rest in *,*) suf=,${rest#*,} ;; *) suf= ;; esac
            new="${pre}virtual:com.oplus.screenrecorder,${want}${suf}" ;;
        ",null,"|",,")
            new="wifi:,2,virtual:com.coloros.sharescreen,2,virtual:com.oplus.screenrecorder,$want" ;;
        *)
            new="$cur,virtual:com.oplus.screenrecorder,$want" ;;
    esac
    settings put system multi_device_reduce_refresh_rate "$new" </dev/null >/dev/null 2>&1
    log "screen recording refresh -> $([ "$want" = 3 ] && echo 120 || echo 60) Hz"
}
# BUGS 153/154/155: sync helper pen settings (pipa_pen_always, pipa_pen_buttons, pipa_kb_super) to kernel params on global XML change.
PEN_BT_CFG=${PEN_BT_ONLY:-1}
PPB=/sys/module/pipa_pen_buttons/parameters
PEN_SET_STAMP=/data/misc/pipa_port/pen_settings.stamp
# kernel hi13+ (nanosic driver). A fixed path: pipa_port may not list /sys/module (a glob found nothing, pt136 test)
KB_SUPER_P=/sys/module/nanosic_driver_v2/parameters/super_alone; [ -e "$KB_SUPER_P" ] || KB_SUPER_P=
rm -f "$PEN_SET_STAMP"
pen_settings_check() {
    [ -e "$PEN_SET_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$PEN_SET_STAMP" ] && return
    : > "$PEN_SET_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    v=$(sget global pipa_pen_always) || { rm -f "$PEN_SET_STAMP"; return; }   # a failed read: try again next time
    if [ -d "$PPB" ]; then
        c=$(sget global pipa_pen_buttons) || { rm -f "$PEN_SET_STAMP"; return; }
        [ "$c" = null ] && c="1 500"   # v9.3: default long press 380 -> 500 ms (BUGS 169)
        set -f; set -- $c; set +f
        case "$1" in 0|1|2|3) [ "$(cat $PPB/far_mode)" = "$1" ] || echo "$1" > $PPB/far_mode ;; esac
        case "$2" in [2-8][0-9][0-9]) [ "$(cat $PPB/long_ms)" = "$2" ] || echo "$2" > $PPB/long_ms ;; esac
        d=0; [ "$1" = 3 ] && { [ "${7:-none}" != none ] || [ "${8:-none}" != none ]; } && d=300
        [ "$(cat $PPB/double_ms)" = "$d" ] || echo "$d" > $PPB/double_ms
    fi
    # BUGS 155: Super key alone -> action only when the user chose one (else stock)
    if [ -n "$KB_SUPER_P" ]; then
        k=$(sget global pipa_kb_super) || { rm -f "$PEN_SET_STAMP"; return; }
        case "$k" in null|default) k=0 ;; *) k=1 ;; esac
        [ "$(cat "$KB_SUPER_P")" = "$k" ] || echo "$k" > "$KB_SUPER_P"
    fi
    [ "$conn" = 1 ] && ipe_state 2
    if [ "$PEN_BT_CFG" = 0 ] || [ "$v" = 1 ]; then n=0; else n=1; fi
    [ "$n" = "${PEN_BT_ONLY:-1}" ] && return
    PEN_BT_ONLY=$n
    if [ $n = 0 ]; then
        armed=0; log "pen input: always on (pens without Bluetooth)"
    elif [ "$conn" != 1 ] && [ -x "$IOCTL" ]; then
        "$IOCTL" pen off >/dev/null 2>&1; armed=0
        echo "$(date) pen off (always-on switch off, not connected)" >> "$PEN_LOG"
        log "pen input: only with the Bluetooth pen"
    fi
}
# BUGS 170 (kernel hi16+): mirror pipa_pen_near into pipa_pen_buttons/near_mode for HyperOS-style near-screen page keys.
PEN_NEAR_STAMP=/data/misc/pipa_port/pen_near.stamp
rm -f "$PEN_NEAR_STAMP"
pen_near_check() {
    [ -e "$PPB/near_mode" ] || return
    [ -e "$PEN_NEAR_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$PEN_NEAR_STAMP" ] && return
    : > "$PEN_NEAR_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    n=$(sget global pipa_pen_near) || { rm -f "$PEN_NEAR_STAMP"; return; }
    case "$n" in 1) ;; *) n=0 ;; esac
    [ "$(cat $PPB/near_mode)" = "$n" ] && return
    echo "$n" > $PPB/near_mode && log "pen near mode -> $n"
}
# 5l/8h: switch mi_thermald sconfig to the game thermal scene while pipa_game_fg=1 (-1 daily on exit/screen-off).
SCONFIG=/sys/devices/virtual/thermal/thermal_message/sconfig   # real path: /sys/class/thermal/... is a sysfs symlink
GAME_STAMP=/data/misc/pipa_port/game.stamp
rm -f "$GAME_STAMP"
GAME_SC=
game_scene() {   # $1 = scene; builtin echo only
    [ "$1" = "$GAME_SC" ] && return
    echo "$1" > "$SCONFIG" 2>/dev/null || return
    GAME_SC=$1
    log "thermal scene -> $1"
}
game_check() {
    [ -e "$GAME_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$GAME_STAMP" ] && return
    : > "$GAME_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    g=$(sget global pipa_game_fg) || { rm -f "$GAME_STAMP"; return; }
    # helper 2.5 (Pipa Helper > Games > Performance profile): global pipa_game_scene 20/13/10, 0 = off; else the config
    sc=$(sget global pipa_game_scene) || { rm -f "$GAME_STAMP"; return; }
    case $sc in 0|10|13|20) ;; *) sc=${GAME_THERMAL_SCENE:-20} ;; esac
    if [ "$g" = 1 ] && [ "$sc" != 0 ]; then game_scene "$sc"; else game_scene -1; fi
}
# 8h: pipa_fx_restart=1 restarts SystemUI and launcher once to apply blur/effects without rebooting.
FX_STAMP=/data/misc/pipa_port/fx.stamp
rm -f "$FX_STAMP"
# 9s: remove obsolete peak.stamp (lock-screen refresh is handled by ROM config).
rm -f /data/misc/pipa_port/peak.stamp
fx_check() {
    [ -e "$FX_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$FX_STAMP" ] && return
    : > "$FX_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    v=$(sget global pipa_fx_restart) || { rm -f "$FX_STAMP"; return; }
    [ "$v" = 1 ] || return
    settings put global pipa_fx_restart 0 </dev/null >/dev/null 2>&1
    kill -9 $(pidof com.android.systemui) 2>/dev/null
    am force-stop com.android.launcher </dev/null >/dev/null 2>&1
    am start -a android.intent.action.MAIN -c android.intent.category.HOME </dev/null >/dev/null 2>&1
    log "effects applied: SystemUI + launcher restarted (helper)"
}
# 8n: pipa_dexopt=1 runs pm bg-dexopt-job once on user request (2 while running, 0 after; pipa_dexopt_last = end epoch).
DEXOPT_STAMP=/data/misc/pipa_port/dexopt.stamp
DEXOPT_RUN=/data/misc/pipa_port/dexopt.run   # exists while the job runs (a PID test would also see a zombie)
rm -f "$DEXOPT_STAMP" "$DEXOPT_RUN"
dexopt_check() {
    [ -e "$DEXOPT_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$DEXOPT_STAMP" ] && return
    : > "$DEXOPT_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    v=$(sget global pipa_dexopt) || { rm -f "$DEXOPT_STAMP"; return; }
    [ -e "$DEXOPT_RUN" ] && return
    if [ "$v" = 2 ]; then settings put global pipa_dexopt 0 </dev/null >/dev/null 2>&1; return; fi
    [ "$v" = 1 ] || return
    : > "$DEXOPT_RUN"
    settings put global pipa_dexopt 2 </dev/null >/dev/null 2>&1
    log "optimise apps: background dexopt job started (helper)"
    (
        t0=$(date +%s)
        timeout -k 30 "${DEXOPT_T:-3600}" /system/bin/cmd package bg-dexopt-job </dev/null >/dev/null 2>&1; r=$?   # b9: 1 h limit
        t1=$(date +%s)
        settings put global pipa_dexopt_last "$t1" </dev/null >/dev/null 2>&1
        rm -f "$DEXOPT_RUN"
        settings put global pipa_dexopt 0 </dev/null >/dev/null 2>&1
        log "optimise apps: done (exit $r, $((t1 - t0)) s)"
    ) &
}
# 8q: pipa_logs=1 runs collect_logs.sh once (2 while running, 0 after; writes bundle name to pipa_logs_file).
LOGS_STAMP=/data/misc/pipa_port/logs.stamp
LOGS_RUN=/data/misc/pipa_port/logs.run
rm -f "$LOGS_STAMP" "$LOGS_RUN"
logs_check() {
    [ -e "$LOGS_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$LOGS_STAMP" ] && return
    : > "$LOGS_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    v=$(sget global pipa_logs) || { rm -f "$LOGS_STAMP"; return; }
    [ -e "$LOGS_RUN" ] && return
    if [ "$v" = 2 ]; then settings put global pipa_logs 0 </dev/null >/dev/null 2>&1; return; fi
    [ "$v" = 1 ] || return
    : > "$LOGS_RUN"
    settings put global pipa_logs 2 </dev/null >/dev/null 2>&1
    log "collect logs: started (helper)"
    (
        f=$(timeout -k 10 "${LOGS_T:-300}" sh "$MODDIR/collect_logs.sh" </dev/null 2>/dev/null)   # b9: 5 min limit
        [ -n "$f" ] && settings put global pipa_logs_file "$f" </dev/null >/dev/null 2>&1
        rm -f "$LOGS_RUN"
        settings put global pipa_logs 0 </dev/null >/dev/null 2>&1
        log "collect logs: done (${f:-failed})"
    ) &
}
# BUGS 317: pipa_batrep=1 resets batterystats and records start time|%; =3 collects battery_report.sh bundle (2 while running).
BATREP_STAMP=/data/misc/pipa_port/batrep.stamp
BATREP_RUN=/data/misc/pipa_port/batrep.run
rm -f "$BATREP_STAMP" "$BATREP_RUN"
batrep_check() {
    [ -e "$BATREP_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$BATREP_STAMP" ] && return
    : > "$BATREP_STAMP"
    v=$(sget global pipa_batrep) || { rm -f "$BATREP_STAMP"; return; }
    [ -e "$BATREP_RUN" ] && return
    if [ "$v" = 2 ]; then settings put global pipa_batrep 0 </dev/null >/dev/null 2>&1; return; fi
    if [ "$v" = 1 ]; then
        : > "$BATREP_RUN"
        settings put global pipa_batrep 2 </dev/null >/dev/null 2>&1
        (
            dumpsys batterystats --reset </dev/null >/dev/null 2>&1
            cap=$(cat /sys/class/power_supply/battery/capacity 2>/dev/null)
            settings put global pipa_batrep_start "$(date +%s)|${cap:-0}" </dev/null >/dev/null 2>&1
            rm -f "$BATREP_RUN"
            settings put global pipa_batrep 0 </dev/null >/dev/null 2>&1
            log "battery report: started (${cap:-0}%)"
        ) &
        return
    fi
    [ "$v" = 3 ] || return
    : > "$BATREP_RUN"
    settings put global pipa_batrep 2 </dev/null >/dev/null 2>&1
    log "battery report: collecting (helper)"
    (
        f=$(timeout -k 10 "${LOGS_T:-300}" sh "$MODDIR/battery_report.sh" </dev/null 2>/dev/null)
        [ -n "$f" ] && settings put global pipa_batrep_file "$f" </dev/null >/dev/null 2>&1
        settings delete global pipa_batrep_start </dev/null >/dev/null 2>&1
        rm -f "$BATREP_RUN"
        settings put global pipa_batrep 0 </dev/null >/dev/null 2>&1
        log "battery report: done (${f:-failed})"
    ) &
}
# 9x (BUGS 220): pipa_sau=1 triggers a stock SAU check, waits up to 60 s for has_update.xml, and writes pkg:ver to pipa_sau_found.
SAU_STAMP=/data/misc/pipa_port/sau.stamp
SAU_RUN=/data/misc/pipa_port/sau.run
SAU_PREF=/data/user_de/0/com.oplus.sau/shared_prefs/has_update.xml
rm -f "$SAU_STAMP" "$SAU_RUN"
sau_check() {
    [ -e "$SAU_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$SAU_STAMP" ] && return
    : > "$SAU_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    v=$(sget global pipa_sau) || { rm -f "$SAU_STAMP"; return; }
    [ -e "$SAU_RUN" ] && return
    if [ "$v" = 2 ]; then settings put global pipa_sau 0 </dev/null >/dev/null 2>&1; return; fi
    [ "$v" = 1 ] || return
    : > "$SAU_RUN"
    settings put global pipa_sau 2 </dev/null >/dev/null 2>&1
    log "oppo app updates: check started (helper)"
    (
        am broadcast -a com.oplusos.sau.broadcast.TEST_CHECK_UPDATE \
            -n com.oplus.sau/com.oplusos.sau.strategy.StrategyReceiver </dev/null >/dev/null 2>&1
        i=0
        while [ $i -lt 20 ] && ! [ "$SAU_PREF" -nt "$SAU_RUN" ]; do sleep 3; i=$((i + 1)); done
        found=
        [ -r "$SAU_PREF" ] || log "oppo app updates: cannot read $SAU_PREF (sepolicy?)"
        [ -r "$SAU_PREF" ] && while IFS= read -r l; do
            case "$l" in *'value="true"'*)
                l=${l#*name=\"}; p=${l%%\"*}
                # offered versionCode (new_ver.xml): the helper hides apps that already have it, are disabled
                # or are not installed (SAU lists apps for the model that are not on the tablet)
                v=$(grep -F "name=\"$p\"" "${SAU_PREF%/*}/new_ver.xml" 2>/dev/null | sed -n 's/.*value="\([0-9]*\)".*/\1/p')
                found="$found${found:+ }$p${v:+:$v}" ;;
            esac
        done < "$SAU_PREF"
        settings put global pipa_sau_found "$found" </dev/null >/dev/null 2>&1
        settings put global pipa_sau_last "$(date +%s)" </dev/null >/dev/null 2>&1
        rm -f "$SAU_RUN"
        settings put global pipa_sau 0 </dev/null >/dev/null 2>&1
        log "oppo app updates: done (${found:-none})"
    ) &
}
# b5 (BUGS 247): mirror helper's pipa_sota_ver ("<ota>|<ver>") to persist.sys.oplus.sota_ver_curr (clears on donor change).
SOTA_STAMP=/data/misc/pipa_port/sotaver.stamp
rm -f "$SOTA_STAMP"
sota_ver_check() {
    [ -e "$SOTA_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$SOTA_STAMP" ] && return
    : > "$SOTA_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    v=$(sget global pipa_sota_ver) || { rm -f "$SOTA_STAMP"; return; }
    want=
    # mksh: an unquoted | in ${v#*|} is pattern alternation (nothing stripped, pt200): quote it
    case "$v" in "$(getprop ro.build.version.ota)|"?*) want=${v#*"|"} ;; esac
    case "$want" in *[!A-Za-z0-9._\(\)-]*) want= ;; esac
    [ ${#want} -le 40 ] || want=
    cur=$(getprop persist.sys.oplus.sota_ver_curr)
    [ "$want" = "$cur" ] && return
    setprop persist.sys.oplus.sota_ver_curr "$want"
    log "SOTA version: '$cur' -> '$want'"
}
# 9d (BUGS 193): pipa_ota=1 runs update_engine_client on pipa_ota_payload (2 running, 3 done, 4 failed; port key only).
OTA_STAMP=/data/misc/pipa_port/ota.stamp
OTA_RUN=/data/misc/pipa_port/ota.run
OTA_LOG=/data/misc/pipa_port/ota.log
OTA_SLOT=/data/misc/pipa_port/ota.slot   # "<slot> <boot_id>" when an install finished (3): checked after the restart
rm -f "$OTA_STAMP" "$OTA_RUN"
ota_set() { settings put global "$1" "$2" </dev/null >/dev/null 2>&1; }
# 9d: dual-boot guard — allow empty, port mkboot.sh header v3, or 4.19 kernel in target boot slot (rules_9d).
ota_boot_ok() {
    [ -r "$1" ] || return 1
    [ -z "$(head -c 4096 "$1" | tr -d '\000' | head -c 1)" ] && return 0
    if [ "$(head -c 8 "$1")" = "ANDROID!" ] && [ "$(head -c 20 "$1" | tail -c 4 | od -An -tx1 | tr -d ' \n')" = 3c060020 ] &&
        [ "$(head -c 44 "$1" | tail -c 4 | od -An -tu4 | tr -d ' \n')" = 3 ]; then
        return 0
    fi
    head -c 67108864 "$1" | grep -aq 'Linux version 4\.19\.'
}
# df (BUGS 289): copy local:<relpath> zip into /data/ota_package (ota_package_file label) with size + 512 MiB free check.
OTA_LOCAL=/data/ota_package/pipa-local-ota.zip
rm -f "$OTA_LOCAL"
ota_local_copy() {
    src=/data/media/0/$1
    sz=$(stat -c %s "$src" 2>/dev/null) || { log "ota: local file missing: $1"; return 1; }
    free=$(stat -f -c '%a %S' /data 2>/dev/null | awk '{printf "%d", $1 * $2 / 1024}')   # KiB (df stats every mount: avc noise)
    if [ $((sz / 1024 + 524288)) -gt "${free:-0}" ]; then
        log "ota: local file $1: not enough space (${free:-?} KiB free)"; return 1
    fi
    ota_set pipa_ota_progress "0 0"
    rm -f "$OTA_LOCAL"
    if ! cat "$src" > "$OTA_LOCAL" 2>/dev/null || [ "$(stat -c %s "$OTA_LOCAL" 2>/dev/null)" != "$sz" ]; then
        rm -f "$OTA_LOCAL"; log "ota: local file $1: copy failed"; return 1
    fi
    chmod 644 "$OTA_LOCAL"
    log "ota: local file $1 ($sz bytes) copied for update_engine"
    echo "file://$OTA_LOCAL"
}
ota_check() {
    [ -e "$OTA_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$OTA_STAMP" ] && return
    : > "$OTA_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    v=$(sget global pipa_ota) || { rm -f "$OTA_STAMP"; return; }
    [ -e "$OTA_RUN" ] && return
    if [ "$v" = 2 ]; then ota_set pipa_ota_error "interrupted (restart during the install)"; ota_set pipa_ota 4; return; fi
    if [ "$v" = 3 ] && [ -f "$OTA_SLOT" ]; then
        read -r s0 b0 < "$OTA_SLOT"; b1=$(cat /proc/sys/kernel/random/boot_id)
        [ "$b0" = "$b1" ] && return     # no restart yet
        rm -f "$OTA_SLOT"
        if [ "$s0" != "$(getprop ro.boot.slot_suffix)" ]; then
            ota_set pipa_ota 0; log "ota: running the new system (slot $(getprop ro.boot.slot_suffix))"
        else
            ota_set pipa_ota_error "the new system did not start; the tablet is back on the old one"; ota_set pipa_ota 4
            log "ota: still on slot $s0 after the restart (fallback)"
        fi
        return
    fi
    [ "$v" = 1 ] || return
    p=$(sget global pipa_ota_payload) || { rm -f "$OTA_STAMP"; return; }
    # 9h: parse '^'-separated payloads (delta then full) and space-separated mirrors ("url...|offset|size|headers").
    rest=$p; n=0
    while [ -n "$rest" ]; do
        e=${rest%%"^"*}; case $rest in *"^"*) rest=${rest#*"^"} ;; *) rest= ;; esac
        # mksh: an unquoted | in a pattern is an alternation (empty fields, test 2026-11-25): quote it
        us=${e%%"|"*}; r=${e#*"|"}; off=${r%%"|"*}; r=${r#*"|"}; size=${r%%"|"*}; hdr=${r#*"|"}
        case "$off$size" in ''|*[!0-9]*) n=-1; break ;; esac
        [ -n "$us" ] && [ -n "$hdr" ] && [ "$hdr" != "$r" ] || { n=-1; break; }
        while [ -n "$us" ]; do
            u=${us%%" "*}; case $us in *" "*) us=${us#*" "} ;; *) us= ;; esac
            case "$u" in https://*|file:///data/ota_package/*) ;;
                # BUGS 289 (helper "Install from file"): a zip in the tablet's own storage, path below /data/media/0
                local:*) case "${u#local:}" in ''|/*|*..*|*[!A-Za-z0-9._/@+=,-]*) n=-1; break 2 ;; esac
                    [ -f "/data/media/0/${u#local:}" ] || { n=-1; break 2; } ;;
                *) n=-1; break 2 ;; esac
        done
        n=$((n + 1))
    done
    if [ "$n" -lt 1 ]; then
        ota_set pipa_ota_error "bad payload data"; ota_set pipa_ota 4; log "ota: bad payload data"; return
    fi
    # the port payloads are built for encrypted /data: a -noenc build (step 3x, fstab without encryption) would get
    # an fstab that wants encryption on a plain /data and would not start
    if [ "$(getprop ro.crypto.state)" != encrypted ]; then
        ota_set pipa_ota_error "this build has no /data encryption (noenc): update with the PC scripts"
        ota_set pipa_ota 4; log "ota: refused, ro.crypto.state $(getprop ro.crypto.state)"; return
    fi
    # stock updater rule: 30 % battery, or the charger in (the install and the first start take a while)
    cap=; read -r cap < /sys/class/power_supply/battery/capacity 2>/dev/null
    inp=; read -r inp < /sys/class/power_supply/usb/present 2>/dev/null
    if [ "${cap:-0}" -lt 30 ] && [ "$inp" != 1 ]; then
        ota_set pipa_ota_error "battery below 30 %: connect the charger and try again"
        ota_set pipa_ota 4; log "ota: refused, battery ${cap:-?} %"; return
    fi
    case "$(getprop ro.boot.slot_suffix)" in _a) tgt=_b ;; *) tgt=_a ;; esac
    if ! ota_boot_ok "/dev/block/by-name/boot$tgt"; then
        ota_set pipa_ota_error "boot slot ${tgt#_} holds another system (Linux or UEFI dual boot?); the update would replace it. Update with the PC scripts instead"
        ota_set pipa_ota 4; log "ota: refused, boot$tgt is not a port boot image (dual boot?)"; return
    fi
    : > "$OTA_RUN"
    settings delete global pipa_ota_error </dev/null >/dev/null 2>&1
    ota_set pipa_ota_progress "0 0"
    ota_set pipa_ota 2
    log "ota: install started ($n payload(s))"
    (
        rest=$p; code=; e=; hard=; soft=
        while [ -n "$rest" ]; do
            x=${rest%%"^"*}; case $rest in *"^"*) rest=${rest#*"^"} ;; *) rest= ;; esac
            us=${x%%"|"*}; r=${x#*"|"}; off=${r%%"|"*}; r=${r#*"|"}; size=${r%%"|"*}
            hdr=$(echo "${r#*"|"}" | tr ';' '\n')
            while [ -n "$us" ]; do
                u=${us%%" "*}; case $us in *" "*) us=${us#*" "} ;; *) us= ;; esac
                case "$u" in local:*) u=$(ota_local_copy "${u#local:}") || { hard=60; break 2; } ;; esac
                if ota_try "$u" "$off" "$size" "$hdr"; then
                    rm -f "$OTA_LOCAL"
                    echo "$(getprop ro.boot.slot_suffix) $(cat /proc/sys/kernel/random/boot_id)" > "$OTA_SLOT"
                    [ "${OTA_MODS_PAUSE:-1}" = 1 ] && ota_mods_off
                    ota_set pipa_ota_progress "6 100"; ota_set pipa_ota 3; log "ota: installed, restart needed"
                    rm -f "$OTA_RUN"; exit 0
                fi
                e=$(grep -E 'onPayloadApplicationComplete|ERROR' "$OTA_LOG" | tail -1 | cut -c1-200)
                code=$(grep 'onPayloadApplicationComplete' "$OTA_LOG" | tail -1 | sed -n 's/.*(\([0-9]*\)))*$/\1/p')
                log "ota: attempt failed (${u%%\?*}): $e"
                # report the real cause: a signature, fit or space error wins over a mirror download error
                case "$code" in 9|10|11|21|32) soft=$code ;; *) hard=$code ;; esac
                # no space (60) or an older build (51): no other mirror or payload helps
                case "$code" in 60|51) break 2 ;; esac
            done
        done
        rm -f "$OTA_LOCAL"
        code=${hard:-$soft}
        ota_set pipa_ota_error "$(ota_why "$code") (error ${code:-?})"; ota_set pipa_ota 4; log "ota: failed: $e"
        rm -f "$OTA_RUN"
    ) &
}
# a5 (BUGS 221): pause enabled root modules over the first-boot VAB snapshot merge so they do not stall IO;
# re-enable after `update_engine_client --merge` (or immediately on slot fallback). Line 1 of ota.mods = "<slot> <boot_id>".
OTA_MODS=/data/misc/pipa_port/ota.mods
ota_mods_off() {
    [ -d /data/adb/modules ] || return 0
    [ -f "$OTA_MODS" ] && tail -n +2 "$OTA_MODS" > "$OTA_MODS.ids" || : > "$OTA_MODS.ids"
    for m in /data/adb/modules/*; do
        [ -f "$m/module.prop" ] || continue
        [ -e "$m/disable" ] || [ -e "$m/remove" ] && continue
        : > "$m/disable" 2>/dev/null && echo "${m##*/}" >> "$OTA_MODS.ids"
    done
    n=$(grep -c . "$OTA_MODS.ids")
    if [ "$n" -gt 0 ]; then
        { echo "$(getprop ro.boot.slot_suffix) $(cat /proc/sys/kernel/random/boot_id)"; cat "$OTA_MODS.ids"; } > "$OTA_MODS"
        ota_set pipa_ota_mods_off "$n"; log "ota: $n root module(s) paused until the merge: $(tr '\n' ' ' < "$OTA_MODS.ids")"
    fi
    rm -f "$OTA_MODS.ids"
}
ota_mods_on() {
    [ -f "$OTA_MODS" ] || return 0
    tail -n +2 "$OTA_MODS" | while read -r id; do
        case "$id" in ''|*/*|.*) continue ;; esac
        rm -f "/data/adb/modules/$id/disable"
    done
    n=$(tail -n +2 "$OTA_MODS" | grep -c .)
    rm -f "$OTA_MODS"
    settings delete global pipa_ota_mods_off </dev/null >/dev/null 2>&1
    ota_set pipa_ota_mods_on "$n"; log "ota: $n root module(s) back on after the next restart ($1)"
}
ota_mods_boot() {
    # pipa_ota_mods_on is the "restart to load them" note of the last boot: a new boot has loaded them
    [ -f "$STATE/ota_mods_on.boot" ] && [ "$(cat "$STATE/ota_mods_on.boot")" != "$(cat /proc/sys/kernel/random/boot_id)" ] && {
        settings delete global pipa_ota_mods_on </dev/null >/dev/null 2>&1; rm -f "$STATE/ota_mods_on.boot"; }
    [ -f "$OTA_MODS" ] || return 0
    read -r s0 b0 < "$OTA_MODS"
    [ "$b0" = "$(cat /proc/sys/kernel/random/boot_id)" ] && return 0     # no restart since the install
    if [ "$s0" = "$(getprop ro.boot.slot_suffix)" ]; then
        ota_mods_on "fallback to the old slot"; cat /proc/sys/kernel/random/boot_id > "$STATE/ota_mods_on.boot"; return 0
    fi
    (
        if update_engine_client --merge </dev/null >"$OTA_LOG.merge" 2>&1; then
            ota_mods_on "merge done"; cat /proc/sys/kernel/random/boot_id > "$STATE/ota_mods_on.boot"
        else
            log "ota: merge wait failed, modules stay paused: $(tail -1 "$OTA_LOG.merge" | cut -c1-160)"
        fi
    ) &
}
[ "${OTA_MODS_PAUSE:-1}" = 1 ] && ota_mods_boot
# update_engine ErrorCode (common/error_code.h) -> text for Pipa Helper ("Install failed: <text> (error N)")
ota_why() {
    case "$1" in
        9) echo "download failed (network or server busy); try again later" ;;
        10|11|21|32) echo "the downloaded file is damaged or not the update; try again later" ;;
        12|18|24|25|26|33) echo "the update failed the signature check (not from this port, or damaged): nothing installed" ;;
        20|27|28|29) echo "the update does not fit the installed system: nothing installed" ;;
        51) echo "the update is older than the installed system" ;;
        60) echo "not enough free storage: free some space and try again" ;;
        48) echo "cancelled" ;;
        *) echo "update_engine error" ;;
    esac
}
# One update_engine install attempt; progress to pipa_ota_progress while it runs. 0 = installed.
ota_try() {
    update_engine_client --update --follow --payload="$1" --offset="$2" --size="$3" --headers="$4" \
        </dev/null >"$OTA_LOG" 2>&1 &
    uec=$!
    last=
    while kill -0 $uec 2>/dev/null; do
        sleep 3
        s=$(grep 'onStatusUpdate(' "$OTA_LOG" | tail -1 | sed -n 's/.*(\([0-9]*\)), \([0-9.]*\)).*/\1 \2/p')
        [ -n "$s" ] || continue
        f=${s#* }; case $f in 1|1.0*) pc=100 ;; 0.*) pc=$(echo "${f#0.}00" | cut -c1-2); pc=${pc#0} ;; *) pc=0 ;; esac
        n="${s%% *} ${pc:-0}"
        [ "$n" = "$last" ] || { ota_set pipa_ota_progress "$n"; last=$n; }
    done
    wait $uec
}
LID_STAMP=/data/misc/pipa_port/lid.stamp
rm -f "$LID_STAMP"
lid_check() {   # [ -nt ] is a builtin test: no stat process per second
    [ -e "$LID_STAMP" ] && ! [ "$GLOBAL_XML" -nt "$LID_STAMP" ] && return
    : > "$LID_STAMP"   # BUGS 307: stamp before the reads (note at GLOBAL_XML)
    lid_sync
}
lid_sync() {
    case "$(sget global device_case_enabled)" in 0) want=0 ;; *) want=1 ;; esac
    [ "$want" = "$LIDB" ] && return
    settings put global lid_behavior $want
    LIDB=$want
    log "smart case switch -> lid_behavior $want"
}

# ------------------------------------------------------------- keyboard link
# xiaomi-keyboard only access()es /dev/input/event12 as its "keyboard present" flag; on pipa
# the case never lands on event12, so link it there while attached.
KB_LINK=/dev/input/event12
kb_node() {
    awk '/^N: Name=/ { kb = ($0 ~ /Name="(Xiaomi|Mi) (Keyboard|Consumer( Control)?|Touchpad)"/) }
         /^H: Handlers=/ && kb { if (match($0, /event[0-9]+/)) { print substr($0, RSTART, RLENGTH); exit } }' \
        /proc/bus/input/devices 2>/dev/null
}
kb_link() {
    node=$(kb_node)
    if [ -n "$node" ] && [ "$node" != event12 ]; then
        if [ -L "$KB_LINK" ]; then
            [ "$(readlink "$KB_LINK")" = "$node" ] && return
            rm -f "$KB_LINK"
        elif [ -e "$KB_LINK" ]; then
            return
        fi
        ln -s "$node" "$KB_LINK" && chcon -h u:object_r:input_device:s0 "$KB_LINK" 2>/dev/null
        log "keyboard on $node -> $KB_LINK linked"
    elif [ -z "$node" ] && [ -L "$KB_LINK" ]; then
        rm -f "$KB_LINK" && log "keyboard gone -> $KB_LINK removed"
    fi
}

# ------------------------------------------------------------ keyboard guard
# 2j: start xiaomi-keyboard only while MCU hall bit 0 reports attached (else it polls accel ~7x/s and blocks SLPI sleep).
KB_HALL=/sys/devices/virtual/nanodev/nanodev0/_version176x
kb_attached() {
    echo 1 > "$KB_HALL" 2>/dev/null || return 1
    nap 0.1
    case $(< "$KB_HALL") in *'Connected=[1]'*) return 0 ;; esac
    return 1
}
kb_guard() {
    if kb_attached; then want=running; else want=stopped; fi
    # getprop is a process: only when the wanted state changes, and every 60 screen-on seconds to catch a start or
    # stop from outside (was every 3 s, ~1200 processes an hour with the screen on)
    [ "$want" = "${KB_WANT:-}" ] && [ $((tick - ${KB_CHECKED:-0})) -lt 60 ] && return
    KB_WANT=$want; KB_CHECKED=$tick
    now=$(getprop init.svc.xiaomi-keyboard)
    [ -z "$now" ] || [ "$now" = "$want" ] && return
    if [ $want = running ]; then setprop ctl.start xiaomi-keyboard; else setprop ctl.stop xiaomi-keyboard; fi
    log "keyboard $( [ $want = running ] && echo attached || echo absent ) -> xiaomi-keyboard $want"
}
[ "${KEYBOARD_GUARD:-1}" = 1 ] && [ -e "$KB_HALL" ] && kb_guard

# ------------------------------------------------------------- keyboard fold
# 6k (BUGS 95, walt-r20+): enable nanosic fold_remove so folded cover hides keypad devices and on-screen IME returns.
KB_FOLD=/sys/module/nanosic_driver_v2/parameters/fold_remove
KB_FOLD_KERNEL=0
if [ -e "$KB_FOLD" ]; then
    KB_FOLD_KERNEL=1                    # the event12 link below is not needed (and not wanted) any more
    if [ "${KEYBOARD_FOLD_REMOVE:-1}" = 1 ]; then
        echo 1 > "$KB_FOLD" 2>/dev/null && log "keyboard fold: kernel removes the keypad devices while folded"
    fi
    # 6l: hide on-screen IME while hardware keyboard is active, once per install on walt-r20+ (undoes 2v).
    if [ ! -e "$STATE/hard_kb_ime_default_set" ]; then
        settings put secure show_ime_with_hard_keyboard 0 </dev/null >/dev/null 2>&1
        touch "$STATE/hard_kb_ime_default_set"
        log "on-screen keyboard hides while a hardware keyboard is active (show_ime_with_hard_keyboard=0, once)"
    fi
fi

# ------------------------------------------------------------------------ pen
# Arm touch-IC pen mode on screen-on, run pen_keys.sh, sync IPeManager state/120 Hz lock on dock/undock,
# and publish pipa_pen_state "<connected> <docked> <soc>" for Pipa Helper.
PEN_HALL=/sys/class/power_supply/fuda/reverse_chg_hall4
PEN_HALL3=/sys/class/power_supply/fuda/reverse_chg_hall3   # second dock magnet (pen the other way round)
PEN_SOC=/sys/class/power_supply/wireless/reverse_pen_soc
IOCTL=$MODDIR/xiaomi_touch_ioctl
PEN_LOG=/data/local/tmp/pipa_pen.log

DEVS=
pen_connected() {   # also keeps /proc/bus/input/devices in DEVS for kb_link
    DEVS=$(< /proc/bus/input/devices)
    case $DEVS in *'Name="Xiaomi Smart Pen"'*) return 0 ;; esac
    return 1
}
pen_docked() { h=; h3=; read -r h < "$PEN_HALL" 2>/dev/null; read -r h3 < "$PEN_HALL3" 2>/dev/null; [ "$h" = 0 ] || [ "$h3" = 0 ]; }
pen_mac() {
    awk '/^\[/ { m = $0 } /^Name = Xiaomi Smart Pen$/ { m = substr(m, 2, length(m) - 2); gsub(/:/, "", m); print tolower(m); exit }' \
        /data/misc/bluedroid/bt_config.conf 2>/dev/null
}
# BUGS 153: OPPO apps take pencil clicks only while Global ipe_pencil_connect_state = 2 (IPeManager sets it for its own
# BLE pencils; Notes registers its PENCIL_DOUBLE_CLICK receiver then). 2 while the Xiaomi pen is connected, 0 when not.
ipe_state() {
    [ "$(sget global ipe_pencil_connect_state)" = "$1" ] && return
    settings put global ipe_pencil_connect_state "$1" </dev/null >/dev/null 2>&1
    log "ipe_pencil_connect_state=$1"
}
pen_present() {
    am startservice --user 0 -a com.oplus.ipemanager.action.PENCIL_STATUS_CHANGE \
        -p com.oplus.ipemanager --es present "$1" --es macAddr "$(pen_mac)" --es pencilId 1 >/dev/null 2>&1
    log "pen present=$1"
}
# 2p: trigger patched IPeManager's live-alert battery capsule on dock/undock (pipa_pen_fluid=1 suppresses helper pill).
pen_fluid() {
    [ "${PEN_FLUID:-1}" = 1 ] || return 0
    case $1 in ''|*[!0-9]*) ;; *) settings put global ipe_pencil_battery_level "$1" </dev/null >/dev/null 2>&1 ;; esac
    pen_present 1
}
LOCK=
pen_lock() {   # cached: no settings call unless the state changes
    [ "$LOCK" = "$1" ] && return
    settings put global settings_enable_oppo_pencil "$1"
    LOCK=$1
    log "pen stylus lock -> $1"
}
pen_wake() {
    ok=1
    for i in 1 2 3; do
        "$IOCTL" pen on >/dev/null 2>&1 || ok=0
        nap 0.5   # 110: builtin wait, no sleep process (3 per screen-on before)
    done
    echo "$(date) pen on applied ok=$ok" >> "$PEN_LOG"
    [ $ok = 1 ]
}
pen_keys_alive() {   # mksh drops the NUL bytes of cmdline: "sh/system_ext/pipa_port/pen_keys.sh"
    p=; read -r p < /data/local/tmp/pipa_pen_keys.pid 2>/dev/null
    [ -n "$p" ] && [ -r "/proc/$p/cmdline" ] || return 1
    case $(< "/proc/$p/cmdline") in *pen_keys.sh*) return 0 ;; esac
    return 1
}
pen_keys_start() {
    pen_keys_alive && return
    for p in $(pgrep -f 'getevent -lt /dev/input'); do kill -9 "$p" 2>/dev/null; done
    nohup sh "$MODDIR/pen_keys.sh" >/dev/null 2>&1 &
    echo "$(date) started pen_keys.sh" >> "$PEN_LOG"
}

# ------------------------------------------------------------------ charge hold
# 3z/4m/4p/4w/dl (BUGS 50, 63, 320): enforce charging limit (chg_cfg14/5; Only <stop> starts a hold) and bypass (chg_cfg25).
# Both holds keep the 100 mA FCC cap on (no PD charge-pump window); stop adds night_charging=1 + battery_input_suspend=1.
CHG_IS=/sys/class/power_supply/battery/battery_input_suspend
CHG_NC=/sys/class/power_supply/battery/night_charging
CHG_CAP=/sys/class/power_supply/battery/capacity
CHG_IN=/sys/class/power_supply/usb/present   # not online: a PC port gives online 0 (pc_port is online), present 1
CHG_REF=$STATE/chg_ref   # chg_ref0/1: rewritten in turn every 300 ticks; the older one is the freshness limit
: > "${CHG_REF}0" 2>/dev/null; : > "${CHG_REF}1" 2>/dev/null; chg_par=0
CHG_RC=/sys/class/qcom-battery/restrict_chg
CHG_RI=/sys/class/qcom-battery/restrict_cur
CHG_BYPASS_UA=100000
# chg_held: 0 = normal, 1 = charging off (charge limit), 2 = charge current capped (bypass)
chg_low=0   # 4w: 1 = the level was below 15 %: no bypass cap before 20 %
chg_wl=0; echo pipa_chg > /sys/power/wake_unlock 2>/dev/null   # 9o: no wake lock left from a service restart
chg_held=0
chg_ri=; read -r chg_ri < "$CHG_RI" 2>/dev/null
v=; read -r v < "$CHG_RC" 2>/dev/null
if [ "$v" = 1 ] && [ "$chg_ri" = "$CHG_BYPASS_UA" ]; then   # our cap (+ stop) from before a restart
    chg_held=2; chg_ri=1000000; v=; read -r v < "$CHG_IS" 2>/dev/null; [ "$v" = 1 ] && chg_held=1
fi
chg_uncap() { echo 0 > "$CHG_RC"; [ -n "$chg_ri" ] && echo "$chg_ri" > "$CHG_RI"; }
chg_capon() { read -r chg_ri < "$CHG_RI" 2>/dev/null; echo "$CHG_BYPASS_UA" > "$CHG_RI" && echo 1 > "$CHG_RC"; }
chg_stopon() { echo 1 > "$CHG_NC"; echo 1 > "$CHG_IS"; }   # night_charging first: no uevent clears the suspend
chg_stopoff() { echo 0 > "$CHG_NC"; echo 0 > "$CHG_IS"; }
chg_limit() {   # <on> <level>: keep the lowest active level in $lim
    case $1 in 1) ;; *) return ;; esac
    case $2 in ""|*[!0-9]*) return ;; esac
    [ "$2" -ge 20 ] && [ "$2" -lt "$lim" ] && lim=$2
}
chg_hold() {
    [ -w "$CHG_RI" ] && [ -w "$CHG_IS" ] || return
    local v= c= want=1 why= bp=0 IFS=+
    lim=100
    v=; read -r v 2>/dev/null < "$STATE/chg_cfg25"
    case $v in "1+switch=1"*) [ "$STATE/chg_cfg25" -nt "${CHG_REF}$((1 - chg_par))" ] && bp=1 ;; esac
    v=
    read -r v < "$STATE/chg_cfg14" 2>/dev/null
    case $v in 2++*) set -- ${v#2++}; chg_limit "$1" "$2" ;; esac
    v=; read -r v < "$STATE/chg_cfg5" 2>/dev/null
    case $v in 4++*) set -- ${v#4++}; chg_limit "$1" "$2" ;; esac
    read -r c < "$CHG_CAP" 2>/dev/null
    case $c in ''|*[!0-9]*) return ;; esac
    # limit: above it charging off (the battery drains slowly); at it, or held and less than 3 % below it, the charge
    # current is capped (the charger powers the tablet, the battery takes <= 0.1 A); without the cap node: off
    if [ $lim -lt 100 ]; then
        if [ "$c" -gt $lim ]; then want=0
        elif [ "$c" -ge $lim ] || { [ $chg_held != 0 ] && [ "$c" -gt $((lim - 3)) ]; }; then want=2; fi
        [ $want != 1 ] && why="limit $lim"
    fi
    # want: 1 = charge, 0 = charging off (limit reached), 2 = bypass (cap); the limit wins over bypass
    # 4w (BUGS-TODO 63): hysteresis. Below 15 % full charge; the bypass cap comes back only at 20 % (before: at
    # 15 %, so under a game load it switched cap/charge at 14/15 % every few minutes).
    [ "$c" -lt 15 ] && chg_low=1
    [ "$c" -ge 20 ] && chg_low=0
    if [ $want = 1 ] && [ $bp = 1 ] && [ "$c" -ge 15 ] && [ -w "$CHG_RI" ]; then
        if [ $chg_low = 0 ]; then want=2; why=bypass; else why="bypass after low level: charge to 20 %"; fi
    fi
    v=; read -r v 2>/dev/null < "$CHG_IN"
    [ "$v" = 0 ] && want=1 && why=unplugged
    # 9o (BUGS 204): hold a 30 s auto-expiring wake lock within 4 % of the limit so suspend does not charge past it.
    if [ "$v" != 0 ] && [ $lim -lt 100 ] && [ $want = 1 ] && [ "$c" -ge $((lim - 4)) ]; then
        echo "pipa_chg 30000000000" > "${WL_DIR:-/sys/power}/wake_lock" 2>/dev/null
        [ $chg_wl = 0 ] && log "charge hold: awake near the limit ($c %, limit $lim)"; chg_wl=1
    elif [ $chg_wl = 1 ]; then
        echo pipa_chg > "${WL_DIR:-/sys/power}/wake_unlock" 2>/dev/null; chg_wl=0; log "charge hold: wake lock released at $c %"
    fi
    local t=$want; case $want in 1) t=0 ;; 0) t=1 ;; esac   # the chg_held value that this want gives
    [ "$t" = "$chg_held" ] && return
    # dl: the cap stays on between cap and stop (no window for the charge pump)
    case $want in
        0) [ $chg_held = 0 ] && chg_capon; chg_stopon; chg_held=1; log "charge hold: stop at $c % ($why)" ;;
        2) [ $chg_held = 1 ] && chg_stopoff; [ $chg_held = 0 ] && chg_capon
           chg_held=2; log "charge hold: cap at $c % ($why, charge current $CHG_BYPASS_UA uA)" ;;
        *) [ $chg_held = 1 ] && chg_stopoff; chg_uncap; chg_held=0; log "charge hold: charge again at $c % (${why:-no hold})" ;;
    esac
}

[ "${PEN_WATCH:-1}" = 1 ] && pen_lock 0   # left over from a reboot with the pen out

# b9 (BUGS 254): clear a stuck helper job (.run older than limit + 120 s) and reset its global to 0.
job_stale() {   # $1 = run file, $2 = limit in s, $3 = global key
    [ -e "$1" ] || return 0
    local a=; a=$(stat -c %Y "$1" 2>/dev/null) || return 0
    [ $(($(date +%s) - a)) -gt $(($2 + 120)) ] || return 0
    rm -f "$1"
    settings put global "$3" 0 </dev/null >/dev/null 2>&1
    log "$3: job ran past $2 s, reset (b9)"
}

# ------------------------------------------------------------------ main loop
# 1 s, also while the screen is off: "pen on" goes out at most ~1 s after screen-on (5 s before 3n). The check is
# one builtin read; in suspend the timer does not run, so the shorter sleep costs no wakeups.
armed=0; conn=; pub=; tick=0; resend=2; dk=; KB_DEVS=-
settings put global pipa_pen_fluid "${PEN_FLUID:-1}" </dev/null >/dev/null 2>&1
ctick=0
while true; do
    if [ "${CHARGE_HOLD:-1}" = 1 ]; then
        if [ $((ctick % 300)) = 299 ]; then chg_par=$((1 - chg_par)); : > "${CHG_REF}$chg_par" 2>/dev/null; fi
        # 9o: every pass while the charger is in (a few builtin reads), so a short 1 % wake-up near the limit is enough
        cin=; read -r cin 2>/dev/null < "$CHG_IN"
        if [ "$cin" = 1 ] || [ $((ctick % 5)) = 0 ]; then chg_hold; fi
    fi
    ctick=$((ctick + 1))
    if ! screen_on; then
        armed=0
        [ -n "$GAME_SC" ] && [ "$GAME_SC" != -1 ] && { game_scene -1; rm -f "$GAME_STAMP"; }
        nap 1
        continue
    fi
    # 6u (BUGS 111): pen input in the touch IC only while the pen is connected over BT (as HyperOS: the stylus
    # service enables pen mode on connect). Without it the panel scanned for a pen all the time and any active pen wrote.
    pen_settings_check
    if [ "${PEN_WAKE:-1}" = 1 ] && [ $armed = 0 ] && [ -x "$IOCTL" ] && { [ "${PEN_BT_ONLY:-1}" = 0 ] || [ "$conn" = 1 ]; }; then
        pen_wake && armed=1
    fi
    [ "${LID_SYNC:-1}" = 1 ] && lid_check
    [ "${ANIM_TIER:-1}" = 1 ] && anim_check
    [ "${LOG_QUIET:-1}" = 1 ] && log_check
    [ "${LIVE_BLUR_TILE:-1}" = 1 ] && blur_check
    if [ $KSU_RETRY = 1 ] && [ $((ctick % 60)) = 0 ]; then
        if ksu_manager; then KSU_RETRY=0; ksu_old_manager; elif [ $KSU_TRY -ge 30 ]; then KSU_RETRY=0; log "SukiSU manager: no more tries"; fi
    fi
    if [ $APPS_RETRY = 1 ] && [ $((ctick % 60)) = 30 ]; then
        if bundled_apps; then APPS_RETRY=0; elif [ $APPS_TRY -ge 30 ]; then APPS_RETRY=0; log "bundled apps: no more tries"; fi
        cts_assistant
    fi
    [ $((ctick % 300)) = 150 ] && [ ! -e "$STATE/cts_assistant_v2" ] && cts_assistant
    [ $((ctick % 10)) = 5 ] && [ -e "$STATE/gboard_pending" ] && { gboard_default || :; }
    game_check
    pen_near_check
    fx_check
    vol_side_check
    rec_rate_check
    [ "${DEXOPT_BUTTON:-1}" = 1 ] && dexopt_check
    [ "${LOGS_BUTTON:-1}" = 1 ] && logs_check
    [ "${LOGS_BUTTON:-1}" = 1 ] && batrep_check
    [ "${OTA_BUTTON:-1}" = 1 ] && ota_check
    [ "${SAU_BUTTON:-1}" = 1 ] && sau_check
    sota_ver_check
    if [ $((ctick % 30)) = 10 ]; then
        job_stale "$LOGS_RUN" "${LOGS_T:-300}" pipa_logs
        job_stale "$BATREP_RUN" "${LOGS_T:-300}" pipa_batrep
        job_stale "$SAU_RUN" 120 pipa_sau
        job_stale "$DEXOPT_RUN" "${DEXOPT_T:-3600}" pipa_dexopt
    fi
    if [ "${PEN_WATCH:-1}" = 1 ]; then
        if pen_connected; then c=1; else c=0; fi
        # 2r/2p: first "connected" goes out once, 40 s after start (IPeManager misses earlier ones); later changes go out at once.
        if [ "$c" != "$conn" ]; then
            if [ $c = 1 ]; then ipe_state 2; else ipe_state 0; fi
            if [ -z "$conn" ] && [ $c = 1 ]; then resend=0; else pen_present $c; resend=2; fi
            if [ "${PEN_BT_ONLY:-1}" = 1 ] && [ -x "$IOCTL" ]; then
                if [ $c = 1 ]; then armed=0   # pen on at the next tick
                else "$IOCTL" pen off >/dev/null 2>&1; armed=0; echo "$(date) pen off (not connected)" >> "$PEN_LOG"; log "pen input off (not connected over BT)"; fi
            fi
            conn=$c
        fi
        # The 40 s count from the service start (screen-on seconds), not from the connect: a pen that connects
        # later (first screen-on after boot) gets its message at once, not 40 s later as a "random" capsule.
        if [ $c = 1 ] && [ $resend = 0 ] && [ $tick -ge 40 ]; then pen_present 1; resend=2; fi
        if [ $c = 1 ]; then
            # 3u: two dock halls (hall3/hall4); "in" applies immediately, "out" waits 0.5 s to confirm.
            if pen_docked; then d=1; else d=0; fi
            if [ -n "$dk" ] && [ $dk = 1 ] && [ $d = 0 ]; then nap 0.5; pen_docked && d=1; fi
            if [ $d = 1 ]; then pen_lock 0; else pen_lock 1; fi
            soc=; read -r soc < "$PEN_SOC" 2>/dev/null
            p="1 $d $soc"
            [ -n "$dk" ] && [ "$d" != "$dk" ] && pen_fluid "$soc"
            dk=$d
        else
            p=0; pen_lock 0; dk=
        fi
        if [ "$p" != "$pub" ]; then settings put global pipa_pen_state "$p"; pub=$p; fi
    fi
    if [ $((tick % 3)) = 0 ]; then
        [ "${PEN_KEYS:-1}" = 1 ] && pen_keys_start
        # kb_link runs awk + readlink: only when the input device list changed
        [ "${PEN_WATCH:-1}" = 1 ] || DEVS=$(< /proc/bus/input/devices)
        if [ "${KB_EVENT_LINK:-1}" = 1 ] && [ $KB_FOLD_KERNEL = 0 ] && [ "$DEVS" != "$KB_DEVS" ]; then kb_link; KB_DEVS=$DEVS; fi
        [ "${KEYBOARD_GUARD:-1}" = 1 ] && [ -e "$KB_HALL" ] && kb_guard
    fi
    if [ $((tick % 15)) = 0 ]; then
        # 4 sget reads (`settings get` processes): only after a change of the system settings file
        if [ -e "$DISP_DONE" ] && { ! [ -e "$SYS_STAMP" ] || [ "$SYS_XML" -nt "$SYS_STAMP" ]; }; then : > "$SYS_STAMP"; remember_display; fi
        [ "${SYSTEM_UX:-1}" = 1 ] && [ -w "$UX_TASK" ] && system_ux
    fi
    tick=$((tick + 1))
    nap 1
done
