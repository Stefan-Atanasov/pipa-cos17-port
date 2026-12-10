#!/bin/sh
# Step c6 (BUGS 265, 2026-12-08): OPLUS SurfaceFlinger latches app buffers whose GPU rendering is not finished
# ("allowLatchUnsignaled", own switch oplus.debug.sf.latch_unsignaled; the AOSP debug.sf.latch_unsignaled /
# auto_latch_unsignaled do not stop it). SF's GPU composition then carries a kgsl sync wait on the app's fence
# (calculator RenderThread, priority 8, 2-4 ms jobs) and the display commit (crtc_commit) waits for SF: SF jobs queued
# in time sat 4.5-10 ms in kgsl (maintainer/perfetto/kgsl_fence.sh/.py) -> slow DRM commits, SF stuffing, hitches.
# oplus.debug.sf.latch_unsignaled=0: SF syncs on app fences 42 -> 0 per 10 cycles, commit waits > 4 ms 19 -> 0;
# open_close calc 20 (Smooth, Auto): open 8-14 -> 5/5, close 9-16 -> 1/0 hitches per 20 (only this prop changed).
# SF composes the previous finished app frame instead of waiting = no visible cost.
set -eu
. "$PORT/lib.sh"
STEP=c6
BP=$T/product/etc/build.prop
echo "== product build.prop: oplus.debug.sf.latch_unsignaled=0"
if ! grep -q '^oplus.debug.sf.latch_unsignaled=' "$BP"; then
    printf '%s\n' '# pipa port c6 (BUGS 265): OPLUS SF must not latch app buffers before their GPU work is done' \
        'oplus.debug.sf.latch_unsignaled=0' >> "$BP"
fi
need_grep '^oplus.debug.sf.latch_unsignaled=0$' "$BP"
echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
