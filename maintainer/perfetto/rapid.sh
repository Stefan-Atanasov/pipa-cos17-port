#!/system/bin/sh
# rapid.sh R [OPEN_S] [CLOSE_S]: on the tablet (root), "smoothness review" test: R rounds over 6 home-screen apps
# (Phone, Clock, Weather, Calculator, App Market, My Files; landscape home page 1), each: tap icon, wait OPEN_S (default
# 0.6 s = before the 817 ms open animation ends), home gesture, wait CLOSE_S (default 0.5 s), next app = overlapping
# animations. OPEN_i / CLOSE_i ftrace markers like open_close.sh (open_close_ana.py works on the trace).
R=${1:-3}; O=${2:-0.6}; C=${3:-0.5}; H=${TAP_HOLD:-0.08}
M=/sys/kernel/tracing/trace_marker; [ -w $M ] || M=/sys/kernel/debug/tracing/trace_marker
i=1; r=1
while [ $r -le $R ]; do
  for XY in "1099 1340" "1326 1340" "1553 1340" "1780 1340" "2007 1340" "2234 1340"; do
    set -- $XY
    echo "B|$$|OPEN_$i" > $M; input motionevent DOWN $1 $2; sleep $H; input motionevent UP $1 $2; sleep $O; echo "E|$$" > $M
    echo "B|$$|CLOSE_$i" > $M; input swipe 1440 1795 1440 1000 150; sleep $C; echo "E|$$" > $M
    i=$((i + 1))
  done
  r=$((r + 1))
done
