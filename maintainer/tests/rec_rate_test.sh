#!/bin/bash
# Host test of pipa_port service.sh rec_rate_check (BUGS 305, step dq): maps global pipa_rec_120 (0/unset=60 Hz,
# 1=120 Hz) to system multi_device_reduce_refresh_rate without disturbing other entries or writing when unchanged.
set -u
SRC=$(cd "$(dirname "$0")/../.." && pwd)/port-rom/pipa_port/service.sh
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
mkdir -p "$D/state"
a=$(grep -n '^REC_STAMP=' "$SRC" | cut -d: -f1)
b=$(grep -n '^rec_rate_check() {' "$SRC" | cut -d: -f1)
[ -n "$a" ] && [ -n "$b" ] || { echo "rec_rate_test: rec_rate_check block not found in service.sh"; exit 1; }
e=$(awk -v s="$b" 'NR>s && /^}/ {print NR; exit}' "$SRC")

GLOBAL_XML="$D/settings_global.xml"
: > "$GLOBAL_XML"
PUT_COUNT=0
LAST_PUT=""
REC_VAL="null"
CUR_SYS="wifi:,2,virtual:com.coloros.sharescreen,2,virtual:com.oplus.screenrecorder,3"

sget() {
    if [ "$1" = global ] && [ "$2" = pipa_rec_120 ]; then echo "$REC_VAL"; return 0; fi
    if [ "$1" = system ] && [ "$2" = multi_device_reduce_refresh_rate ]; then echo "$CUR_SYS"; return 0; fi
    return 1
}
settings() {
    if [ "$1" = put ] && [ "$2" = system ] && [ "$3" = multi_device_reduce_refresh_rate ]; then
        PUT_COUNT=$((PUT_COUNT + 1))
        LAST_PUT="$4"
        CUR_SYS="$4"
    fi
}
log() { :; }

sed -n "${a},${e}p" "$SRC" | sed "s#/data/misc/pipa_port#$D/state#g" > "$D/rr.sh"
# shellcheck disable=SC1091
. "$D/rr.sh"

fail=0; err() { echo "rec_rate_test: $*"; fail=1; }

# 1 Dirty OTA boot: pipa_rec_120=null, existing system string has 3 -> migrates to 2
rec_rate_check
want="wifi:,2,virtual:com.coloros.sharescreen,2,virtual:com.oplus.screenrecorder,2"
[ "$PUT_COUNT" = 1 ] && [ "$LAST_PUT" = "$want" ] || err "boot migrate: count=$PUT_COUNT got='$LAST_PUT'"

# 2 Unrelated global XML write while already at 2 -> no-op
touch -d "+2 seconds" "$GLOBAL_XML"
rec_rate_check
[ "$PUT_COUNT" = 1 ] || err "already 2 no-op: count=$PUT_COUNT, want 1"

# 3 User picks 120 Hz (pipa_rec_120=1) -> switches 2 -> 3
REC_VAL="1"
touch -d "+4 seconds" "$GLOBAL_XML"
rec_rate_check
want="wifi:,2,virtual:com.coloros.sharescreen,2,virtual:com.oplus.screenrecorder,3"
[ "$PUT_COUNT" = 2 ] && [ "$LAST_PUT" = "$want" ] || err "toggle 120: count=$PUT_COUNT got='$LAST_PUT'"

# 4 Entry in the middle of the string + toggle back to 0 (60 Hz) -> preserves suffix
CUR_SYS="wifi:,2,virtual:com.oplus.screenrecorder,3,virtual:com.coloros.sharescreen,2"
REC_VAL="0"
touch -d "+6 seconds" "$GLOBAL_XML"
rec_rate_check
want="wifi:,2,virtual:com.oplus.screenrecorder,2,virtual:com.coloros.sharescreen,2"
[ "$PUT_COUNT" = 3 ] && [ "$LAST_PUT" = "$want" ] || err "mid-string 60: count=$PUT_COUNT got='$LAST_PUT'"

# 5 Missing/null system setting -> writes full default string
CUR_SYS="null"
REC_VAL="1"
touch -d "+8 seconds" "$GLOBAL_XML"
rec_rate_check
want="wifi:,2,virtual:com.coloros.sharescreen,2,virtual:com.oplus.screenrecorder,3"
[ "$PUT_COUNT" = 4 ] && [ "$LAST_PUT" = "$want" ] || err "null sys setting: count=$PUT_COUNT got='$LAST_PUT'"

# 6 Existing system string without screenrecorder entry -> appends cleanly
CUR_SYS="wifi:,2,virtual:com.coloros.sharescreen,2"
REC_VAL="0"
touch -d "+10 seconds" "$GLOBAL_XML"
rec_rate_check
want="wifi:,2,virtual:com.coloros.sharescreen,2,virtual:com.oplus.screenrecorder,2"
[ "$PUT_COUNT" = 5 ] && [ "$LAST_PUT" = "$want" ] || err "append entry: count=$PUT_COUNT got='$LAST_PUT'"

[ $fail = 0 ] && echo "rec_rate_test: OK"
exit $fail
