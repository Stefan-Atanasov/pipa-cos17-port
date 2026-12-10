#!/bin/sh
# Step dk (BUGS 298, 2026-12-10): Display > Screen attention works again (it worked in November, step 4i).
# Cause: AOSP SystemServer starts AttentionManagerService only when config_defaultAttentionService names a service
# ("AttentionService is not configured on this device"). It is empty in OPPO's framework-res (C.07 and C.09) and in
# every overlay of the port, so no attention service ran: Settings saved adaptive_sleep=1 and showed the switch off.
# Fix: PipaFrameworkOverlay (step 6i, source maintainer/overlays/framework) also sets
#   config_defaultAttentionService = com.aiunit.aon/com.aiunit.aon.AONAttentionService (OPPO AON, step 4i: libaiboost,
#   CPU-only AppFeature) and config_adaptive_sleep_available = true, as stock OPPO devices set in their device overlay.
# Live test 2026-12-10 on pt228 (overlay bound at post-fs-data): `dumpsys attention` AttentionServicePackageName=
# com.aiunit.aon, the switch stays on. User test: check 1 (16:07:13) got 3 face frames in a row = AON "present"
# (p/a.F: 3 frames with face area >= 3 %) -> screen extended; check 2 (16:08:05) saw the face in 1 frame, then none
# -> screen off (user moved). Controlled retest: 6/6 checks present (cmd attention call checkAttention = 1).
# The AON service runs only during the ~2 s check before each dim.
# This step only checks the overlay content and sets the layer (overlay changed: package cache must be cleared).
#NEEDS: "$HERE/overlays/framework/out/PipaFrameworkOverlay.apk"
set -eu
. "$PORT/lib.sh"
STEP=dk
O=$T/product/overlay/PipaFrameworkOverlay/PipaFrameworkOverlay.apk
[ -f "$O" ] || die "no $O (step 6i)"
cmp -s "$O" "$HERE/overlays/framework/out/PipaFrameworkOverlay.apk" || die "$O: not the current overlay build"
python3 -I - "$O" <<'PY'
import sys, zipfile
a = zipfile.ZipFile(sys.argv[1]).read("resources.arsc")
for s in ("com.aiunit.aon/com.aiunit.aon.AONAttentionService", "config_adaptive_sleep_available",
          "config_defaultAttentionService"):
    assert s.encode() in a or s.encode("utf-16-le") in a, "overlay without " + s
print("overlay: attention service values present")
PY
md5sum "$O"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
