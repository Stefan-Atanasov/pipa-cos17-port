#!/bin/sh
# Step a7 (2026-12-02, BUGS 238 lesson): "Collect logs" bundles held only ~10 s of the main log (OPPO log spam), so a
# tester's pause/resume was never in it. ro.logd.size.main=16M: logd reads persist.logd.size.main, then
# ro.logd.size.main, then persist.logd.size (ColorOS ships 8M), so this wins over the global size; a user value for
# persist.logd.size.main still wins. Cost: up to 16 MB RAM in logd (the ring grows as it fills).
set -eu
. "$PORT/lib.sh"
STEP=a7
BP=$T/system/my_product/build.prop
[ -f "$BP" ] || die "no $BP"
forbid_grep '^ro.logd.size.main=' "$BP"
{ cat "$BP"; printf '\n# pipa port a7: 16 MB main log (Collect logs covers minutes, not seconds)\nro.logd.size.main=16M\n'; } > "$R/bp.new"
cat "$R/bp.new" > "$BP"   # same inode
rm -f "$R/bp.new"
need_grep '^ro.logd.size.main=16M$' "$BP"
set_layer "$STEP"
