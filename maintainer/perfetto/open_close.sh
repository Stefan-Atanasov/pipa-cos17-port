#!/system/bin/sh
# open_close.sh X Y N [OPEN_S] [CLOSE_S]: on the tablet (root), N cycles of: tap (down, TAP_HOLD s, up) the icon at X,Y (real launch
# animation), wait OPEN_S, home gesture (real close animation), wait CLOSE_S. Writes OPEN_i / CLOSE_i markers into the
# ftrace buffer, so perfetto (open_close.cfg) can cut the trace per action. Waits under 3.5 s keep touch idle (60 Hz) out.
X=$1; Y=$2; N=${3:-20}; O=${4:-2.5}; C=${5:-2.5}; H=${TAP_HOLD:-0.08}   # finger hold of a real tap (s)
M=/sys/kernel/tracing/trace_marker; [ -w $M ] || M=/sys/kernel/debug/tracing/trace_marker
i=1
while [ $i -le $N ]; do
  echo "B|$$|OPEN_$i" > $M; input motionevent DOWN $X $Y; sleep $H; input motionevent UP $X $Y; sleep $O; echo "E|$$" > $M
  echo "B|$$|CLOSE_$i" > $M; input swipe 1440 1795 1440 1000 150; sleep $C; echo "E|$$" > $M
  i=$((i + 1))
done
