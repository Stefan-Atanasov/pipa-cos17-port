#!/bin/bash
# ui_run.sh LABEL SCEN [N=20]: unlock + landscape first. scroll: opens the all-apps list (or PKG=...) first; others from home.
# Traces N cycles of ui_actions.sh and prints per-action hitches (ui_gaps.py).
set -eu
L=${1:?label}; SC=${2:?scen}; N=${3:-20}
A="adb -s ${SERIAL:-83836a90}"; HERE=$(cd "$(dirname "$0")" && pwd); PW=$(cd "$HERE/../../.." && pwd)/port-work
$A push -q "$HERE/../kgest/kgest" "$HERE/ui_actions.sh" "$HERE/open_close.cfg" /data/local/tmp/
$A shell input keyevent HOME; sleep 2
# scroll: a long list by default (all apps), so flings stay inside the list; PKG=... opens an app instead
[ "$SC" = scroll ] && { if [ -n "${PKG:-}" ]; then $A shell am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p "$PKG" >/dev/null 2>&1;
  else $A shell am start -a android.settings.MANAGE_ALL_APPLICATIONS_SETTINGS >/dev/null 2>&1; fi; sleep 2; }
$A shell su -c "sh /data/local/tmp/ui_actions.sh $SC ${WARM:-3}"
$A shell "su -c 'setprop persist.traced.enable 1; sleep 2; rm -f /data/misc/perfetto-traces/ui.pftrace; perfetto --txt -c /data/local/tmp/open_close.cfg -o /data/misc/perfetto-traces/ui.pftrace --background' >/dev/null"
sleep 3
$A shell su -c "sh /data/local/tmp/ui_actions.sh $SC $N"
$A shell "su -c 'kill -TERM \$(pidof perfetto); sleep 4'"
$A shell "su -c 'cat /data/misc/perfetto-traces/ui.pftrace; rm -f /data/misc/perfetto-traces/ui.pftrace'" > "$PW/traces/ui-$L.pftrace"
$A shell input keyevent HOME
"$PW/perfetto-venv/bin/python" -I "$HERE/ui_gaps.py" "$PW/traces/ui-$L.pftrace"
