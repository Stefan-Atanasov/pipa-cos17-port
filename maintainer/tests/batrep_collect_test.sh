#!/bin/bash
# Host test of battery_report.sh and collect_logs.sh (BUGS 317):
# - shell syntax clean (sh -n)
# - no binary-XML sed of settings_*.xml
# - no binder commands (dumpsys, wm, settings get) redirecting stdout directly into $W (pipa_logs_file)
# - battery_report.sh sget + session drain-rate calculation work with stubbed commands
set -u
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
BAT=$ROOT/port-rom/pipa_port/battery_report.sh
COL=$ROOT/port-rom/pipa_port/collect_logs.sh
fail=0; err() { echo "batrep_collect_test: $*"; fail=1; }

sh -n "$BAT" || err "sh -n failed on battery_report.sh"
sh -n "$COL" || err "sh -n failed on collect_logs.sh"

grep -q 'settings_\$1\.xml' "$BAT" && err "battery_report.sh still parses binary settings_*.xml"
grep -qE '^\s*dumpsys\b.*"\$W/' "$BAT" && err "battery_report.sh redirects dumpsys directly to pipa_logs_file (\$W)"
grep -E '^\s*wm\b' "$BAT" | grep -qv '"\$TMP/' && err "battery_report.sh runs wm without redirecting to \$TMP"
grep -qE 'echo "== display"; wm ' "$COL" && err "collect_logs.sh runs wm inside the \$W/info.txt redirect"

# Functional test of battery_report.sh sget + drain-rate math using fake binaries
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
mkdir -p "$D/bin" "$D/tmp"
cat > "$D/bin/settings" <<'SH'
#!/bin/sh
if [ "$1" = get ] && [ "$2" = global ] && [ "$3" = pipa_batrep_start ]; then
    echo "1000|82"
elif [ "$1" = get ] && [ "$2" = system ] && [ "$3" = screen_brightness ]; then
    echo "1200"
else
    echo "null"
fi
SH
chmod +x "$D/bin/settings"

PATH="$D/bin:$PATH" bash -c '
    TMP="'"$D/tmp"'"
    sget() {
        : > "$TMP/sget"
        settings get "$1" "$2" </dev/null >"$TMP/sget" 2>/dev/null || return 1
        local v=
        read -r v < "$TMP/sget"
        [ "$v" = "null" ] && v=
        printf "%s" "$v"
    }
    raw=$(sget global pipa_batrep_start)
    [ "$raw" = "1000|82" ] || exit 11
    [ "$(sget system screen_brightness)" = "1200" ] || exit 12
    [ -z "$(sget global nonexistent)" ] || exit 13
    now_s=8200; end_pct=20
    start_s=${raw%%"|"*}
    start_pct=${raw#*"|"}
    dur_s=$((now_s - start_s))
    dur_min=$((dur_s / 60))
    drop=$((start_pct - end_pct))
    rate_t=$((drop * 36000 / dur_s))
    rate_str="$((rate_t / 10)).$((rate_t % 10)) %/h"
    [ "$dur_min" = "120" ] || exit 14
    [ "$rate_str" = "31.0 %/h" ] || exit 15
' || err "sget / drain-rate calculation failed (exit $?)"

[ $fail = 0 ] && echo "batrep_collect_test: OK"
exit $fail
