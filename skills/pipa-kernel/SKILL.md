---
name: pipa-kernel
description: Change, build, test-boot, flash or roll back the pipa WALT kernel (walt-rNN). Use for kernel fixes (touch, display, nanosic, sched) and kernel tests.
---
# Kernel walt-rNN

Tree: the current kernel line (hi1..hi17; v10 to v10.2 = hi17) is `~/Documents/pipa/port-work/kernel/wt-healthinfo` (worktree, branch `audit-healthinfo`); `walt-oppo` is on branch `sukisu-430`. Check `git worktree list` and `uname -v` before you edit. Base `walt-own` branch `own`. Docs: `kernel/WALT-KERNEL.md`, `kernel/KERNEL-RESEARCH.md`. Touch: `drivers/input/touchscreen/nt36532/`; display: `techpack/display/msm/dsi/`, `sde/sde_connector.c`; cover: nanosic.
1. Edit, `git commit` in walt-oppo (no AI trailers; not pushed to GitHub unless the user says).
2. Build (background, incremental ~10 min; `CLEAN=1` default = 15 min clean; `DBG=1` = boot watchdog test build):
   `cd ~/Documents/pipa/COS17 && TREE=~/Documents/pipa/port-work/kernel/walt-oppo CLEAN=0 bash maintainer/kernel/build_walt.sh > ~/Documents/pipa/port-work/kernel/build-rNN.log 2>&1`
   Check `tail` = Image line, `grep -E "error:|warning:.*<file>"`.
3. Pack (never `magiskboot -h`): `cp <tree>/out/arch/arm64/boot/Image port-work/kernel/bootimg/Image-walt-rNN`;
   `TRIM=1 bash maintainer/kernel/mkboot.sh <Image> port-work/kernel/bootimg/boot-walt-rNN-trim.img ""` (test) and without TRIM -> `boot-walt-rNN.img` (flash).
   **Flash/OTA image needs first-stage snapuserd** (the backup ramdisk has none): `bash maintainer/kernel/add_snapuserd.sh <mkboot out> port-work/kernel/bootimg/snapuserd_ramdisk-cp2a boot-walt-rNN-su.img`. Without it the first boot after an OTA dies in first-stage init ("Timed out connecting to snapuserd socket", panic, A/B fallback; hi19y 2026-12-10). A test boot (no snapshot) does not show it. Check: `magiskboot cpio ramdisk.cpio "exists system/bin/snapuserd"`.
4. Test boot (nothing written, reboot = old kernel): `bash maintainer/kernel/flash_kernel.sh test <trim.img>`; `bash maintainer/tab.sh boot`; `adb shell uname -v`.
5. Flash (tell the user + rollback first): `bash maintainer/kernel/flash_kernel.sh flash port-work/kernel/bootimg/boot-walt-rNN.img`. Rollback = previous `boot-walt-rMM.img`.
6. Record: BUGS row, NEXT-SESSION-PROMPT top block (md5, rollback), DEVICE-STATE line, memory.
Touch test switch (r22+): `echo N > /sys/module/nt36xxx/parameters/fw_fail_test` (root) fakes N failed resume downloads; `bash maintainer/tab.sh dmesg`.
