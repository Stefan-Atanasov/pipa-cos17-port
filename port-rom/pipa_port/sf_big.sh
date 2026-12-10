#!/system/bin/sh
# BUGS 276 (2026-12-09): SurfaceFlinger's main thread (SCHED_FIFO) ran its commit on the little cores in the late frames
# of rapid app open/close (5-7 ms there vs 1.1-1.3 ms on a big core), so composition started late and the GPU missed
# the present. Stock OPLUS SF tags these threads for the OPLUS UX scheduler (im_flag 1 main / 3 RenderEngine), which the
# Xiaomi kernel does not have. Main thread + RenderEngine on CPUs 4-7: rapid open/close hitches 0.43/0.34 -> 0.12/0.07
# per action (5 interleaved runs each). Started by pipa_port.rc each time surfaceflinger reaches "running": no polling.
# SF_BIG_CORES=0 in config.prop turns it off.
CFG=/system_ext/pipa_port/config.prop
[ -r "$CFG" ] && . "$CFG"
[ "${SF_BIG_CORES:-1}" = 1 ] || exit 0
for i in 1 2 3 4 5 6 7 8 9 10; do
    p=$(pidof surfaceflinger) && break
    sleep 1
done
[ -n "${p:-}" ] || exit 0
taskset -p f0 "$p" >/dev/null 2>&1
for i in 1 2 3 4 5 6 7 8 9 10; do   # RenderEngine starts a moment after the service
    for d in /proc/$p/task/*; do
        n=; read -r n < "$d/comm" 2>/dev/null
        [ "$n" = RenderEngine ] && taskset -p f0 "${d##*/}" >/dev/null 2>&1 && { log -t pipa_port "surfaceflinger $p main + RenderEngine -> CPUs 4-7"; exit 0; }
    done
    sleep 1
done
log -t pipa_port "surfaceflinger $p main -> CPUs 4-7 (no RenderEngine thread)"
