#!/system/bin/sh
# BUGS 317 (Pipa Helper > System > Battery report): pipa_port runs this when Finish is tapped (global pipa_batrep = 3).
# Collects batterystats, battery, CPU/GPU states, suspend stats, display/performance settings, top wakelocks, and the
# standard redacted logs into /data/misc/pipa_logs/pipa-battery-<time>.tar.gz (pipa_logs_file label: helper copies it
# into Downloads and opens the share sheet). Note: dumpsys from pipa_port must write to a file, never a pipe.
D=/data/misc/pipa_logs
SED=/system_ext/pipa_port/redact.sed
mkdir -p "$D"
ts=$(date +%Y%m%d-%H%M%S)
W=$D/batwork-$ts-$$
for o in "$D"/batwork*; do
    [ -d "$o" ] || continue
    p=${o##*-}
    case "$p" in ''|*[!0-9]*) rm -rf "$o"; continue ;; esac
    [ -d "/proc/$p" ] || rm -rf "$o"
done
mkdir -p "$W" || exit 1
# Binder tools (settings, dumpsys, wm) hand stdout to system_server, which may write shell_data_file (/data/local/tmp)
# but not pipa_logs_file ($W) (BUGS 317).
TMP=/data/local/tmp/pipa_batrep-$$
for o in /data/local/tmp/pipa_batrep-*; do
    [ -d "$o" ] || continue
    p=${o##*-}
    case "$p" in ''|*[!0-9]*) rm -rf "$o"; continue ;; esac
    [ -d "/proc/$p" ] || rm -rf "$o"
done
mkdir -p "$TMP" || exit 1
trap 'rm -rf "$TMP"' EXIT

# Read Android settings via settings get -> shell_data_file (Android 12+ settings_*.xml is binary ABX; BUGS 317).
sget() {
    : > "$TMP/sget"
    settings get "$1" "$2" </dev/null >"$TMP/sget" 2>/dev/null || return 1
    local v=
    read -r v < "$TMP/sget"
    [ "$v" = "null" ] && v=
    printf '%s' "$v"
}

