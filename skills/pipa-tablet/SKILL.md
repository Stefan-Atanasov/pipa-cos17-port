---
name: pipa-tablet
description: Drive and measure the pipa tablet over adb (unlock, screen cycles, logs, refresh rate, jank, traces). Use before any live tablet test.
---
# Tablet over USB (serial 83836a90)

- Before live changes: `pgrep -af opencode` (another agent may be using it). Tell the user before a reboot; ask before wipe, `pm uninstall` or other persistent changes; record changes in DEVICE-STATE.md.
- Helpers: `bash maintainer/tab.sh unlock|off|on|home|cycle N S|dmesg REGEX|refresh|shot F|boot`.
- UI tests (2026-11-28): start with `tab.sh ready` (wake, keyguard, cancels the "Use USB for" dialog, screen stays on)
  and `tab.sh land` (landscape first: coordinates of notes and earlier tests are landscape 2880x1800); then
  `tab.sh texts [REGEX]`, `tab.sh tap TEXT`, `tab.sh notif PKG [ID]`, `tab.sh crash`; end with `tab.sh done`.
  Prefer uiautomator text over fixed coordinates. Long click-through UI tests: hand them to a Sonnet subagent with the
  exact steps and the expected result, and check its evidence (screenshots, texts) yourself. PIN only via tab.sh (stdin), never in logs/git/memory.
- zsh does not word-split `$A="adb -s X"`: use tab.sh, a function, or `bash -c`.
- Root: `adb shell 'su -c "..."'`. Live props: `resetprop` (root). `dumpsys` works from adb shell (not from ROM services).
- Refresh: SF backdoor `service call SurfaceFlinger 1035 i32 <0=120,1=144,2=90,3=60,-1 reset>`. Home idles at 60, touch -> 120.
- Jank: `dumpsys gfxinfo <pkg> reset` then swipes (real touch: kgest), `dumpsys gfxinfo <pkg>` (janky %, 50th percentile).
- Traces: perfetto via `traced_manual.sh start|stop`, analyse with `perfetto-venv` + `analyse.py` (see notes).
- Device checks: `ADB="adb -s 83836a90" sh maintainer/device_check.sh <tag>`.
- Flash from the SSD: a super.img on the HDD (/mnt/reference symlink) froze the bootloader once (2026-11-28, fastboot stuck in USB reap, `fastboot reboot bootloader` and usbreset did nothing; the user had to hold Power+Vol-). Copy it to port-work/tmp and use `flash_super.sh -y <path> <md5>`.
- Logs for a review: `bash maintainer/collect_logs.sh <dir>`, first pass by a Sonnet subagent.
- Rescue if it won't boot: TWRP (memory pipa-twrp-rescue); never replace /data/adb/ksud.
