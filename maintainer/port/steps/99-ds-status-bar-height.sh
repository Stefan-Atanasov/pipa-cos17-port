#!/bin/sh
# Step ds (BUGS 325, 2026-12-17): status bar 32dp instead of 40dp (tester: "status bar thick").
# The donor display overlay android_framework_res_overlay.display.product.25928 (my_product) sets
# status_bar_height_portrait/landscape 40dp for its 8.8" panel, at (), sw640dp and sw755dp: 93 px at High/Medium on pipa
# (stock HyperOS 60 px = 24dp). ColorOS framework-res default 32dp. PipaCornersOverlay (my_product, priority 9999, loaded
# after the donor overlay in zygote) now has source (maintainer/overlays/corners) and adds 32dp at the same qualifiers;
# corner radius values unchanged (46 px).
# Live test 2026-12-17 (KSU bind mount on pt240, Standard/Medium): status bar inset 74 -> 59 px, landscape + portrait;
# clock, icons and the capsule (timer) fit.
#NEEDS: "$HERE/overlays/corners/out/PipaCornersOverlay.apk"
set -eu
. "$PORT/lib.sh"
STEP=ds
F=$T/system/my_product/overlay/PipaCornersOverlay.apk
[ -f "$F" ] || die "no $F"
cat "$HERE/overlays/corners/out/PipaCornersOverlay.apk" > "$F"   # in place: owner, mode and SELinux label stay
echo "edited  system/my_product/overlay/PipaCornersOverlay.apk (status bar 32dp)"
md5sum "$F"
set_layer "$STEP"
