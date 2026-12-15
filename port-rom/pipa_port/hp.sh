#!/system/bin/sh
# de (BUGS 291, 300): toggle power HAL FIXED_PERFORMANCE floors while screen is on for High performance / Pro gaming mode.
# Triggered by pipa_port.rc (no polling; HIGH_PERF_MODE=0 disables); history in docs/ROM-BACKGROUND.md.
CFG=/system_ext/pipa_port/config.prop
[ -r "$CFG" ] && . "$CFG"
[ "${HIGH_PERF_MODE:-1}" = 1 ] || exit 0
# BUGS 300: also while a game in Game Assistant performance (Pro gaming) mode is in front (sys.pipa.game_perf, set
# by the gameopt shim from Android's game mode)
want() { V=false; { [ "$(getprop sys.oplus.high.performance)" = 1 ] || [ "$(getprop sys.pipa.game_perf)" = 1 ]; } &&
    screen_on && V=true; }
# debug.tracing.screen_state (Display.STATE_*) is only written on a screen change: empty after boot until the screen
# went off once (BUGS 300: the floors never came on before that). Empty counts as on; 1 off, 3/4 doze = off.
screen_on() { case "$(getprop debug.tracing.screen_state)" in ""|2|5|6) return 0 ;; esac; return 1; }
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
