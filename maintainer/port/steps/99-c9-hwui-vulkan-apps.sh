#!/bin/sh
# Step c9 (BUGS 274, 2026-12-09): HWUI Vulkan for every app, as on stock OPPO (donor vendor build.prop and the user's
# ColorOS 17 phone both set ro.hwui.use_vulkan=true). 6s had apps on OpenGL (only libhwui's built-in list on Vulkan:
# launcher, SystemUI, camera, wallpapers, colorfulengine). libhwui (disassembly): with use_vulkan=true every app
# defaults to skiavk except the gpuservice "Switch2SkiaGL" list (empty here and on the donor; OPPO fills it by cloud).
# Why: during fast app switching GL apps cost the launcher/SF GPU time (launcher queueBuffer/waitForever +30 %).
# Rapid open/close test (rapid_run.sh, 6 apps x 6 rounds, Rich + blur, x4 each): SF janky per open/close
# GL 1.61/3.62 -> Vulkan 1.17/2.14; visible hitches 0.62/1.25 -> 0.49/0.82.
# The porter's old Vulkan video colour bug: his patched vulkan.adreno.so (metaOffset) is the one we ship; no tester
# report in beta4..beta7.2, when all apps ran Vulkan. Check list in BUGS 274.
set -eu
. "$PORT/lib.sh"
STEP=c9
V=$T/vendor/build.prop
need_grep '^# 6s: removed: ro.hwui.use_vulkan=true$' "$V"
need_grep '^ro.oplus.display.enable_skiavk=true$' "$V"

echo "== c9 vendor build.prop: ro.hwui.use_vulkan=true (Vulkan for all apps, stock OPPO)"
replace_once "$V" '# 6s: removed: ro.hwui.use_vulkan=true' '# c9 (BUGS 274): Vulkan for all apps, as stock OPPO
ro.hwui.use_vulkan=true'
need_grep '^ro.hwui.use_vulkan=true$' "$V"
forbid_grep '^debug.hwui.renderer=' "$V"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
