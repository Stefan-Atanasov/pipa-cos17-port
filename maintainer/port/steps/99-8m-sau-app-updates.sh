#!/bin/sh
# Phase 8m (2026-11-20, BUGS 160/161): ColorOS SAU app updates (built-in OPPO apps such as MSP com.heytap.htms, which
# the OPPO account needs at >= 2.1.4; the ROM has 1.11.7).
# * SAUAppService exits when the system runs without dm-verity ("verity is disable, only exit"), and SAU sends
#   productName = ro.product.name (pipa). maintainer/sau/patch_sau.py: only the app update service skips the verity
#   gate (opex system patches stay blocked: they overwrite system parts and target the real MediaTek OPD2515), and
#   productName = Build.MODEL (OPD2515, as on stock OPPO). Same approach as toraidl/coloros_port (patch the check in the
#   app, no global verity/lock spoof). Same-size in-place dex patch: OPPO's signature block stays; oat/ removed.
# * versionCode 17000023 -> 17999023 (C.09: 17000026 -> 17999026) (7l family): the server offers no SAU self-update, which would drop the patch;
#   service.sh PATCHED_ROLLBACK also lists com.oplus.sau.
# * Patched apps keep their 17999xx versionCodes and the boot rollback (7l), so SAU offers nothing newer for them.
set -eu
. "$PORT/lib.sh"
STEP=8m
D=$T/system_ext/app/SystemAppUpdateService
A=$D/SystemAppUpdateService.apk
[ -f "$A" ] || die "no $A"
python3 -I "$HERE/sau/patch_sau.py" "$A" "$R/sau.patched.apk"
# stock -> ours: C.07 17.0.23 -> 17999023, C.09 17.0.26 -> 17999026 (above the v10.4 value, so the OTA upgrades it)
vc=$(python3 -I -c "import sys,zipfile,re; m=zipfile.ZipFile(sys.argv[1]).read('AndroidManifest.xml'); print(' '.join(str(int.from_bytes(m[i+4:i+8],'little')) for i in [x.start() for x in re.finditer(re.escape(bytes([8,0,0,16])),m)]))" "$R/sau.patched.apk")
case " $vc " in
    *" 17000023 "*) old=17000023; new=17999023 ;;
    *" 17000026 "*) old=17000026; new=17999026 ;;
    *) die "SAU versionCode not known (ints in the manifest: $vc)" ;;
esac
python3 -I "$HERE/oshare/bump_version.py" "$R/sau.patched.apk" "$R/sau.final.apk" $old $new
cat "$R/sau.final.apk" > "$A"   # in place: owner, mode and SELinux label stay
rm -f "$R/sau.patched.apk" "$R/sau.final.apk"
rm -rf "$D/oat"
md5sum "$A"
need_grep 'com.oplus.sau' "$T/system_ext/pipa_port/service.sh"
set_layer "$STEP"
