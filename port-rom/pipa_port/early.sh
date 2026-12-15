#!/system/bin/sh
# pipa_port early boot (post-fs-data, before zygote, via pipa_port.rc); history in docs/ROM-BACKGROUND.md.

# stale pid files from the last boot (a reused pid would block the restart)
rm -f /data/local/tmp/pipa_pen_keys.pid /data/local/tmp/pipa_port.pid

# a9/b1 (BUGS 221, 244): if snapuserd is running on first boot (pending VAB merge from pre-a5 OTA), pause enabled
# root modules in ota.mods (slot "-") and reboot once per update key (ota.slot or layer+slot) so merge does not stall.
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

# 2q (BUGS 14): clear package_cache when layer or APK/JAR hash changes (EROFS -T0 keeps mtime 0 and donor fingerprint).
L="$(getprop ro.pipa.port.layer) $(getprop ro.pipa.port.apps)"
if [ "$L" != " " ] && [ "$L" != "$(cat /data/misc/pipa_port/pkgcache_layer 2>/dev/null)" ]; then
    rm -rf /data/system/package_cache/*
    echo "$L" > /data/misc/pipa_port/pkgcache_layer
fi

# 2q: create OIFace cpuset groups before class hal (Xiaomi vendor init lacks them; OIFace writes CPU masks itself).
for g in oiface_fg oiface_fg+ oiface_bg; do
    if mkdir -p "/dev/cpuset/$g" 2>/dev/null; then
        cat /dev/cpuset/mems > "/dev/cpuset/$g/mems"; cat /dev/cpuset/cpus > "/dev/cpuset/$g/cpus"
        chown -R root:system "/dev/cpuset/$g"; chmod 0775 "/dev/cpuset/$g"
        chmod 0664 "/dev/cpuset/$g/tasks" "/dev/cpuset/$g/cpus" "/dev/cpuset/$g/cgroup.procs"
    fi
done

# 2q: pre-create PipaCornersOverlay idmap under /my_product/overlay path (idmap2d names it /product/overlay -> STATE_NO_IDMAP).
CID=/data/resource-cache/my_product@overlay@PipaCornersOverlay.apk@idmap
CORNER_APK=/my_product/overlay/PipaCornersOverlay.apk
if [ ! -f "$CID" ] && [ -f "$CORNER_APK" ]; then
    idmap2 create --target-apk-path /system/framework/framework-res.apk \
        --overlay-apk-path "$CORNER_APK" --idmap-path "$CID" --ignore-overlayable 2>/dev/null &&
        chown system:system "$CID" && chmod 0644 "$CID"
fi
exit 0
