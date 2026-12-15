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
import re, sys, zipfile
m = zipfile.ZipFile(sys.argv[1]).read("AndroidManifest.xml")
# binary manifest: versionName is a UTF-16LE or UTF-8 string in the pool
# 4.4 or later (4.5 = step df, 4.7 = BUGS 303)
pat = re.compile(r"^(?:4\.(?:[4-9]|[1-9]\d+)|[5-9]\.\d+)$")
v = [x.decode("utf-16-le") for x in re.findall(b"(?:[0-9]\x00|\.\x00){3,}", m) if pat.match(x.decode("utf-16-le"))]
if not v:
    v = [x.decode() for x in re.findall(rb"[0-9]+(?:\.[0-9]+)+", m) if pat.match(x.decode())]
assert v, "PipaHelper.apk: not helper 4.4 or later"
print("PipaHelper.apk: helper " + v[-1])
PY
echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
