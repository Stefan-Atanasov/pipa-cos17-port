#!/bin/bash
# One entry point for a release of the pipa port (the steps of docs/MAINTAINER-WORKFLOW.md). Each subcommand calls
# the real script and stops at the first error. Run the subcommands in order; nothing is uploaded or published unless
# you call `upload` or `publish` yourself.
#
#   bash maintainer/release.sh check   [prev_donor_ota]           patched apps (SOTA / opex) check + odex check of the tree
#   bash maintainer/release.sh build   <ptNEW> <donor img dir>    port.sh build (sudo), then the step and layer summary
#   bash maintainer/release.sh device  <ptNEW>                    device_check.sh on the tablet (USB serial $SERIAL)
#   bash maintainer/release.sh payload <ptNEW> <boot.img> [ptOLD ...]  full payload + one delta per published build
#   bash maintainer/release.sh install <ptNEW>[-from-ptOLD]       dirty install of a payload on the tablet + reboot
#   bash maintainer/release.sh upload  <ptNEW> <version> [ptOLD ...]   SourceForge + Google Drive + Pixeldrain
#   bash maintainer/release.sh latest  <ptNEW> <version> <date> <payload url-list file>   docs/latest.json
#   bash maintainer/release.sh docs                               docs_check.py (must say 0 errors)
#   bash maintainer/release.sh publish "<message>"                sync to the public GitHub repo (sync_port_repo.sh)
#
# Paths: W = workspace (port-work/ next to COS17/), PREV_IMG = folder that holds <ptOLD>/img of published builds.
# Mirrors need your own remotes: ssh host `sf-pipa` (SourceForge), rclone `gdrive` (+ DRIVE_FOLDER id), rclone
# `pixeldrain` (api_key; never printed). The OTA key (maintainer/ota/keys/) is private: never publish it.
set -euo pipefail
C=$(cd "$(dirname "$0")/.." && pwd)                    # COS17
W=${W:-$(cd "$C/../port-work" && pwd)}
PREV_IMG=${PREV_IMG:-$W}
SERIAL=${SERIAL:-83836a90}
DRIVE_FOLDER=${DRIVE_FOLDER:-1Kd7b5rWhc0WC5Io_fCQKGUZ7yncnyech}
SF_DIR=${SF_DIR:-/home/frs/project/pipa-cos17-port/OTA}
a() { adb -s "$SERIAL" "$@"; }
die() { echo "release.sh: $*" >&2; exit 1; }

# Patched apps/jars: each patch step deletes the prebuilt oat/ of what it patches. A left-over odex means the old
# code runs (or the odex is rejected at boot). List every oat/ folder next to an app or jar that a step patches.
odex_check() {
    local tree=$1 bad=0 f d
    for f in system/system/framework/services.jar system/system/framework/oplus-services.jar \
             system/system/app/Bluetooth/Bluetooth.apk; do
        d=$(dirname "$tree/$f")
        [ -e "$tree/$f" ] || continue
        if ls "$d"/oat/*/"$(basename "${f%.*}")".* >/dev/null 2>&1; then echo "ODEX LEFT: $d/oat ($f)"; bad=1; fi
    done
    [ $bad = 0 ] && echo "odex check: no prebuilt oat for the patched jars/apps" || die "odex check failed"
}

cmd=${1:-}; shift || true
case $cmd in
check)
    sh "$C/maintainer/sota_check.sh" '' '' "${1:-}" | tee "$W/sota-check.txt"
    if grep -q "PATCHED-NEWER" "$W/sota-check.txt"; then
        echo "A patched app has a newer OPPO build: download it, run its patch step(s) on it, bundle it, rebuild."; exit 2
    fi
    grep -qi "opex.*: none" "$W/sota-check.txt" || echo "NOTE: check the opex line above (a new hotfix -> bundle it like step b6)."
    ;;
build)
    tag=${1:?ptNEW}; donor=${2:?donor img dir}; rel=${3:-}
    (cd "$C/maintainer/port" && sudo env PIPA_RELEASE="$rel" sh port.sh "$tag" "$donor") > "$W/$tag-build.log" 2>&1 || die "build failed, see $W/$tag-build.log"
    grep -E "FAILED|ro.pipa.port.layer=" "$W/$tag-build.log" | tail -3
    ls -la "$W/$tag/img/super.img"
    [ -d "$W/$tag/tree" ] && odex_check "$W/$tag/tree" || echo "(no tree kept: odex check runs on the tablet, see device)"
    ;;
device)
    tag=${1:?ptNEW}
    ADB="adb -s $SERIAL" bash "$C/maintainer/device_check.sh" "$tag" | grep -E "FAIL|WARN|summary"
    pid=$(a shell pidof system_server | tr -d '\r')
    a shell "su -c 'grep -hoE \"/system[^ ]*/oat/[^ ]*services[^ ]*\.odex\" /proc/$pid/maps'" | sort -u \
        | sed 's/^/prebuilt services odex in use (patch not active?): /' || echo "odex: services.jar runs from dalvik-cache (ok)"
    ;;
payload)
    tag=${1:?ptNEW}; boot=${2:?boot.img (with first-stage snapuserd: maintainer/kernel/add_snapuserd.sh)}; shift 2
    cd "$W/.."
    OTA_COMPRESS=zstd sh "$C/maintainer/ota/make_payload.sh" "$tag" "$boot"
    for old in "$@"; do
        img=$PREV_IMG/$old/img; [ -f "$img/system.img" ] || img=/mnt/reference/pipa/port-work/$old/img
        [ -f "$img/system.img" ] || die "no img of $old (keep img/ of every published build; never rebuild it)"
        FROM=$old OLD_IMG=$img OTA_COMPRESS=zstd sh "$C/maintainer/ota/make_payload.sh" "$tag" "$boot"
    done
    rm -f "$W"/ota/*/payload.bin
    md5sum "$W"/ota/"$tag"*/ota-*.zip
    ;;
