#!/system/bin/sh
# pipa_port early boot (post-fs-data, before zygote), run by init via exec in pipa_port.rc.
# From the pipa_port module's post-fs-data.sh; the virtual modem daemons are init services,
# traced is off by build.prop, susfs root hiding stays a module (pipa_susfs).

# stale pid files from the last boot (a reused pid would block the restart)
rm -f /data/local/tmp/pipa_pen_keys.pid /data/local/tmp/pipa_port.pid

# a9 (BUGS 221, 2026-12-02): root modules stall the snapshot merge of the first start after an OTA (service.sh a5).
# a5 pauses them at the end of an install, but an install from v10.3 or older runs the old service without a5. So
# here, at the first start of the new system (post-fs-data, before zygote; the merge starts only at boot_completed):
# a running snapuserd = a merge is pending. If a module is still enabled, pause the modules the a5 way (ota.mods:
# slot "-" = never a fallback, so service.sh waits for the merge and turns them on again) and restart once. The
# marker allows one such restart per update (no loop when a flag cannot be written).
# b1 (BUGS 244): line 1 of the marker = the update it belongs to: ota.slot ("<old slot> <boot id>", written by the
# service at the end of each install since v10; removed after the restart) or, without it, layer + slot. A flash
# back to v10.3 kept an old marker (v10.3 has no code to remove it) and the next update skipped the pause.
M=/data/misc/pipa_port/ota.mods_reboot
K=$(cat /data/misc/pipa_port/ota.slot 2>/dev/null)
[ -n "$K" ] || K="$(getprop ro.pipa.port.layer) $(getprop ro.boot.slot_suffix)"
if [ -n "$(pidof snapuserd)" ] && [ -d /data/adb/modules ]; then
    ids=
    for m in /data/adb/modules/*; do
        [ -f "$m/module.prop" ] || continue
        [ -e "$m/disable" ] || [ -e "$m/remove" ] && continue
        ids="$ids ${m##*/}"
    done
    if [ -n "$ids" ] && [ "$(head -n 1 "$M" 2>/dev/null)" != "$K" ]; then
        ok=1
        for id in $ids; do : > "/data/adb/modules/$id/disable" || ok=0; done
        if [ ! -f /data/misc/pipa_port/ota.mods ]; then
            { echo "- $(cat /proc/sys/kernel/random/boot_id)"; for id in $ids; do echo "$id"; done; } > /data/misc/pipa_port/ota.mods
        else
            for id in $ids; do echo "$id" >> /data/misc/pipa_port/ota.mods; done
        fi
        { echo "$K"; echo "$(date) paused:$ids ok=$ok"; } > "$M"
        [ $ok = 1 ] && setprop sys.powerctl reboot,pipa-ota-modules
    fi
else
    rm -f "$M"
fi

# /metadata is only 58 MB; ColorOS bootcap writes ~20 MB per boot until aconfig hits StorageFull.
rm -rf /metadata/bootcap /metadata/portdiag

# Package parse cache (BUGS-TODO 14): the layers build with mkfs.erofs -T0 (all file times 0) and keep the build
# fingerprint, so PackageManager would keep the cached manifest of a changed system APK. Each layer sets
# ro.pipa.port.layer in system_ext/etc/build.prop; clear the cache once when the key changes (before zygote/PMS).
# Key = layer + ro.pipa.port.apps (hash of all APK/JAR contents, written by port.sh), so a build that only changes an
# APK also clears it.
L="$(getprop ro.pipa.port.layer) $(getprop ro.pipa.port.apps)"
if [ "$L" != " " ] && [ "$L" != "$(cat /data/misc/pipa_port/pkgcache_layer 2>/dev/null)" ]; then
    rm -rf /data/system/package_cache/*
    echo "$L" > /data/misc/pipa_port/pkgcache_layer
fi

# OPPO OIFace (frame/thread booster, /system_ext/bin/oiface) moves threads into /dev/cpuset/oiface_fg, oiface_fg+ and
# oiface_bg, which OPPO's vendor init creates; pipa's Xiaomi vendor does not ("directSetTask: get cpuset path
# failed" on every app switch). OIFace writes the CPU masks itself (fg 4-6, fg+ 4-7, bg 0-3); it starts later (class hal).
for g in oiface_fg oiface_fg+ oiface_bg; do
    if mkdir -p "/dev/cpuset/$g" 2>/dev/null; then
        cat /dev/cpuset/mems > "/dev/cpuset/$g/mems"; cat /dev/cpuset/cpus > "/dev/cpuset/$g/cpus"
        chown -R root:system "/dev/cpuset/$g"; chmod 0775 "/dev/cpuset/$g"
        chmod 0664 "/dev/cpuset/$g/tasks" "/dev/cpuset/$g/cpus" "/dev/cpuset/$g/cgroup.procs"
    fi
done

# Rounded-corner overlay idmap: /product/overlay is an overlayfs merge that includes
# /my_product/overlay, so idmap2d names the idmap after /product/overlay/... while
# OverlayManager looks for /my_product/overlay/... -> STATE_NO_IDMAP. Create the expected one
# before zygote loads the system assets.
CID=/data/resource-cache/my_product@overlay@PipaCornersOverlay.apk@idmap
CORNER_APK=/my_product/overlay/PipaCornersOverlay.apk
if [ ! -f "$CID" ] && [ -f "$CORNER_APK" ]; then
    idmap2 create --target-apk-path /system/framework/framework-res.apk \
        --overlay-apk-path "$CORNER_APK" --idmap-path "$CID" --ignore-overlayable 2>/dev/null &&
        chown system:system "$CID" && chmod 0644 "$CID"
fi
exit 0
