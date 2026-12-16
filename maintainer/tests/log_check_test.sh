#!/bin/bash
# Host test of pipa_port service.sh log_check (BUGS 184): sets persist.log.tag on boot and on real pipa_verbose_logs
# changes, and does not fight an external writer (LSPosed lspd) on unrelated settings_global.xml updates.
set -u
SRC=$(cd "$(dirname "$0")/../.." && pwd)/port-rom/pipa_port/service.sh
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
mkdir -p "$D/state"
a=$(grep -n '^LOG_STAMP=' "$SRC" | cut -d: -f1)
b=$(grep -n '^log_check() {' "$SRC" | cut -d: -f1)
[ -n "$a" ] && [ -n "$b" ] || { echo "log_check_test: log_check block not found in service.sh"; exit 1; }
e=$(awk -v s="$b" 'NR>s && /^}/ {print NR; exit}' "$SRC")

GLOBAL_XML="$D/settings_global.xml"
: > "$GLOBAL_XML"
SET_COUNT=0
LAST_SET="__none__"
CUR_PROP=""
SETTING_VAL="null"

sget() { echo "$SETTING_VAL"; return 0; }
getprop() { echo "$CUR_PROP"; }
setprop() { SET_COUNT=$((SET_COUNT + 1)); LAST_SET="$2"; CUR_PROP="$2"; }
log() { :; }

sed -n "${a},${e}p" "$SRC" | sed "s#/data/misc/pipa_port#$D/state#g" > "$D/lc.sh"
# shellcheck disable=SC1091
. "$D/lc.sh"

fail=0; err() { echo "log_check_test: $*"; fail=1; }

# 1 Boot: pipa_verbose_logs=null, persist.log.tag="" -> sets I once
log_check
[ "$SET_COUNT" = 1 ] && [ "$LAST_SET" = "I" ] || err "boot: count=$SET_COUNT last=$LAST_SET, want 1/I"

# 2 External tool (lspd) reverts persist.log.tag="" and settings_global.xml gets a newer mtime -> must NOT re-set
CUR_PROP=""
touch -d "+2 seconds" "$GLOBAL_XML"
log_check
[ "$SET_COUNT" = 1 ] || err "unrelated xml write after lspd revert: count=$SET_COUNT, want 1"

# 3 User toggles pipa_verbose_logs=1 -> clears persist.log.tag (already "" here, so no extra setprop, but state updates)
CUR_PROP="I"
SETTING_VAL="1"
touch -d "+4 seconds" "$GLOBAL_XML"
log_check
[ "$SET_COUNT" = 2 ] && [ "$LAST_SET" = "" ] || err "toggle to verbose: count=$SET_COUNT last='$LAST_SET', want 2/''"

# 4 User toggles pipa_verbose_logs=0 -> sets I again
SETTING_VAL="0"
touch -d "+6 seconds" "$GLOBAL_XML"
log_check
[ "$SET_COUNT" = 3 ] && [ "$LAST_SET" = "I" ] || err "toggle back to quiet: count=$SET_COUNT last='$LAST_SET', want 3/I"

# 5 Another unrelated xml write after lspd revert -> still must NOT re-set
CUR_PROP=""
touch -d "+8 seconds" "$GLOBAL_XML"
log_check
[ "$SET_COUNT" = 3 ] || err "second lspd revert: count=$SET_COUNT, want 3"

[ $fail = 0 ] && echo "log_check_test: OK"
exit $fail