install)
    p=${1:?ptNEW or ptNEW-from-ptOLD}
    a shell settings put global pipa_ota 0
    a shell svc power stayon usb
    bash "$C/maintainer/ota/install_local.sh" "$W/ota/$p"
    echo "installing (the screen must be on) ..."
    until s=$(a shell settings get global pipa_ota | tr -d '\r'); [ "$s" = 3 ] || [ "$s" = 4 ]; do sleep 15; done
    [ "$s" = 3 ] || { a shell settings get global pipa_ota_error; die "install failed"; }
    a reboot; bash "$C/maintainer/tab.sh" boot
    a shell "getprop ro.boot.slot_suffix; cat /system_ext/pipa_port/build; getprop ro.pipa.port.layer; uname -v"
    a shell svc power stayon false
    ;;
upload)
    tag=${1:?ptNEW}; ver=${2:?version e.g. v12.1}; shift 2
    zips=("$W/ota/$tag/ota-$tag.zip"); for old in "$@"; do zips+=("$W/ota/$tag-from-$old/ota-$tag-from-$old.zip"); done
    out=$W/ota-$ver-upload.txt; : > "$out"
    md5sum "${zips[@]}" >> "$out"
    printf 'mkdir %s/%s\n' "$SF_DIR" "$ver" | sftp -b - sf-pipa >/dev/null 2>&1 || true
    for z in "${zips[@]}"; do rsync -t -e ssh "$z" "sf-pipa:$SF_DIR/$ver/" && echo "sf ok $(basename "$z")" >> "$out"; done
    for z in "${zips[@]}"; do rclone copy "$z" "gdrive,root_folder_id=$DRIVE_FOLDER:ota/$tag" --drive-chunk-size 256M; done
    rclone lsjson --hash "gdrive,root_folder_id=$DRIVE_FOLDER:ota/$tag" >> "$out"
    K=$(rclone config show pixeldrain | sed -n 's/^api_key = //p')
    for z in "${zips[@]}"; do echo "pixeldrain $(basename "$z") $(curl -s -u ":$K" -T "$z" "https://pixeldrain.com/api/file/$(basename "$z")")" >> "$out"; done
    unset K
    echo "done: $out (compare every md5/sha256 with the local file, then run: release.sh latest)"
    ;;
latest)
    tag=${1:?ptNEW}; ver=${2:?version}; date=${3:?YYYY-MM-DD}; urls=${4:?file: one line per payload: <name> <url> <url> ...}
    args=(); while read -r name rest; do [ -n "$name" ] && args+=(--payload "$name" $rest); done < "$urls"
    python3 -I "$C/maintainer/ota/latest_ota.py" --into "$C/docs/latest.json" "${args[@]}"
    python3 -I - "$C/docs/latest.json" "$ver" "${tag#pt}" "$date" <<'E'
import json, sys
p, v, b, d = sys.argv[1:]; j = json.load(open(p)); j.update(version=v, build=int(b), date=d)
json.dump(j, open(p, 'w'), indent=2, ensure_ascii=False); open(p, 'a').write('\n')
E
    ;;
docs)
    python3 -I "$C/maintainer/docs_check.py"
    ;;
publish)
    msg=${1:?message}
    python3 -I "$C/maintainer/docs_check.py" | tail -1 | grep -q "^0 errors" || die "docs_check has errors"
    sh "$C/maintainer/sync_port_repo.sh" "$msg"
    sleep 20
    curl -s -o /dev/null -w "latest.json on GitHub: %{http_code}\n" \
        https://raw.githubusercontent.com/Stefan-Atanasov/pipa-cos17-port/main/latest.json
    ;;
*)
    sed -n 2,20p "$0"; exit 1 ;;
esac
