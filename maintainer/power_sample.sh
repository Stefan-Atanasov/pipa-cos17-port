#!/system/bin/sh
# BUGS 290: battery-only power sample on the tablet (run as root: su -c "sh power_sample.sh <seconds> <label>").
# The USB input is suspended for the run (battery/input_suspend=1: the whole tablet runs from the
# battery, adb over USB keeps working) and always switched back on at the end. Every 2 s: battery current and
# voltage -> W; battery, quiet (skin), xo, big CPU and GPU temps. Prints one summary line: mean W, mean mA, max temps.
B=/sys/class/power_supply/battery
S=$B/input_suspend   # battery_input_suspend does not stop the input (test 2026-12-10)
N=$((${1:-60} / 2)); L=${2:-run}
z() { cat /sys/class/thermal/$1/temp 2>/dev/null; }
trap 'echo 0 > $S' EXIT INT TERM
echo 1 > $S; sleep 3
i=0; sw=0; sa=0; mb=0; mq=0; mc=0; mg=0
while [ $i -lt $N ]; do
    c=$(cat $B/current_now); v=$(cat $B/voltage_now)
    # current_now: uA, positive = discharge on this kernel (negative while charging)
    a=$(( c / 1000 )); w=$(( a * (v / 1000) / 1000 ))   # mA, mW
    sa=$((sa + a)); sw=$((sw + w))
    t=$(cat $B/temp); q=$(z thermal_zone88); cp=$(z thermal_zone7); g=$(z thermal_zone15)
    [ "$t" -gt "$mb" ] && mb=$t; [ "$q" -gt "$mq" ] && mq=$q; [ "$cp" -gt "$mc" ] && mc=$cp; [ "$g" -gt "$mg" ] && mg=$g
    i=$((i + 1)); sleep 2
done
echo "$L: mean $((sw / N)) mW, $((sa / N)) mA, max batt $((mb / 10)).$((mb % 10)) C, skin $((mq / 1000)) C, cpu $((mc / 1000)) C, gpu $((mg / 1000)) C, battery $(cat $B/capacity) %"
