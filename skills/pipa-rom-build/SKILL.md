---
name: pipa-rom-build
description: Build, flash and verify a COS17 ROM test build (ptNN super.img) for the pipa tablet, then record it. Use for "build ptNN", "flash ptNN", new build steps, rollbacks.
---
# ROM build -> flash -> check -> record

1. Space: `df -h ~/Documents/pipa/port-work` needs >= 40 GB. If short, move the oldest ptNN (not the current or rollback build) to `/mnt/reference/pipa/port-work/` with rsync, check md5 of `img/super.img`, symlink back.
2. New/changed step: `maintainer/port/steps/NN-<layer>-*.sh` (header comment = why, BUGS row). Do not edit port.sh during a build. Never `sed -i` files in the tree (drops the SELinux xattr): rewrite in place (`cat tmp > file`).
3. Build (background, ~25 min):
   `cd maintainer/port && sudo sh port.sh ptNN ~/Documents/pipa/donor/OPD2515_11.C.07/img > ~/Documents/pipa/port-work/build-ptNN.log 2>&1; echo exit=$?`
   Preflight only: `sh port.sh --check ptNN <donor-img>`.
4. `md5sum port-work/ptNN/img/super.img`; add a line to `maintainer/flash_super.sh` case list: `ptNN) IMG=$P/port-work/ptNN/img/super.img; MD5=<md5> ;; # <what changed>`.
5. Tell the user what is flashed + the rollback (previous ptNN). Then `sh maintainer/flash_super.sh -y ptNN`, `bash maintainer/tab.sh boot`, `bash maintainer/tab.sh unlock` (FBE: adb push fails while locked).
6. Check: `ADB="adb -s 83836a90" sh maintainer/device_check.sh ptNN` (expect 0 fail). Package cache is cleared by early.sh when layer or ro.pipa.port.apps changes.
7. Record: BUGS-TODO.md row, NEXT-SESSION-PROMPT.md top block (build, md5, rollback), DEVICE-STATE.md line, memory pipa-cos17-port.md (tablet = ptNN). Commit (no AI trailers).
