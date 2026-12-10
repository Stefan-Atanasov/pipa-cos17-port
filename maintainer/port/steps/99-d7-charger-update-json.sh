#!/bin/sh
# Step d7 (BUGS 283, 2026-12-09): charger shim answers OplusBatteryService's "Update" query with JSON.
# OplusBatteryService.getDataFromHalByUpdate calls ICharger.getChgConfig(<type>, "Update", ..) ~1/s and parses the
# answer as {"Update":{<extra>:<value>,..}}; the original shim answered "0" for every type, so system_server threw
# and logged "getBroadcastDataFromHal err: Value 0 ... cannot be converted to JSONObject" (~4000 lines per 80 min).
# port-rom chargershim.jar (maintainer/chargershim/patch_record.py) now answers {"Update":{}} = no extras, as before,
# without the exception. Live (bind mount + ShimHost restart): 0 errors in the next minutes (was ~0.8/s).
# The earlier charger steps (3z, 4m, 4p) copy the same port-rom jar; this step only checks it and sets the layer.
#NEEDS: "$ROM/pipa_port/chargershim.jar"
set -eu
. "$PORT/lib.sh"
STEP=d7
SE=$T/system_ext
cat "$ROM/pipa_port/chargershim.jar" > "$SE/pipa_port/chargershim.jar"
python3 -I - "$SE/pipa_port/chargershim.jar" <<'PY'
import sys, zipfile
d = zipfile.ZipFile(sys.argv[1]).read("classes.dex")
assert b'{"Update":{}}' in d, "chargershim.jar: no d7 Update answer"
assert b"/data/misc/pipa_port/chg_" in d and b"bypassStatus" in d and b"bootCheck" in d, "chargershim.jar: 3z/4p/4m patches missing"
print("chargershim.jar: d7 Update answer + 3z/4m/4p patches present")
PY
echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
