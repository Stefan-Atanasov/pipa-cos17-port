#!/bin/bash
# rapid_run.sh LABEL [R=3]: unlock first (tab.sh unlock), landscape, home page 1. "Smoothness review" test (rapid.sh):
# 6 apps opened and closed back to back with overlapping animations, R rounds traced after 1 warm-up round.
# OS=/CS=: seconds after open/close (default 0.6/0.5). Prints SF janky frames per OPEN / CLOSE window (open_close_ana.py).
set -eu
CFG=${CFG:-open_close.cfg}
L=${1:?label}; R=${2:-3}
A="adb -s ${SERIAL:-83836a90}"; HERE=$(cd "$(dirname "$0")" && pwd); PW=$(cd "$HERE/../../.." && pwd)/port-work
$A push -q "$HERE/rapid.sh" "$HERE/$CFG" /data/local/tmp/
$A shell input keyevent HOME; sleep 2
$A shell su -c "sh /data/local/tmp/rapid.sh 1 ${OS:-0.6} ${CS:-0.5}"
$A shell "su -c 'setprop persist.traced.enable 1; sleep 2; rm -f /data/misc/perfetto-traces/oc.pftrace; perfetto --txt -c /data/local/tmp/$CFG -o /data/misc/perfetto-traces/oc.pftrace --background' >/dev/null"
sleep 3
$A shell su -c "sh /data/local/tmp/rapid.sh $R ${OS:-0.6} ${CS:-0.5}"
sleep 2
$A shell "su -c 'kill -TERM \$(pidof perfetto); sleep 4'"
$A shell "su -c 'cat /data/misc/perfetto-traces/oc.pftrace; rm -f /data/misc/perfetto-traces/oc.pftrace'" > "$PW/traces/rp-$L.pftrace"
"$PW/perfetto-venv/bin/python" -I "$HERE/open_close_ana.py" "$PW/traces/rp-$L.pftrace"
