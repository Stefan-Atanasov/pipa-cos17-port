#!/bin/bash
# open_close_run.sh LABEL [APP=calc|clock] [N=20]: unlock first (tab.sh unlock), landscape, home screen.
# CFG=oc_diag.cfg: other trace config (default open_close.cfg). OS=/CS=: seconds after open/close (default 2.5, fast use 0.8/1.0).
# Traces N open/close cycles of one app and prints SF janky frames per OPEN / CLOSE window (open_close_ana.py).
set -eu
CFG=${CFG:-open_close.cfg}
L=${1:?label}; APP=${2:-calc}; N=${3:-20}
A="adb -s ${SERIAL:-83836a90}"; HERE=$(cd "$(dirname "$0")" && pwd); PW=$(cd "$HERE/../../.." && pwd)/port-work
case $APP in calc) XY="1780 1340";; clock) XY="1326 1340";; *) echo "app?"; exit 1;; esac
$A push -q "$HERE/open_close.sh" "$HERE/$CFG" /data/local/tmp/
$A shell input keyevent HOME; sleep 2
# warm-up: WARM untraced cycles (apps, launcher and SystemUI animations warm)
$A shell su -c "sh /data/local/tmp/open_close.sh $XY ${WARM:-5}"
$A shell "su -c 'setprop persist.traced.enable 1; sleep 2; rm -f /data/misc/perfetto-traces/oc.pftrace; perfetto --txt -c /data/local/tmp/$CFG -o /data/misc/perfetto-traces/oc.pftrace --background' >/dev/null"
sleep 3
$A shell su -c "sh /data/local/tmp/open_close.sh $XY $N ${OS:-} ${CS:-}"
$A shell "su -c 'kill -TERM \$(pidof perfetto); sleep 4'"
$A shell "su -c 'cat /data/misc/perfetto-traces/oc.pftrace; rm -f /data/misc/perfetto-traces/oc.pftrace'" > "$PW/traces/oc-$L.pftrace"
"$PW/perfetto-venv/bin/python" -I "$HERE/open_close_ana.py" "$PW/traces/oc-$L.pftrace"
"$PW/perfetto-venv/bin/python" -I "$HERE/open_close_gaps.py" "$PW/traces/oc-$L.pftrace"
