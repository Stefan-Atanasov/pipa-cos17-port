#!/bin/sh
# Step d8 (BUGS 285, 2026-12-09): call audio when the tablet answers a phone's call over Bluetooth (HFP client:
# O+ Connect with an iPhone, or any phone paired as a hands-free unit). Before: no speaker, no mic.
# * vendor/lib/libhfp.so: Xiaomi's libhfp was built against an older struct audio_device (8 bytes shorter); 21
#   bytes of offsets fixed (maintainer/hfpfix/patch_libhfp.py), else start_hfp read garbage and the HAL crashed.
# * vendor/etc/audio_platform_info_intcodec.xml: HFP usecase pcm ids 12 out / 36 in, hfp_pcm_dev_id 34 (were
#   in 12 + default out 5 = AFE proxy playback-only, and 39 = TX CDC DMA5 capture-only: "cannot set hw params").
# * vendor/etc/mixer_paths.xml: "hfp-sco speaker" / "hfp-sco-wb speaker" (were missing; the base hfp-sco is empty
#   as in Qualcomm's kona reference): BT -> speaker by AFE loopback "TERT_TDM_RX_0 Port Mixer SLIM_7_TX" (needs
#   kernel walt-hi19w or later; an older kernel skips that control: mic works, no far-end voice), mic -> BT by the
#   MultiMedia6 ASM loopback. Tools: maintainer/hfpfix/patch_hfp_config.py.
#NEEDS: "$HERE/hfpfix/patch_libhfp.py" "$HERE/hfpfix/patch_hfp_config.py"
set -eu
. "$PORT/lib.sh"
STEP=d8
V=$T/vendor

edit() {   # edit <vendor path> <tool + args up to the in/out pair>; same inode: label, owner, mode kept
    t="$V/$1"; shift
    [ -f "$t" ] || die "missing vendor/$1"
    before=$(stat -c '%a %u:%g' "$t"); lbl=$(getfattr -n security.selinux --only-values "$t")
    python3 -I "$@" "$t" "$R/d8.tmp"
    cat "$R/d8.tmp" > "$t"; rm -f "$R/d8.tmp"
    [ "$(stat -c '%a %u:%g' "$t")" = "$before" ] && [ "$(getfattr -n security.selinux --only-values "$t")" = "$lbl" ] \
        || die "vendor/$1: owner/mode/label changed"
    echo "edited  vendor/${t#$V/}"
}

echo "== 285: HFP client call audio"
forbid_grep 'pipa port BUGS 285' "$V/etc/mixer_paths.xml"
edit lib/libhfp.so "$HERE/hfpfix/patch_libhfp.py"
edit etc/audio_platform_info_intcodec.xml "$HERE/hfpfix/patch_hfp_config.py" platform
edit etc/mixer_paths.xml "$HERE/hfpfix/patch_hfp_config.py" mixer
[ "$(md5sum < "$V/lib/libhfp.so" | cut -c1-32)" = 80492e8cffed5c64623c15ed3f6b3293 ] || die "libhfp.so: unexpected result"
need_grep 'hfp_pcm_dev_id" value="34"' "$V/etc/audio_platform_info_intcodec.xml"
need_grep 'TERT_TDM_RX_0 Port Mixer SLIM_7_TX' "$V/etc/mixer_paths.xml"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
