#!/system/bin/sh
# BUGS 291 / alioth fix 7 (2026-12-10): Battery > High performance mode only sets sys.oplus.high.performance (1 on,
# 0/smart off) and leaves the boost to the vendor; our vendor had no rule, so the mode changed nothing. Here it turns
# on the power HAL's FIXED_PERFORMANCE mode, which step de points at moderate floors (CPU little 1.52, big 1.57,
# prime 1.86 GHz, GPU 490 MHz; maximums and thermal limits untouched), only while the screen is on.
# Started by pipa_port.rc when the property or (with the mode on) the screen state changes: no polling.
# HIGH_PERF_MODE=0 in config.prop turns it off.
CFG=/system_ext/pipa_port/config.prop
[ -r "$CFG" ] && . "$CFG"
[ "${HIGH_PERF_MODE:-1}" = 1 ] || exit 0
want() { V=false; [ "$(getprop sys.oplus.high.performance)" = 1 ] && [ "$(getprop debug.tracing.screen_state)" = 2 ] && V=true; }
# init drops a start while this oneshot still runs, so re-read after applying: the last state always wins
last=
for _ in 1 2 3 4 5; do
    want
    [ "$V" = "$last" ] && exit 0
    ok=
    for i in 1 2 3; do   # the power HAL can be restarting (DEAD_OBJECT on the first call)
        cmd power set-fixed-performance-mode-enabled "$V" </dev/null >/dev/null 2>&1 && { ok=1; break; }
        sleep 1
    done
    [ -n "$ok" ] && log -t pipa_port "high performance floors $V" || log -t pipa_port "high performance floors $V: power HAL refused"
    last=$V
done
