#!/bin/sh
# Step a3 (BUGS 237, user 2026-11-29): the volume panel on the right side (user wish; ColorOS has no setting for it).
# OPPO SystemUI places the panel by persist.oplus.software.audio.right_volume_key (FeatureOption,
# SystemProperties.getBoolean, default false = left, from the OPPO donor's key position). my_product/build.prop gets
# the default true; a value the user sets with setprop (persist, in /data) still wins.
# Live test 2026-11-29 on pt189 (setprop + SystemUI restart): panel on the right.
set -eu
. "$PORT/lib.sh"
STEP=a3

BP=$T/system/my_product/build.prop
[ -f "$BP" ] || die "no $BP"
forbid_grep '^persist.oplus.software.audio.right_volume_key=' "$BP"
{ cat "$BP"; printf '\n# pipa port a3 (BUGS 237): volume panel on the right (user wish)\npersist.oplus.software.audio.right_volume_key=true\n'; } > "$R/bp.new"
cat "$R/bp.new" > "$BP"   # same inode
rm -f "$R/bp.new"
need_grep '^persist.oplus.software.audio.right_volume_key=true$' "$BP"
set_layer "$STEP"
