#!/bin/sh
# Step c4 (BUGS 263, 2026-12-08): the QTI perf HAL (vendor.qti.hardware.perf@2.2, same binary as Xiaomi stock) ran with
# three gaps against the stock Xiaomi pipa vendor:
#  1. /data/vendor/perfd was never created (the port vendor's init.qcom.rc lost the stock QTI lines): no sf_pid,
#     current_fps or default_values file (100x "Cannot open/create SF pid file" at boot). Stock lines restored,
#     including "rm default_values" (the HAL must capture fresh node defaults each boot, not stale boosted ones).
#  2. Every launch boost failed its PM QoS lock (/dev/cpu_dma_latency = 1 us, resource [1,0]): init.qcom.power.rc
#     chowns the node to system:system 0664, the perf HAL runs as root without the dac_override SELinux capability,
#     so root is "other" (read only) -> EACCES. Owner root keeps the system group write (0664): all HALs work.
#  3. The learning module (liblearningmodule, already on vendor) had no /vendor/etc/lm features: AdaptLaunch picks the
#     heavy-launch boost types (0x1081 type 3/4) from the app's memory, AppClassifier feeds it. Stock Xiaomi files
#     (OS2.0.16 vendor; the base libs liblearningmodule/libmeters/libperfgluelayer are byte-identical). GameOptimization
#     is left out: it needs the QSPM HAL, which pipa's port vendor does not have.
#  4. UFS clock scaling does not exist in this kernel (no clkscale_enable), so storage resource [11,4] fell back to the
#     eMMC node and logged a failure on each launch boost: marked unsupported (same effect as stock, no error).
#NEEDS: "$P/blobs/perf-lm-xiaomi-os2/libadaptlaunch.so" "$P/blobs/perf-lm-xiaomi-os2/libappclassifier.so"
#NEEDS: "$P/blobs/perf-lm-xiaomi-os2/libmeters-ns.so" "$P/blobs/perf-lm-xiaomi-os2/AdaptLaunchFeature.xml"
#NEEDS: "$P/blobs/perf-lm-xiaomi-os2/AppClassifierFeature.xml"
set -eu
. "$PORT/lib.sh"
STEP=c4
V=$T/vendor
B=$P/blobs/perf-lm-xiaomi-os2
CFG=u:object_r:vendor_configs_file:s0
LIB=u:object_r:vendor_file:s0

echo "== c4 init.qcom.rc: /data/vendor/perfd (stock QTI lines)"
RC=$V/etc/init/hw/init.qcom.rc
if grep -q 'mkdir /data/vendor/perfd' "$RC"; then
    echo "already there"
else
    replace_once "$RC" '    mkdir /data/vendor/lm 0700 root root
' '    mkdir /data/vendor/lm 0700 root root

    #Create PERFD deamon related dirs (pipa port c4: stock QTI lines)
    mkdir /data/vendor/perfd 0770 root system
    chmod 2770 /data/vendor/perfd
    rm /data/vendor/perfd/default_values
'
fi
need_grep 'chmod 2770 /data/vendor/perfd' "$RC"
need_grep 'rm /data/vendor/perfd/default_values' "$RC"

echo "== c4 init.qcom.power.rc: /dev/cpu_dma_latency owner root (group system keeps write)"
PRC=$V/etc/init/hw/init.qcom.power.rc
if grep -q 'chown root system /dev/cpu_dma_latency' "$PRC"; then
    echo "already root"
else
    replace_once "$PRC" '    chown system system /dev/cpu_dma_latency' '    chown root system /dev/cpu_dma_latency'
fi
need_grep 'chmod 0664 /dev/cpu_dma_latency' "$PRC"
forbid_grep 'chown system system /dev/cpu_dma_latency' "$PRC"

echo "== c4 targetresourceconfigs.xml: storage clock scaling [11,4] unsupported"
TR=$V/etc/perf/targetresourceconfigs.xml
if grep -q 'MajorValue="0xB" MinorValue="0x4"' "$TR"; then
    echo "already there"
else
    replace_once "$TR" '        <Config MajorValue="0xB" MinorValue="0x2" Node=' '        <Config MajorValue="0xB" MinorValue="0x4" Supported="no" /> <!-- pipa port c4: kernel has no UFS clkscale_enable -->
        <Config MajorValue="0xB" MinorValue="0x2" Node='
fi
need_grep 'MajorValue="0xB" MinorValue="0x4" Supported="no"' "$TR"
python3 -I -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' "$TR"

echo "== c4 learning module: AdaptLaunch + AppClassifier"
for f in libadaptlaunch.so:d1052a69d6adf86670cb8e52fc8c0d92 libappclassifier.so:7be880e7297e55e21aeee04232ecee19 \
         libmeters-ns.so:0432e5d903de8ef833e5b2cdc54b5556; do
    n=${f%%:*}; m=${f#*:}
    [ "$(md5sum < "$B/$n" | cut -d' ' -f1)" = "$m" ] || die "blob $n: wrong md5"
    [ -e "$V/lib64/$n" ] && die "$V/lib64/$n exists already (vendor changed?)"
    cat "$B/$n" > "$V/lib64/$n"; chown 0:0 "$V/lib64/$n"; chmod 644 "$V/lib64/$n"
    setfattr -n security.selinux -v "$LIB" "$V/lib64/$n"
    echo "added lib64/$n"
done
[ -f "$V/lib64/liblearningmodule.so" ] || die "no liblearningmodule.so on vendor"
[ -d "$V/etc/lm" ] || { mkdir "$V/etc/lm"; chown 0:2000 "$V/etc/lm"; chmod 755 "$V/etc/lm"; setfattr -n security.selinux -v "$CFG" "$V/etc/lm"; }
for f in AdaptLaunchFeature.xml:861d1a610babe92727cb396a97453654 AppClassifierFeature.xml:7170ea335995f454bf2360badb158ea9; do
    n=${f%%:*}; m=${f#*:}
    [ "$(md5sum < "$B/$n" | cut -d' ' -f1)" = "$m" ] || die "blob $n: wrong md5"
    cat "$B/$n" > "$V/etc/lm/$n"; chown 0:0 "$V/etc/lm/$n"; chmod 644 "$V/etc/lm/$n"
    setfattr -n security.selinux -v "$CFG" "$V/etc/lm/$n"
    echo "added etc/lm/$n"
done

echo "== system_ext build.prop: ro.pipa.port.layer=$STEP"
set_layer "$STEP"
