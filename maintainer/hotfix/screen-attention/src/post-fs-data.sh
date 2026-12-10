#!/system/bin/sh
# BUGS 298 hotfix for v12.1: bind the fixed PipaFrameworkOverlay (adds config_defaultAttentionService =
# com.aiunit.aon/com.aiunit.aon.AONAttentionService and config_adaptive_sleep_available = true).
# Only when the ROM still ships the v12.1 overlay (md5 below); newer builds have the fix and are left alone.
M=${0%/*}
O=/product/overlay/PipaFrameworkOverlay/PipaFrameworkOverlay.apk
[ "$(md5sum "$O" 2>/dev/null | cut -d' ' -f1)" = 1528f84146c031f18243cd8b841865b2 ] || exit 0
mount --bind "$M/pfo.apk" "$O"
