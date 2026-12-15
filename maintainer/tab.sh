#!/bin/bash
# Tablet helpers over USB adb (saves re-writing the same adb lines each session).
#   bash maintainer/tab.sh unlock            wake + swipe + PIN (from ~/.config/pipa/tablet-pin, sent via stdin, never echoed)
#   bash maintainer/tab.sh off | on | home
#   bash maintainer/tab.sh cycle [N] [S]     N screen off/on cycles, S s off (default 3, 4)
#   bash maintainer/tab.sh dmesg [REGEX]     root dmesg, filtered (default: touch/display lines)
#   bash maintainer/tab.sh refresh           current SurfaceFlinger mode (vsync rate)
#   bash maintainer/tab.sh idle [PKG]        open PKG (default Settings), scroll, panel Hz for 4 s + OTI request
#                                            (screen must be ON and unlocked: an off screen keeps its last mode)
#   bash maintainer/tab.sh shot FILE.png     screenshot
#   bash maintainer/tab.sh boot              wait for sys.boot_completed
#   bash maintainer/tab.sh ready             wake, dismiss keyguard (no PIN set), cancel the "Use USB for" dialog,
#                                            screen stays on (stayon usb; "tab.sh done" resets it)
#   bash maintainer/tab.sh land | port | auto  lock landscape / portrait (UI tests: landscape first), auto = sensor again
#   bash maintainer/tab.sh tap TEXT          tap the first UI element whose text or content-desc contains TEXT
#   bash maintainer/tab.sh texts [REGEX]     visible texts / content-desc of the screen (uiautomator)
#   bash maintainer/tab.sh notif PKG [ID]    title + text of PKG's notifications (optionally one id)
#   bash maintainer/tab.sh crash             tombstones, ANRs, crash buffer, pipa_port denials since boot
#   bash maintainer/tab.sh done              screen timeout back to normal (stayon false), rotation auto
# SERIAL=<serial> overrides the USB serial.
S=${SERIAL:-83836a90}
a() { adb -s "$S" "$@"; }
unlock() {
	a shell input keyevent 224; sleep 1
	a shell input swipe 1200 1700 1200 500 200; sleep 1
	echo "input text $(cat ~/.config/pipa/tablet-pin); input keyevent 66" | a shell >/dev/null; sleep 2
}
dump() { a shell "uiautomator dump /data/local/tmp/ui.xml >/dev/null 2>&1"; a shell cat /data/local/tmp/ui.xml; }
tap_text() {   # $1 = substring of text or content-desc
	set -- $(dump | grep -oE "(text|content-desc)=\"[^\"]*$1[^\"]*\"[^>]*bounds=\"\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]\"" | head -1 \
		| grep -oE "\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]" | grep -oE "[0-9]+" | tr "\n" " ")
	[ -n "${1:-}" ] || return 1
	a shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 ))
}
case "$1" in
ready) a shell "svc power stayon usb; input keyevent 224"; sleep 1; a shell wm dismiss-keyguard; sleep 1
	dump | grep -q "Use USB for" && { tap_text Cancel; sleep 1; echo "USB dialog cancelled"; }
	a shell "dumpsys window | grep -m1 mCurrentFocus" ;;
land) a shell "settings put system accelerometer_rotation 0; settings put system user_rotation 1" ;;
port) a shell "settings put system accelerometer_rotation 0; settings put system user_rotation 0" ;;
auto) a shell "settings put system accelerometer_rotation 1" ;;
tap) tap_text "${2:?text}" || { echo "no element with '$2'"; exit 1; } ;;
texts) dump | grep -oE "(text|content-desc)=\"[^\"]{2,200}\"" | sed -E 's/^(text|content-desc)="//; s/"$//' | grep -E "${2:-.}" ;;
notif) a shell "dumpsys notification --noredact" | awk -v p="pkg=${2:?pkg} " -v i="${3:+id=$3 }" \
	'/NotificationRecord\(/{on=index($0,p)&&(i==""||index($0,i))} on&&/android\.(title|text)=/{sub(/^ +/,"");print}' ;;
crash) a shell "uptime -s 2>/dev/null | sed 's/^/booted: /'; su -c 'ls -l /data/tombstones /data/anr' | grep -vE '\\.pb\$|^total'" 
	a shell "logcat -d -b crash" | grep -E "Process: " | sort | uniq -c
	echo "pipa_port denials: $(a shell logcat -d | grep -c 'avc:.*denied.*scontext=u:r:pipa_port')" ;;
done) a shell "svc power stayon false; settings put system accelerometer_rotation 1" ;;
unlock) unlock ;;
off) a shell input keyevent 26 ;;
on) a shell input keyevent 224 ;;
home) a shell input keyevent 3 ;;
cycle) for _ in $(seq 1 "${2:-3}"); do a shell input keyevent 26; sleep "${3:-4}"; a shell input keyevent 224; sleep 3; done ;;
dmesg) a shell 'su -c dmesg' | grep -a -E "${2:-NVT-ts|r2[0-9]:|PANEL_DEAD|vregs|power_mode}" ;;
idle) a shell am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p "${2:-com.android.settings}" >/dev/null 2>&1; sleep 2
	a shell input swipe 1400 1500 1400 600 300; for t in 0.3 1 1 1 1; do sleep $t; printf '%s ' "$("$0" refresh)"; done; echo
	a shell 'dumpsys SurfaceFlinger --oplus 2>/dev/null' | grep -a -E 'darkModeIsOff|BestRequest|DarkModeEnable' | grep -o -E 'darkModeIsOff [01]|DarkModeEnable: [a-z]+|fps=[0-9]+' | tr '\n' ' '; echo ;;
refresh) a shell "dumpsys SurfaceFlinger 2>/dev/null | grep -a -m1 activeMode" | grep -o "vsyncRate=[0-9.]* Hz" ;;
shot) a exec-out screencap -p > "${2:?file}" ;;
boot) a wait-for-device; until [ "$(a shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do sleep 2; done ;;
*) sed -n 2,20p "$0"; exit 1 ;;
esac
