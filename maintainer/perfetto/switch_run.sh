#!/bin/bash
# switch_run.sh LABEL [N=8]: N cycles of 3 s idle (touch idle -> 60 Hz) + one swipe on the home screen (-> 120 Hz),
# traced with oc_kdisp.cfg; analysis: switch_ana.py (BUGS 266: refresh-switch cost in the display commit).
set -eu
L=${1:?label}; N=${2:-8}
A="adb -s ${SERIAL:-83836a90}"; HERE=$(cd "$(dirname "$0")" && pwd); PW=$(cd "$HERE/../../.." && pwd)/port-work
$A push -q "$HERE/oc_kdisp.cfg" /data/local/tmp/
$A shell "su -c 'setprop persist.traced.enable 1; sleep 1; rm -f /data/misc/perfetto-traces/sw.pftrace; perfetto --txt -c /data/local/tmp/oc_kdisp.cfg -o /data/misc/perfetto-traces/sw.pftrace --background' >/dev/null"
sleep 2
for i in $(seq "$N"); do sleep 3; $A shell input swipe 1400 1300 1400 700 250; done
sleep 2
$A shell "su -c 'kill -TERM \$(pidof perfetto); sleep 4'"
$A shell "su -c 'cat /data/misc/perfetto-traces/sw.pftrace; rm -f /data/misc/perfetto-traces/sw.pftrace'" > "$PW/traces/sw-$L.pftrace"
"$PW/perfetto-venv/bin/python" -I "$HERE/switch_ana.py" "$PW/traces/sw-$L.pftrace"