now_s=$(date +%s)
end_pct=$(cat /sys/class/power_supply/battery/capacity 2>/dev/null)
[ -n "$end_pct" ] || end_pct=0
start_raw=$(sget global pipa_batrep_start)
start_s=0; start_pct=""
case "$start_raw" in
    *[0-9]'|'*[0-9]*) start_s=${start_raw%%'|'*}; start_pct=${start_raw#*'|'} ;;
esac
dur_min=0; rate_t=0; rate_str="n/a"
if [ -n "$start_pct" ] && [ "$start_s" -gt 0 ] && [ "$now_s" -gt "$start_s" ]; then
    dur_s=$((now_s - start_s))
    dur_min=$((dur_s / 60))
    drop=$((start_pct - end_pct))
    if [ "$dur_s" -ge 60 ] && [ "$drop" -ge 0 ]; then
        # tenths of %/h using integer maths (mksh 32-bit safe)
        rate_t=$((drop * 36000 / dur_s))
        rate_str="$((rate_t / 10)).$((rate_t % 10)) %/h"
    fi
fi

# Collect dumpsys and wm via shell_data_file ($TMP) first (never pipe dumpsys or redirect binder stdout to pipa_logs_file)
dumpsys battery </dev/null > "$TMP/battery.txt" 2>&1
dumpsys batterystats </dev/null > "$TMP/batterystats.txt" 2>&1
cp "$TMP/battery.txt" "$W/battery.txt" 2>/dev/null
cp "$TMP/batterystats.txt" "$W/batterystats.txt" 2>/dev/null
wm size </dev/null > "$TMP/wm.txt" 2>&1
wm density </dev/null >> "$TMP/wm.txt" 2>&1

{
    echo "== pipa battery report $ts"
    echo "pipa.build=$(cat /system_ext/pipa_port/build 2>/dev/null)"
    for p in ro.pipa.port.release ro.build.display.id ro.pipa.port.layer ro.product.model ro.boot.slot_suffix \
             ro.build.version.release ro.build.version.security_patch persist.log.tag \
             sys.oplus.high.performance sys.pipa.game_perf; do
        echo "$p=$(getprop $p)"
    done
    echo "kernel: $(uname -r) $(uname -v)"
    echo "uptime: $(cat /proc/uptime)"
    echo "== session"
    echo "start_pct=${start_pct:-unknown} end_pct=$end_pct duration_min=$dur_min drain_rate=$rate_str"
    echo "== settings"
    for kv in "system:screen_brightness" "system:screen_brightness_mode" \
              "secure:oplus_customize_screen_refresh_rate" "secure:oplus_customize_screen_resolution_adjust" \
              "system:high_performance_mode_on" "secure:gt_mode_state_setting" "global:disable_window_blurs"; do
        ns=${kv%%:*}; k=${kv#*:}
        echo "$ns.$k=$(sget "$ns" "$k")"
    done
    cat "$TMP/wm.txt" 2>/dev/null
    echo "== battery sysfs"
    B=/sys/class/power_supply/battery
    for n in capacity charge_full charge_full_design current_now voltage_now temp cycle_count status \
             battery_input_suspend night_charging; do
        [ -r "$B/$n" ] && echo "$n=$(cat "$B/$n" 2>/dev/null)"
    done
    echo "== suspend"
    for n in success fail last_failed_dev; do
        [ -r "/sys/power/suspend_stats/$n" ] && echo "$n=$(cat "/sys/power/suspend_stats/$n" 2>/dev/null)"
    done
    echo "== cpu policy"
    for c in 0 4 7; do
        d=/sys/devices/system/cpu/cpufreq/policy$c
        [ -d "$d" ] && echo "policy$c min=$(cat "$d/scaling_min_freq" 2>/dev/null) max=$(cat "$d/scaling_max_freq" 2>/dev/null) gov=$(cat "$d/scaling_governor" 2>/dev/null)"
    done
    for c in 0 4 7; do
        echo "== cpu$c time_in_state"
        cat "/sys/devices/system/cpu/cpu$c/cpufreq/stats/time_in_state" 2>/dev/null
    done
    echo "== gpu trans_stat"
    if [ -r /sys/class/kgsl/kgsl-3d0/devfreq/trans_stat ]; then
        cat /sys/class/kgsl/kgsl-3d0/devfreq/trans_stat 2>/dev/null
    else
        for g in /sys/class/devfreq/*kgsl*/trans_stat; do
            [ -r "$g" ] && { cat "$g" 2>/dev/null; break; }
        done
    fi
    echo "== top kernel wakelocks"
    grep -A 15 "All kernel wake locks:" "$W/batterystats.txt" 2>/dev/null | head -n 16
    echo "== top partial wakelocks"
    grep -A 15 "All partial wake locks:" "$W/batterystats.txt" 2>/dev/null | head -n 16
    echo "== estimated power use"
    grep -A 25 "Estimated power use (mAh):" "$W/batterystats.txt" 2>/dev/null | head -n 26
} > "$W/battery_report.txt" 2>&1

# Include standard logs (same as collect_logs.sh, bounded to keep bundle <= 10 MB)
logcat -d -b all -v threadtime -t "${LOG_LINES:-80000}" </dev/null > "$W/logcat.txt" 2>&1
if [ ! -s "$W/logcat.txt" ]; then
    logcat -d -b main,system,crash,events -v threadtime -t "${LOG_LINES:-80000}" </dev/null > "$W/logcat.txt" 2>&1
fi
dmesg > "$W/dmesg.txt" 2>&1
cp /data/local/tmp/pipa_port.log "$W/pipa_port.log" 2>/dev/null
for f in "$D"/err.log*; do [ -f "$f" ] && cp "$f" "$W/"; done

for f in "$W"/*; do sed -E -i -f "$SED" "$f" & done
wait
out=pipa-battery-$ts.tar.gz
tar -czf "$D/$out" -C "$W" . 2>/dev/null
if [ "$(stat -c %s "$D/$out" 2>/dev/null || echo 0)" -gt 10485760 ]; then
    tail -n 30000 "$W/logcat.txt" > "$W/logcat.tmp" && mv -f "$W/logcat.tmp" "$W/logcat.txt"
    tar -czf "$D/$out" -C "$W" . 2>/dev/null
fi
rm -rf "$W"
chmod 0644 "$D/$out"
ls -t "$D"/pipa-battery-*.tar.gz 2>/dev/null | tail -n +3 | while read -r o; do rm -f "$o"; done
if [ -s "$D/$out" ]; then
    settings put global pipa_batrep_last "${start_pct:-$end_pct}|$end_pct|$dur_min|$rate_t|$out" </dev/null >/dev/null 2>&1
    echo "$out"
fi
