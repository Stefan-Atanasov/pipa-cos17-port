#!/bin/sh
# Step b9 (BUGS 254, 2026-12-07): helper jobs cannot hang.
# - service.sh: settings/cmd/pm/am run through toybox timeout (one hung binder call blocked the main loop and with it
#   Collect logs, OPPO app updates and the other helper requests until a restart); logs 5 min, dexopt 1 h limits;
#   job_stale() resets a run file older than its limit + 2 min.
# - collect_logs.sh: logcat -t 150000 before the redact sed (100+ MB of spam text took 15+ min), own work dir per run.
# - redact.sed: one literal guard per key word before each slow rule: same output, 97 s -> 19 s on 150000 lines.
# - helper 4.3: a request or run that does not end -> dialog with Reset (the key back to 0).
# The files come from step 2e (port-rom/pipa_port, helper/out/PipaHelper.apk); this step checks them.
set -eu
. "$PORT/lib.sh"
STEP=b9
SE=$T/system_ext
A=$T/system/system/priv-app/PipaHelper/PipaHelper.apk
need_grep 'settings() { timeout -k 5' "$SE/pipa_port/service.sh"
need_grep 'job_stale ".LOGS_RUN"' "$SE/pipa_port/service.sh"
need_grep 'logcat -d -b all -v threadtime -t ' "$SE/pipa_port/collect_logs.sh"
need_grep 'D/work-.ts-' "$SE/pipa_port/collect_logs.sh"
need_grep '/\[Pp\]ass/b p' "$SE/pipa_port/redact.sed"
[ -f "$A" ] || die "no $A (step 2e)"
if ! unzip -p "$A" 'resources.arsc' | grep -aq 'If this does not end, tap Reset'; then die "$A: helper older than 4.3"; fi
md5sum "$A"
echo "helper job limits (b9) in the image"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
