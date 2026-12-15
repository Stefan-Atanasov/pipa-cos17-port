#!/bin/bash
# Host test of pipa_port service.sh chg_hold (charging limit + bypass) with fake sysfs files. Run by maintainer/lint.sh.
# 1 fixed walk (limit 85): the expected state at each level. 2 property test: 400 random steps (level, plug, limit,
# bypass), invariants after each step:
#   held != 0 -> restrict_chg 1 (the FCC cap stays on: BUGS 320, no window for the charge pump)
#   battery_input_suspend 1 <-> held 1, and then night_charging 1 (else the kernel clears the suspend)
#   unplugged -> no hold, restrict_cur back to the start value
#   level > limit (plugged) -> stop; battery_charging_enabled is never written
set -u
SRC=$(cd "$(dirname "$0")/../.." && pwd)/port-rom/pipa_port/service.sh
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
B=$D/sys/class/power_supply/battery; U=$D/sys/class/power_supply/usb; Q=$D/sys/class/qcom-battery
mkdir -p "$B" "$U" "$Q" "$D/state" "$D/wl"
a=$(grep -n '^CHG_IS=' "$SRC" | cut -d: -f1); b=$(grep -n '^chg_hold() {' "$SRC" | cut -d: -f1)
[ -n "$a" ] && [ -n "$b" ] || { echo "chg_hold_test: chg_hold block not found in service.sh"; exit 1; }
e=$(awk -v s="$b" 'NR>s && /^}/ {print NR; exit}' "$SRC")
{ echo "STATE=$D/state; WL_DIR=$D/wl; log(){ :; }"; sed -n "${a},${e}p" "$SRC" | sed "s#/sys/#$D/sys/#g"; } > "$D/h.sh"
echo 0 > "$B/battery_input_suspend"; echo 0 > "$B/night_charging"; echo 1 > "$B/battery_charging_enabled"
echo 1 > "$U/present"; echo 0 > "$Q/restrict_chg"; echo 3000000 > "$Q/restrict_cur"
: > "$D/state/chg_cfg5"; : > "$D/state/chg_cfg25"; echo "2++1+85" > "$D/state/chg_cfg14"
# shellcheck disable=SC1091
. "$D/h.sh" 2>/dev/null
r() { local v; read -r v < "$1"; echo "$v"; }
fail=0; err() { echo "chg_hold_test: $*"; fail=1; }

# 1 fixed walk, limit 85: level -> expected held (0 charge, 1 stop, 2 cap)
set -- 80:0 84:0 85:2 86:1 87:1 86:1 85:2 83:2 82:0 87:1 85:2
for p; do
    echo "${p%:*}" > "$B/capacity"; chg_hold 2>/dev/null
    [ "$chg_held" = "${p#*:}" ] || err "walk: level ${p%:*} held $chg_held, want ${p#*:}"
done

# 2 property test
RANDOM=320
for i in $(seq 400); do
    c=$((RANDOM % 101)); echo $c > "$B/capacity"
    [ $((RANDOM % 10)) = 0 ] && echo $((RANDOM % 2)) > "$U/present"
    [ $((RANDOM % 25)) = 0 ] && echo "2++$((RANDOM % 2))+$((75 + RANDOM % 21))" > "$D/state/chg_cfg14"
    [ $((RANDOM % 30)) = 0 ] && { echo "1+switch=$((RANDOM % 2))" > "$D/state/chg_cfg25"; touch "$D/state/chg_cfg25"; }
    chg_hold 2>/dev/null
    rc=$(r "$Q/restrict_chg"); ri=$(r "$Q/restrict_cur"); is=$(r "$B/battery_input_suspend"); nc=$(r "$B/night_charging")
    pl=$(r "$U/present"); cfg=$(r "$D/state/chg_cfg14")
    s="step $i level $c plug $pl cfg $cfg held $chg_held rc $rc is $is nc $nc"
    [ "$chg_held" != 0 ] && [ "$rc" != 1 ] && err "$s: hold without the FCC cap"
    [ "$is" = 1 ] && [ "$chg_held" != 1 ] && err "$s: suspend outside a stop"
    [ "$chg_held" = 1 ] && { [ "$is" != 1 ] || [ "$nc" != 1 ]; } && err "$s: stop without suspend + night_charging"
    [ "$pl" = 0 ] && { [ "$chg_held" != 0 ] || [ "$rc" != 0 ] || [ "$ri" != 3000000 ]; } && err "$s: unplugged but held"
    case $cfg in 2++1+*) lim=${cfg##*+}; [ "$pl" = 1 ] && [ $c -gt $lim ] && [ "$chg_held" != 1 ] && err "$s: above the limit, no stop" ;; esac
    [ "$(r "$B/battery_charging_enabled")" = 1 ] || err "$s: battery_charging_enabled written"
    [ $fail = 1 ] && break
done
[ $fail = 0 ] && echo "chg_hold_test: OK (walk + 400 random steps)"
exit $fail
