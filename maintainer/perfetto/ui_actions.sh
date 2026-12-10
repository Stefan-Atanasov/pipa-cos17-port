#!/system/bin/sh
# ui_actions.sh SCEN N: on the tablet (root, landscape 2880x1800), N cycles of one UI action through kgest (real kernel
# touch, so kernel/OPPO touch boosts fire; push maintainer/kgest/kgest to /data/local/tmp), OPEN_i / CLOSE_i markers in
# the ftrace buffer. SCEN: shade (notifications, top left), cc (control centre, top right), recents (swipe up + hold,
# then home swipe), scroll (fling down + up in the foreground app), qsset (control centre opened untraced, then
# OPEN = tap the Settings gear, CLOSE = home swipe).
S=$1; N=${2:-20}; P=${PAUSE:-2.0}; K=/data/local/tmp/kgest
M=/sys/kernel/tracing/trace_marker; [ -w $M ] || M=/sys/kernel/debug/tracing/trace_marker
mark() { echo "B|$$|$1" > $M; }; endm() { echo "E|$$" > $M; }
home() { $K swipe 1440 1795 1440 1000 150; }
i=1
while [ $i -le $N ]; do
  case $S in
  shade)   mark OPEN_$i;  $K swipe 700 3 700 1300 250;  sleep $P; endm
           mark CLOSE_$i; $K swipe 1440 1600 1440 200 200; sleep $P; endm ;;
  cc)      mark OPEN_$i;  $K swipe 2300 3 2300 1300 250; sleep $P; endm
           mark CLOSE_$i; $K swipe 1440 1600 1440 200 200; sleep $P; endm ;;
  recents) mark OPEN_$i;  KGEST_END_HOLD_MS=400 $K swipe 1440 1795 1440 1250 300; sleep $P; endm
           mark CLOSE_$i; home; sleep $P; endm ;;
  scroll)  mark OPEN_$i;  $K swipe 1440 1500 1440 400 120; sleep $P; endm
           mark CLOSE_$i; $K swipe 1440 400 1440 1500 120; sleep $P; endm ;;
  qsset)   $K swipe 2300 3 2300 1300 250; sleep 1.2
           mark OPEN_$i;  $K tap 2748 108; sleep 2.5; endm
           mark CLOSE_$i; home; sleep $P; endm ;;
  esac
  i=$((i + 1))
done
