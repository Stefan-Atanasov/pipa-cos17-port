#!/bin/sh
# Step de (2026-12-10, BUGS 291, from the alioth port's fix list): Battery > High performance mode really boosts.
# The ColorOS Battery app only sets sys.oplus.high.performance (1 on, 0/smart off) and leaves the boost to the vendor;
# the Xiaomi vendor has no rule for it, so the mode changed nothing (checked live: floors unchanged).
# * vendor/etc/powerhint.json (Lineage libperfmgr power HAL): FIXED_PERFORMANCE (only `cmd power
#   set-fixed-performance-mode-enabled` uses it, a benchmark mode that pinned every CPU and the GPU at maximum) becomes
#   moderate floors: CPU little 1516800, big 1574400, prime 1862400 kHz, GPU min_pwrlevel 3 (490 MHz). No maximums:
#   mi_thermald and the thermal HAL still cap. Live test 2026-12-10: on -> floors set and kept through touch hints,
#   off -> stock values back.
# * port-rom: pipa_port/hp.sh + pipa_port.rc (pipa_hp, started on the property and on screen changes while it is 1):
#   floors only while the screen is on. config.prop HIGH_PERF_MODE=0 turns it off.
# * system_ext CIL: pipa_port may find power_service (hp.sh runs cmd power).
set -eu
. "$PORT/lib.sh"
STEP=de

SE=$T/system_ext
need_grep 'set-fixed-performance-mode-enabled' "$SE/pipa_port/hp.sh"
need_grep 'HIGH_PERF_MODE=1' "$SE/pipa_port/config.prop"
need_grep 'start pipa_hp' "$SE/etc/init/pipa_port.rc"
chmod 644 "$SE/pipa_port/hp.sh"

PH=$T/vendor/etc/powerhint.json
[ -f "$PH" ] || die "no $PH"
python3 -I - "$PH" "$R/powerhint.json" <<'PY'
import json, sys
src, dst = sys.argv[1:3]
d = json.load(open(src))
old = [a for a in d['Actions'] if a['PowerHint'] == 'FIXED_PERFORMANCE']
assert len(old) == 8 and all(a['Value'] in ('9999999', '0') for a in old), old   # stock: all max
want = (('CPULittleClusterMinFreq', '1516800'), ('CPUBigClusterMinFreq', '1574400'),
        ('CPUBigPlusClusterMinFreq', '1862400'), ('GPUMinFreq', '3'))
nodes = {n['Name']: n for n in d['Nodes']}
for n, v in want:
    assert v in nodes[n]['Values'], (n, v)   # libperfmgr only takes values listed for the node
i = d['Actions'].index(old[0])
rest = [a for a in d['Actions'] if a['PowerHint'] != 'FIXED_PERFORMANCE']
d['Actions'] = rest[:i] + [{'PowerHint': 'FIXED_PERFORMANCE', 'Node': n, 'Duration': 0, 'Value': v} for n, v in want] + rest[i:]
open(dst, 'w').write(json.dumps(d, indent=4) + '\n')
PY
cat "$R/powerhint.json" > "$PH"; rm -f "$R/powerhint.json"   # same inode: owner, mode, label stay
need_grep '"Value": "1862400"' "$PH"
echo "edited  vendor/etc/powerhint.json (FIXED_PERFORMANCE = moderate floors)"

for f in system_ext_sepolicy.cil system_ext_sepolicy_debug.cil; do
    [ -f "$SE/etc/selinux/$f" ] || continue
    forbid_grep "pipa port de" "$SE/etc/selinux/$f"
    need_grep '^(type pipa_port)' "$SE/etc/selinux/$f"
    printf '\n; pipa port de (BUGS 291): hp.sh runs cmd power set-fixed-performance-mode-enabled\n(allow pipa_port power_service (service_manager (find)))\n' >> "$SE/etc/selinux/$f"
    echo "edited  system_ext/etc/selinux/$f"
done
need_grep "pipa port de" "$SE/etc/selinux/system_ext_sepolicy.cil"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
