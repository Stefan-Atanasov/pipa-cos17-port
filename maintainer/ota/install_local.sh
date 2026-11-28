#!/bin/bash
# OTA rehearsal (2026-11-28): install a local payload through the real pipa_port service path (the same global
# settings Pipa Helper writes): push to /data/ota_package, pipa_ota_payload, pipa_ota 1. The service acts only while the
# screen is on. Then watch: settings get global pipa_ota (2 running, 3 done -> adb reboot, 4 failed + pipa_ota_error).
#   bash maintainer/ota/install_local.sh port-work/ota/<new>-from-<old>      (flash the old build first, keep data)
set -e
D=$1; Z=$(ls "$D"/ota-*.zip); N=$(basename "$Z")
OFF=$(grep '^offset=' "$D"/ota-*.txt | cut -d= -f2); SIZE=$(grep '^size=' "$D"/ota-*.txt | cut -d= -f2)
HDR=$(paste -sd';' "$D/payload_properties.txt")
adb -s "${SERIAL:-83836a90}" push "$Z" /data/local/tmp/"$N" >/dev/null
adb -s "${SERIAL:-83836a90}" shell "su -c 'mkdir -p /data/ota_package; mv /data/local/tmp/$N /data/ota_package/$N; chown system:cache /data/ota_package/$N; chmod 644 /data/ota_package/$N; restorecon /data/ota_package/$N; ls -lZ /data/ota_package/$N'"
adb -s "${SERIAL:-83836a90}" shell settings put global pipa_ota_payload "\"file:///data/ota_package/$N|$OFF|$SIZE|$HDR\""
adb -s "${SERIAL:-83836a90}" shell settings put global pipa_ota 1
echo "started $(date +%T)"
