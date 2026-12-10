#!/bin/sh
# Step d9 (user 2026-12-09): new default look = Rich animations (tier 2) + live shade/QS blur, the maintainer's daily
# setup after the smoothness work (BUGS 265-286). service.sh (port-rom, copied by 2e): unset values mean Rich/live, plus a
# once-per-install block (also after an OTA) that sets both and restarts SystemUI + launcher. Pipa Helper 4.4: Effects
# shows these defaults and "Reset" returns to them. The user can still pick Smooth / static blur in the helper.
#NEEDS: "$HERE/../helper/out/PipaHelper.apk"
set -eu
. "$PORT/lib.sh"
STEP=d9
SE=$T/system_ext
need_grep 'rich_liveblur_d9_set' "$SE/pipa_port/service.sh"
need_grep 'want=${ANIM_LEVEL:-2}' "$SE/pipa_port/service.sh"
A=$T/system/system/priv-app/PipaHelper/PipaHelper.apk
cmp -s "$A" "$HERE/../helper/out/PipaHelper.apk" || die "$A: not the current helper build"
python3 -I - "$A" <<'PY'
import sys, zipfile
m = zipfile.ZipFile(sys.argv[1]).read("AndroidManifest.xml")
# binary manifest: versionName is a UTF-16 or UTF-8 string in the pool
assert "4.4".encode("utf-16-le") in m or b"4.4" in m, "PipaHelper.apk: not helper 4.4"
print("PipaHelper.apk: helper 4.4")
PY
echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
