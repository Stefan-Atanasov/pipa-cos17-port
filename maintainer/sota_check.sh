#!/bin/sh
# Release check (user 2026-12-02: "with each update check if patched apps got updates, update and repatch them"):
# which OPPO system apps have a SOTA update for the donor build. The port has no OPPO updater (BUGS 91/127), so SOTA
# updates never reach users; App Market still updates removable preloads, and 7l blocks it for our patched apps.
# Source: OPlus-Tracker sota_query.py (tools/OPlus-Tracker, the user's tool) with the donor's ro.build.version.ota.
# Each SOTA app is compared with the version on the tablet (pm, system copy or /data update):
#   PATCHED-NEWER  one of our patched/bundled apps has a newer OPPO build: download it, run its patch step(s) on it,
#                  bundle it (and raise its 7l versionCode target if needed)
#   NEWER          unpatched system app, newer than the ROM copy: candidate to bundle in the ROM
#   same / older   nothing to do (older = the tablet already has a newer App Market update)
# usage: sh maintainer/sota_check.sh [OTA_VERSION] [COLOROS] [PREV_OTA]   (defaults: tablet ro.build.version.ota,
#        ColorOS17.0.0, no opex check)
# Opex hotfixes (BUGS 247, step b6): OPPO ships them with the firmware update TO a build, so they show in the firmware
# query FROM the previous donor (PREV_OTA). Each one is an opex.img that init mounts over a system folder
# (opex.cfg ovlMountPath). A folder that the port patches (e.g. OplusLauncher) -> bundle the new APK before its patch
# steps (as b6 does); any other folder -> copy its files into the ROM.
# Output: port-work/sota/<OTA_VERSION>.tsv (package, sota version, installed, state, md5, link) + summary.
set -eu
P=$(cd "$(dirname "$0")/../.." && pwd)
T=$P/tools/OPlus-Tracker
ADB=${ADB:-adb -s 83836a90}
V=${1:-$($ADB shell getprop ro.build.version.ota | tr -d '\r')}
C=${2:-ColorOS17.0.0}
# patched by port steps (7l guard list, 5r OShare, 8m SAU, 9z Theme Store) and bundled by 7c (Games)
PATCHED="com.android.launcher com.android.settings com.android.systemui com.coloros.oshare com.heytap.themestore
com.oplus.battery com.oplus.eyeprotect com.oplus.ipemanager com.oplus.wallpapers com.oplus.sau com.oplus.games"
O=$P/port-work/sota; mkdir -p "$O"
RAW=$O/$V.raw
(cd "$T" && venv/bin/python sota_query.py "$V" cn --brand OPPO --coloros "$C") > "$RAW" 2>&1 || {
    tail -3 "$RAW"; echo "SOTA query failed for $V ($C)"; exit 1; }
$ADB shell "pm list packages --show-versioncode" | tr -d '\r' | sed 's/^package://; s/ versionCode:/\t/' > "$O/installed.tsv"
python3 - "$RAW" "$O/installed.tsv" "$PATCHED" > "$O/$V.tsv" <<'EOF'
import re, sys
raw, inst, patched = open(sys.argv[1]).read(), {}, set(sys.argv[3].split())
for l in open(sys.argv[2]):
    if '\t' in l:
        p, v = l.rstrip('\n').split('\t'); inst[p] = int(v)
for p, v, h, u in re.findall(r'Apk Name: (\S+)\s+\S+ Apk Version: (\d+)\s+\S+ Apk Hash: (\w+)\s+\S+ Link: (\S+)', raw):
    i = inst.get(p)
    st = 'missing' if i is None else 'NEWER' if int(v) > i else 'same' if int(v) == i else 'older'
    if p in patched and st == 'NEWER':
        st = 'PATCHED-NEWER'
    elif p in patched:
        st = 'patched-' + st
    print('\t'.join([p, v, str(i), st, h, u]))
EOF
echo "SOTA $V ($C): $(wc -l < "$O/$V.tsv") apps -> $O/$V.tsv"
if [ -n "${3:-}" ]; then
    (cd "$T" && venv/bin/python tomboy_pro.py "$3" cn) > "$O/fw-from-$3.txt" 2>&1 || :
    for u in $(grep -A1 "^Opex Info" "$O/fw-from-$3.txt" | sed -n 's/^• Link: //p'); do
        grep -A4 "^Opex Info" "$O/fw-from-$3.txt" | grep "Codename\|Version Name"
        (cd "$T" && venv/bin/python opex_analyzer.py "$u") 2>&1 | grep "  - \|fix issues"
    done
    grep -q "^Opex Info" "$O/fw-from-$3.txt" || echo "opex: none offered with the update from $3"
fi
# hotfixes for devices already on the donor build (a later PatchNN comes this way)
(cd "$T" && venv/bin/python opex_query.py "$V" cn --info 17,oppo) > "$O/opex-$V.txt" 2>&1 || :
grep -q "No Opex updates" "$O/opex-$V.txt" && echo "opex for $V: none" || { echo "opex for $V (check each like b6):"; grep "Link\|Codename\|Version Name" "$O/opex-$V.txt"; }
cut -f4 "$O/$V.tsv" | sort | uniq -c
awk -F'\t' '$4 ~ /NEWER/ {printf "  %-14s %-40s %s -> %s\n", $4, $1, $3, $2}' "$O/$V.tsv"
# patched versionCodes on the tablet are 7l targets (17999xxx...), so a patched app shows "older" unless OPPO's own
# number passes the target: compare with the donor's original versionCode (port-work/donorcheck-*/) for those.
awk -F'\t' '$4 ~ /^patched-/ {printf "  check by hand (7l-bumped on the tablet): %s sota %s\n", $1, $2}' "$O/$V.tsv"
