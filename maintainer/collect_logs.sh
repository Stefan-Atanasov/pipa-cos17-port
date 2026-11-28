#!/bin/bash
# Collect everything an error review needs from the running tablet (root): logcat all buffers, dmesg, err.log,
# pipa_port.log, tombstones/ANR list, dropbox titles, SELinux denials without shell. Hand the folder to a Sonnet
# subagent for the first pass (BUGS-TODO / KNOWN-ISSUES / device_check.sh list the known noise).
#   bash maintainer/collect_logs.sh <outdir>
O=$1; mkdir -p "$O"
adb -s "${SERIAL:-83836a90}" shell 'cat /system_ext/pipa_port/build; getprop ro.boot.slot_suffix; uptime' > "$O/info.txt"
adb -s "${SERIAL:-83836a90}" logcat -d -b all -v threadtime > "$O/logcat-all.txt"
adb -s "${SERIAL:-83836a90}" logcat -d -b crash > "$O/crash.txt"
adb -s "${SERIAL:-83836a90}" shell 'su -c dmesg' > "$O/dmesg.txt"
adb -s "${SERIAL:-83836a90}" shell 'su -c "cat /data/local/tmp/pipa_port.log"' > "$O/pipa_port.log"
adb -s "${SERIAL:-83836a90}" shell 'su -c "cat /data/misc/pipa_logs/err.log"' > "$O/err.log" 2>/dev/null
adb -s "${SERIAL:-83836a90}" shell 'su -c "ls -l /data/tombstones /data/anr"' > "$O/tombstones.txt"
adb -s "${SERIAL:-83836a90}" shell 'dumpsys dropbox --print 2>/dev/null | grep -E "^20[0-9]{2}-" | tail -80' > "$O/dropbox.txt"
grep "avc:.*denied" "$O/logcat-all.txt" "$O/dmesg.txt" | grep -v "scontext=u:r:shell" > "$O/avc.txt"
wc -l "$O"/* | tail -12
