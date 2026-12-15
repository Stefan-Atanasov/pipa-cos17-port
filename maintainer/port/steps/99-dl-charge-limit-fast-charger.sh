#!/bin/sh
# Step dl (BUGS-TODO 320, user 2026-12-15, log pipa-logs-20261215-150646): the charging limit holds with a PD/PPS
# fast charger. Limit 85: pipa_port capped at 85 %, "stop at 86 %" at 14:40, unplugged at 99 % at 15:02
# (= fast-charge speed). Cause: the stop removed the 100 mA FCC cap and wrote battery_charging_enabled=0, which only
# limits the smb5 input. The bq2597x charge pump (kernel pd_policy_manager_pipa) charges the battery from VBUS,
# starts once the FCC vote is >= 2 A, and itself writes battery_charging_enabled while it runs.
# * pipa_port/service.sh chg_hold: the cap stays on in both hold states; stop = cap + night_charging=1 +
#   battery_input_suspend=1 (FCC vote 0; the PD policy manager reads it as night charging and leaves fast charge;
#   night_charging=1 keeps the kernel nchg_func from clearing the suspend on the next uevent). Release in reverse.
#   battery_charging_enabled is no longer written.
# Host test 2026-12-15 (fake sysfs, limit 85): 84 charge, 85 cap, 86/87 stop with cap kept, 85 cap, 82 charge,
# 82 -> 87 cap + stop at once, unplug: all off, restrict_cur restored.
# Same sysfs dir label as battery_charging_enabled (vendor_sysfs_battery_supply): no new SELinux rule.
# The scripts come with the pipa_port folder (step 2e copies it).
set -eu
. "$PORT/lib.sh"
STEP=dl
echo "== dl charge limit with fast chargers"
SE=$T/system_ext
need_grep 'chg_stopon()' "$SE/pipa_port/service.sh"
grep -q 'CHG_EN=' "$SE/pipa_port/service.sh" && die "service.sh still writes battery_charging_enabled"
set_layer "$STEP"
