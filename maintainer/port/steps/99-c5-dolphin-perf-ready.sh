#!/bin/sh
# Step c5 (BUGS 262, 2026-12-08): libdolphin (QTI SurfaceFlinger perf extension, system_ext) stayed off and logged
# "perf-hal not ready (rc=-1), retry in 1s" forever. Its readiness probe is perf_hint(0x109E) through the vendor client
# named by ro.vendor.extension_library (libqti-perfd-client.so, HIDL perf@2.2 = pipa's HAL; no AIDL perf2 needed).
# pipa's SM8250 perfboostsconfig.xml has no 0x109E entry, so the HAL answers -1. c5 adds an inert entry (cluster 0
# max-freq cap lifted for 1 ms, once when Dolphin probes at boot) -> "[Dolphin Enable: 1]": SF frame/touch tracking,
# low-latency perf locks ([3,52] /proc/<tid>/sched_low_latency). Per-app features that newer HALs push over the AIDL
# perf2 callback (QuickTouch, frame rescue via /dev/qfast) stay off: pipa has neither.
set -eu
. "$PORT/lib.sh"
STEP=c5
PB=$T/vendor/etc/perf/perfboostsconfig.xml
echo "== c5 perfboostsconfig.xml: hint 0x109E (Dolphin perf-ready probe)"
if grep -q 'Id="0x0000109E"' "$PB"; then
    echo "already there"
else
    need_grep 'Id="0x00001094" Type="240"' "$PB"
    replace_once "$PB" '    </PerfBoost>' '        <!-- pipa port c5: QTI perf-ready probe of libdolphin (SurfaceFlinger extension), inert 1 ms -->
        <Config
            Id="0x0000109E" Enable="true" Timeout="1"
            Resources="0x40804000, 0xFFF" />

    </PerfBoost>'
fi
need_grep 'Id="0x0000109E" Enable="true" Timeout="1"' "$PB"
python3 -I -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' "$PB"

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
