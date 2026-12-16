#!/system/bin/sh
# 8q (Pipa Helper > System > Collect logs): the pipa_port service runs this once per request (global pipa_logs = 1).
# Build info, logcat (all buffers), dmesg, the previous boot's kernel log (pstore, 9b), the port logs and the Wi-Fi
# failure snapshots (8p) go into
# /data/misc/pipa_logs/pipa-logs-<time>.tar.gz after redact.sed removed emails, MAC addresses, phone numbers, IMEIs,
# Wi-Fi names, account names and coordinates. The helper copies the file into Downloads (MediaStore) and offers to
# share it. Type pipa_logs_file: the helper (priv_app) may read only this (maintainer/sepolicy/rules_8q_system_ext.cil).
D=/data/misc/pipa_logs
SED=/system_ext/pipa_port/redact.sed
mkdir -p "$D"   # init creates it with the pipa_logs_file label at boot (pipa_port.rc + system_ext_file_contexts)
ts=$(date +%Y%m%d-%H%M%S)
# b9 (BUGS 254): own work dir per run (a manual run deleted the helper's run in the shared "work" dir). The dir name
# ends in the PID: dirs of runs that no longer run (stopped by the time limit in service.sh) go.
W=$D/work-$ts-$$
for o in "$D"/work*; do
    [ -d "$o" ] || continue
    p=${o##*-}
    case "$p" in ''|*[!0-9]*) rm -rf "$o"; continue ;; esac   # the old shared "work" dir
    [ -d "/proc/$p" ] || rm -rf "$o"
done
mkdir -p "$W" || exit 1
# wm passes stdout to system_server, which may write shell_data_file (/data/local/tmp) but not pipa_logs_file (BUGS 317).
WM_TMP=/data/local/tmp/pipa_logs_wm-$$
wm size </dev/null > "$WM_TMP" 2>&1
wm density </dev/null >> "$WM_TMP" 2>&1
{
    echo "== pipa logs $ts"
    echo "pipa.build=$(cat /system_ext/pipa_port/build 2>/dev/null)"
    for p in ro.pipa.port.release ro.build.display.id ro.pipa.port.layer ro.product.model ro.boot.slot_suffix ro.boot.verifiedbootstate \
             ro.build.version.release ro.build.version.security_patch persist.sys.locale persist.log.tag; do
        echo "$p=$(getprop $p)"
    done
    echo "kernel: $(uname -r) $(uname -v)"
    echo "uptime: $(cat /proc/uptime)"
    # BUGS 184/304 (2026-12-11): screen size and density (High/Low, forced values) for display reports
    echo "== display"; cat "$WM_TMP" 2>/dev/null
    echo "== memory"; head -n 5 /proc/meminfo
    echo "== storage /data (free / total, MB)"; stat -f -c "%a %b %S" /data 2>&1 | while read -r a b s; do m=$((1048576 / s)); echo "$((a / m)) / $((b / m))"; done   # mksh: 32-bit maths, divide first
} > "$W/info.txt" 2>&1
rm -f "$WM_TMP"
# b9 (BUGS 254): the newest 150000 lines only. The 16 MB main buffer (a7) is logd's compressed size: a log spam app
# gave 100+ MB of text, and the redact sed over all of it ran for more than 15 min.
logcat -d -b all -v threadtime -t "${LOG_LINES:-150000}" </dev/null > "$W/logcat.txt" 2>&1
# BUGS 309 (2026-12-11): a tester bundle had an empty logcat.txt. Try again with the usual buffers and note the result.
if [ ! -s "$W/logcat.txt" ]; then
    logcat -d -b main,system,crash,events -v threadtime -t "${LOG_LINES:-150000}" </dev/null > "$W/logcat.txt" 2>&1
    echo "logcat: -b all gave nothing; retry main,system,crash,events: exit $?, $(wc -l < "$W/logcat.txt") lines" >> "$W/info.txt"
fi
dmesg > "$W/dmesg.txt" 2>&1
cp /data/local/tmp/pipa_port.log "$W/pipa_port.log" 2>/dev/null
tail -n 3000 /data/local/tmp/facehal.log > "$W/facehal.log" 2>/dev/null
for f in /data/misc/pipa_port/b1-*.txt; do [ -f "$f" ] && cp "$f" "$W/"; done
# 9b (BUGS 183): previous boot kernel log, copied from pstore by init at post-fs-data (pipa_port.rc)
for f in "$D"/pstore-*.txt; do [ -f "$f" ] && cp "$f" "$W/"; done
# 9m (BUGS 198): the persistent error log (service.sh): errors of the last hours, also from before a restart
for f in "$D"/err.log*; do [ -f "$f" ] && cp "$f" "$W/"; done
# BUGS 306 (2026-12-11): one sed per file at the same time (8 cores): the redaction of the 20+ MB logcat was the slow
# part, and it no longer waits for the err logs one after another.
for f in "$W"/*; do sed -E -i -f "$SED" "$f" & done
wait
out=pipa-logs-$ts.tar.gz
tar -czf "$D/$out" -C "$W" . 2>/dev/null
# 9m: keep the bundle under 10 MB (share and upload limits): if larger, keep the newest 60000 logcat lines
if [ "$(stat -c %s "$D/$out" 2>/dev/null || echo 0)" -gt 10485760 ]; then
    tail -n 60000 "$W/logcat.txt" > "$W/logcat.tmp" && mv -f "$W/logcat.tmp" "$W/logcat.txt"
    tar -czf "$D/$out" -C "$W" . 2>/dev/null
fi
rm -rf "$W"
chmod 0644 "$D/$out"
ls -t "$D"/pipa-logs-*.tar.gz 2>/dev/null | tail -n +3 | while read -r o; do rm -f "$o"; done
[ -s "$D/$out" ] && echo "$out"
