#!/system/bin/sh
# BUGS 273 (2026-12-08): the display composer HAL (HwBinder threads, SCHED_FIFO) ran 80 % on the little cores; its
# per-frame validate took up to 3.5 ms there and started the late-frame runs in app open/close (24 of 34). On CPUs 4-6
# (cpuset foreground caps at 6): validate p99 3.5 -> 1.0 ms, late runs 8-10 -> 3 per 20 open/close, scroll/recents/shade
# hitches down or equal. Started by pipa_port.rc each time the composer service reaches "running" (boot and restarts):
# no polling. New binder threads inherit the mask. COMPOSER_BIG_CORES=0 in config.prop turns it off.
CFG=/system_ext/pipa_port/config.prop
[ -r "$CFG" ] && . "$CFG"
[ "${COMPOSER_BIG_CORES:-1}" = 1 ] || exit 0
for i in 1 2 3 4 5; do
    p=$(pidof vendor.qti.hardware.display.composer-service) && break
    sleep 1
done
[ -n "${p:-}" ] || exit 0
taskset -a -p 70 "$p" >/dev/null 2>&1 && log -t pipa_port "composer $p -> CPUs 4-6"
