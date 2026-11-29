#!/bin/sh
# Step a1 (user 2026-11-28, "only safe, just telemetry and ads"; v10.3): OPPO usage statistics and the Android ad
# services off.
# * my_stock/priv-app/DCS (com.oplus.statistics.rom): OPPO's data collection service (usage statistics upload). On the
#   community OPPO safe-to-remove lists; beta4 already removed the older com.nearme.statistics.rom with no issue.
#   Disabled live on the maintainer tablet since 2026-11-28 20:25: no crashes.
# * com.android.adservices.api (Privacy Sandbox ads APIs) is in an APEX and cannot be removed from the image:
#   pipa_port service.sh disables it once per install (ADSERVICES_OFF in config.prop; `pm enable` brings it back).
# Not changed: LogTrial and OpenID (no online data; OpenID gives Theme Store its IDs), quick apps (ColorOS blocks the
# disable).
set -eu
. "$PORT/lib.sh"
STEP=a1

D=$T/system/my_stock/priv-app/DCS
[ -f "$D/DCS.apk" ] || die "no $D/DCS.apk"
rm -rf "$D"
echo "removed my_stock/priv-app/DCS"
need_grep 'com.android.adservices.api' "$T/system_ext/pipa_port/service.sh"
need_grep '^ADSERVICES_OFF=1' "$T/system_ext/pipa_port/config.prop"
set_layer "$STEP"
