# AGENTS.md

This file gives instructions to AI coding agents (Claude Code, Codex, opencode, Cursor and others) that work in this
repository. Human readers: start at [README.md](README.md).

Style of all docs: ASD-STE100 (Simplified Technical English). Use short sentences, active voice, and one
instruction in each sentence. Keep technical names (files, properties, commands) as they are.

## What this repository is

This repository has the build scripts and sources of the **ColorOS 17 port for the Xiaomi Pad 6 (`pipa`, SM8250 /
SD870)**. The scripts make the ROM (`super.img`) from the original beta4 release and an OPPO OPD2515 donor build
(C.09, `17.0.1.201(CN01)`, since v11; v10.x used C.07 `17.0.0.104(CN01)`). The kernel is in a separate repository: https://github.com/Stefan-Atanasov/kernel_xiaomi_pipa_cos17
(branch `oppo`).

Read in this order:
1. [README.md](README.md): overview and contents.
2. [BUILD.md](BUILD.md): build, flash and roll back the ROM and the kernel.
3. [ARCHITECTURE.md](ARCHITECTURE.md): the ROM layers, the `pipa_port` service, the helper app, SELinux.
4. [BUGS.md](BUGS.md): open bugs with cause, evidence and next step (table at the top). Offline analyses:
   `maintainer/bugs/*.md`.
5. [KNOWN-ISSUES.md](KNOWN-ISSUES.md), [TESTING.md](TESTING.md), [REBASE.md](REBASE.md), [KERNEL.md](KERNEL.md).
6. [PORTING-GUIDE.md](PORTING-GUIDE.md): how the port is made, as a handoff for a port to another device.
   [HANDOFF-FROM-ZERO.md](HANDOFF-FROM-ZERO.md): the step-by-step runbook to rebuild the setup on a new PC (Part A)
   and to make the beta4 base from stock sources (Part B).
7. [MAINTAINER-WORKFLOW.md](MAINTAINER-WORKFLOW.md): the release flow (`maintainer/release.sh`), the patching and odex
   rules, and the maintainer's assistant skills in [skills/](skills/) (one `SKILL.md` per task: ROM build, kernel,
   OTA, public docs, tablet, tester bugs). Follow the matching skill for a task. [GOTCHAS.md](GOTCHAS.md) lists traps.

| Path | Content |
|---|---|
| `maintainer/` | Flash, release, test and analysis scripts. The old layer scripts (`build_beta5*.sh`, `build_port.sh`) are history and the test path |
| `maintainer/port/` | The main ROM build: `port.sh` and `steps/NN-<step>-<name>.sh` |
| `maintainer/kernel/` | Kernel tree setup, build, boot image packing (`mkboot.sh`, `add_snapuserd.sh`), flash |
| `maintainer/ota/` | OTA payloads (`make_payload.sh`), local install (`install_local.sh`), `latest_ota.py`. Never publish `keys/` |
| `maintainer/services/`, `maintainer/*fix/` | smali / same-size dex patch scripts for framework jars and system apps that the steps call |
| `maintainer/release.sh` | The whole release in parts: check, build, device, payload, install, upload, latest, docs, publish |
| `skills/` | The maintainer's AI assistant skills (task procedures). They name the maintainer's device serial and paths |
| `port-rom/` | The `pipa_port` service as ROM files (`/system_ext/pipa_port/`, init rc) |
| `helper/` | Source of Pipa Helper (persistent priv-app: updates over the air and Install from file, OPPO app updates, Collect logs, Effects, Dolby, pen, display and monitor settings) |
| `module/` | Tools of the old module. `module/tools/` makes the patched display, audio and framework files that the build uses |

Proprietary binaries, images, donor files and the helper signing key are not in this repository
([BLOBS.md](BLOBS.md)).

## Rules for agents

- **The tablet is a real device that a person uses.** Ask before you flash, wipe, reboot, `pm uninstall`, or make a
  persistent change. Say what you will flash and how to roll back.
- **Never run `FlashLinux.sh` / `FlashWindows.bat`.** They can wipe user data. Only the person runs them.
- `maintainer/flash_super.sh [-y] <name>` flashes only `super` to slot B, after an md5 check. It does not wipe.
- Never store passwords, PINs or keys in files, logs or commit messages.
- Never commit or share `helper/keys/` (the helper signing key and `keystore.pass`). With it, a person can sign a
  helper update that the ROM accepts.
- Never commit or share `maintainer/ota/keys/` (the OTA signing key, since v10). With it, a person can sign a system
  update that Pipa Helper installs.
- Do not add proprietary binaries (`*.so`, `*.jar`, `*.apk`, images) to this repository.
- Before a large investigation, say in one line why it matters for the user. If it becomes a side task, record it
  in `BUGS.md` and ask before you continue.
- When you change a fact, change the docs in the same work. Write them in STE100.
- **A patched system app or jar must lose its prebuilt `oat/`** (odex/vdex) in the same step, or the old compiled
  code runs. Before each release, `maintainer/sota_check.sh` checks whether OPPO has a newer version of a patched app
  (then patch the new APK again and bundle it).
- Fixes follow stock OPPO behaviour (event-driven, no polling loops) and go into the ROM as a step, not into a module.

## Paths and tools

- `port.sh` uses `PIPA_ROOT` (the folder that holds this repository as `COS17/`, plus `port-work/`, `donor/` and
  `tools/`) and `PIPA_OWNER` (user:group of the build output). The build scripts run as root. Give the variables
  through sudo: `sudo env NAME=value sh COS17/maintainer/port/port.sh ...`.
- Without `PIPA_ROOT`, the scripts use the folder that holds `COS17/` (found from their own location). The kernel
  scripts also use `K` and `BK`. Refer to [BUILD.md](BUILD.md), section 1.4.
- An optional step (2u, 3k, 3x, 5s) has a line `#OPTIONAL: <VAR>`. A new optional step must have this line, so that the
  preflight checks its inputs only when it runs.
- Host tools: [BUILD.md](BUILD.md), section 1.1 (erofs-utils, android-tools, python3, JDK 21, Android SDK build-tools
  37.0.0 and platform android-37.0, smali/baksmali 2.5.2, apktool 2.12.1; NDK 30 and AOSP clang r547379 only for
  the add-ons and the kernel).
- The partition images are **EROFS**, not ext4. Use `dump.erofs --ls|--cat --path=<p> <img>` and
  `fsck.erofs --extract=<dir> --xattrs --preserve <img>` (as root, to keep the SELinux labels).
- Device access: `adb -s <serial> shell "su -c '<cmd>'"` (root through SukiSU / KernelSU). Many scripts read the
  `ADB` variable, for example `ADB="adb -s <serial>" sh maintainer/device_check.sh`.

## How to change the ROM

- The main build is `sudo sh maintainer/port/port.sh <tag> <donor-img-dir> [--until <step>] [--keep-tree]`
  (`--check` = preflight). It builds in one tree and runs the steps `maintainer/port/steps/NN-<step>-<name>.sh` in order.
- **A new fix is a new step file** in `maintainer/port/steps/`. Do not write a new layer script. The procedure is in
  `maintainer/port/README.md` ("How to add a step"). If the step changes a system APK or jar, call `set_layer "$STEP"`:
  it writes `ro.pipa.port.layer`, and `early.sh` then clears the package cache.
- To test a fix, build with `port.sh --until <step> --keep-tree`. The old layer scripts are history.
- To compare two builds, compare the `report/<partition>.tsv` manifests. The image md5 differs on each run (random
  `mkfs.erofs` UUID).
- Before a new donor: `sudo bash maintainer/donor_check.sh <old-img-dir> <new-img-dir>` ([REBASE.md](REBASE.md)).
- Only replace files in the copied tree. Write in place with `cat new > old`, so that the owner, the mode and the
  SELinux xattr stay. Each file must have `security.selinux` (`tree_manifest.py` checks it).
- Each text edit must find its anchor exactly one time. If the anchor is not found, stop. Do not guess.
- Add the new name and its md5 to `maintainer/flash_super.sh`.
- **To test a changed `pipa_port` script before a build:** bind-mount a copy on the ROM file
  (`mount --bind /data/local/tmp/x.sh /system_ext/pipa_port/x.sh`, `chcon u:object_r:system_file:s0`). A reboot
  removes it. `sed -i` makes a new inode and the bind mount stays on the old file: write with `cat new > old`.
- Stop a service child by its pid file. Never use `pgrep -f <path>` in `su -c`: the pattern also finds your own
  command line and kills your shell.
- You cannot update the persistent helper app with `adb install`. Flash a ROM layer, or `pm uninstall` and install it
  as a normal app for a test.

## Known gotchas

- **A service name may have only ONE label in all `service_contexts` files** (plat, system_ext, product, vendor, odm).
  Two different labels stop servicemanager at boot. The pipa vendor labels `vendor.oplus.hardware.gameopt...` as
  `oplus_absent_service`. Step 4r checks this; do the same check for a new service context.
- **Charging off is not a bypass on pipa.** With `battery_charging_enabled=0` the tablet runs mostly from the battery
  even on a wall charger. Keep charging on and cap the charge current (`/sys/class/qcom-battery/restrict_chg=1`,
  `restrict_cur=100000`; 0 and 50000 cut the input too).
- **`cmd` tools in the `pipa_port` domain.** `input`, `am`, `settings`, `pm` and `cmd` send their stdin, stdout and
  stderr to system_server over binder. If system_server cannot use the label of a descriptor, the call fails with
  `Failed transaction (2147483646)` and no log. In `pipa_port` scripts, redirect all three to `/dev/null`. Thus
  `$(settings get ...)` cannot work there: use `sget` in `service.sh` (`settings get` into a
  file in `/data/local/tmp`).
- **Test each new `pipa_port` command in its domain:** `su -c 'runcon u:r:pipa_port:s0 sh -c "<cmd> </dev/null
  >/data/local/tmp/x.txt 2>&1"'`, then read the file. `pm install <file>` needs the selinux_check_access rules of step
  5u and an APK labelled `system_file`; `ime` finds no service there (use `settings put secure default_input_method`);
  `getprop sys.user.0.*` reads empty.
- **A dirty flash never runs the setup wizard.** Test each release with a clean flash (wipe). beta7 removed
  FindMyPhone, and the setup wizard `com.coloros.bootreg` crashed in a loop without its provider (grey screen); dirty
  flashes did not show it. Crash reports are in `/data/system/dropbox/system_app_crash@*` (TWRP can read them).
- **SELinux denials are in logcat (tag `auditd`) and dmesg** (the WALT kernel has `CONFIG_AUDIT=y`). The default audit
  rate (5/s) drops most denials: for a capture, set `persist.logd.audit.rate` to 2000 and reboot. init checks property
  sets in user space and logs nothing for a permissive domain: test property rules with a boot.
- The `pipa_port` domain is **enforcing since 3f** (3g and 3w added rules). Its rules are in `maintainer/sepolicy/pipa_port_rules.cil`. A new
  access in the service needs a rule there.
  Code that the service starts also runs in this domain (face HAL and its camera worker, `input`). The 3g rules came
  from a boot only; the face camera worker had none until 3w. To find missing rules: `setprop persist.logd.audit.rate
  2000` and `persist.logd.size 16M`, reboot, use the feature, list the `scontext=u:r:pipa_port` denials. Set both
  properties back to "" after.
- **Face HAL:** facehal-rs (prebuilt) writes its own log to `/data/vendor_de/0/facedata/facehal.log` (root); logcat
  has almost nothing from it. The service preloads three guards from `port-module/src/`: `facecrop` (square enroll
  preview), `eyeguard` (eye ROI at the frame edge), `camguard` (5n: in the dark-room retry the HAL gave an ANativeWindow
  to the vendor camera NDK, which wants a native handle: SIGABRT).
- Before you build a policy change, compile it on the tablet with `/system/bin/secilc` and all 8 policy inputs: the
  platform CIL, the mapping and compat CIL, the `system_ext` CIL and mapping, `product`, the vendor
  `plat_pub_versioned.cil` and `vendor_sepolicy.cil`, and `odm`. A non-zero exit means an error.
- **Donor boot hangs.** C.06 waits for HALs that pipa does not have (`waitForService` in `oplus-services.jar` and in
  two QSPM libs). Each one stops system_server until the watchdog panics the device. On a new donor, scan changed libs
  for new `waitForService` imports before you flash. A bootloop: read `/data/anr/traces_SystemServer_WDT*` and
  `/sys/fs/pstore/`.
- After a flash, `/data` uses f2fs `checkpoint=disable` until a boot completes. In a bootloop, the next reboot removes
  each write to `/data`. `vdc checkpoint commitChanges` keeps them.
- **OPPO sensor type numbers collide with Xiaomi's (2w).** ColorOS asks for OPPO's private sensor types (3317xxxx)
  with `getDefaultSensor(type)`. pipa's sensor HAL uses the same range for Xiaomi sensors. 33171001 (OPPO CCT) is
  absent (rerouted to Xiaomi 33171088 by `patch_framework.sh`). 33171038 (OPPO fold angle) is Xiaomi `knuckle`.
  33171037 is Xiaomi `screen_down`. A wrong match can run an expensive algorithm on the sensor hub all the time:
  `knuckle` kept the SLPI asleep only 1-40 % with the screen off (~50 mA in deep doze), fixed by
  `module/tools/patch_foldtouch.py`. To find such a drain: SLPI sleep in `/sys/power/rpmh_stats/master_stats`
  (19.2 MHz ticks, root), active sensors and their clients in `dumpsys sensorservice`.
  `dumpsys sensorservice restrict <pkg>` turns off all sensors at the HAL (an all-or-nothing test only;
  `dumpsys sensorservice enable` restores).
- **Live test of a framework jar:** copy the patched jar to `/data/local/tmp`, `chcon u:object_r:system_file:s0`, bind-mount
  it in init's mount namespace (`nsenter -t 1 -m -- mount --bind ...`), then `setprop ctl.restart zygote` (worked
  on 2026-10-28; a reboot removes the mount).
- **SurfaceFlinger waits for OPPO display HALs (fixed in 2x).** C.06 `surfaceflinger` calls `waitForService` for
  `IMixLut3D`, `IDisplayColorFeature` and pixelworks `IIris` when a feature needs them (Game Filter: the main thread
  hangs, the picture freezes, touch is dead). `module/tools/patch_sf_waits.py` changes them to `checkService`. On a
  new donor, list the `bl <AServiceManager_waitForService@plt>` sites again (`llvm-objdump -d`). A frozen screen
  with working ADB: `debuggerd -b $(pidof surfaceflinger)` shows the blocked call.
- **A system binary that init starts as a service cannot be tested from `/data` by bind mount.** `/data` is
  `nosuid`, so SELinux refuses the domain change (`nosuid_transition`, e.g. init -> surfaceflinger) and the service
  does not start. Test such a binary with a ROM layer. (Jars and APKs work by bind mount.)
- **SurfaceFlinger properties go into `product/etc/build.prop`.** pipa's vendor build.prop loads after system and
  system_ext and sets HyperOS values.
- **Kernel images: pack only with `maintainer/kernel/mkboot.sh`.** `magiskboot` repack changes the header patch level,
  and the bootloader then refuses the kernel with no message (black screen). For `fastboot boot` tests, use trimmed
  images (`TRIM=1`).
- **Do not run a live `ksud sepolicy patch` on kernel walt-r8kpm (SukiSU 4.3 builtin).** On 2026-10-29 two live
  rules (an `allow` and a `dontaudit`) hung the big cores; the watchdog reset the tablet 20 s later (pstore:
  `Watchdog bark`, cpu alive mask 0f). Compile a policy change on the tablet with `secilc` and test it with a ROM build.
- **Never replace `/data/adb/ksud`** with anything else. Update it only with a kernel that agrees with it, with the `ksud` that the SukiSU manager APK carries (its `install` command, as the manager does).
- **If the device does not boot:** the boot image has TWRP (Power + Volume up). TWRP ADB has root and a decrypted
  `/data`.
- **Patching a system app (APK).** Many OPPO system apps (for example IPeManager) are signed with the platform key.
  Do not re-sign them: they lose their platform-signature permissions. Android does not verify APKs on system
  partitions at boot (it only reads the certificate), so patch the dex **in place with the same size** in the original
  APK (the dex must be stored, not deflated), update only the zip CRCs, and keep the signing block
  (`maintainer/ipe-fluid/patch_ipemanager.py` is the model: pattern-based, stops on a different version). Delete the
  prebuilt `oat/` next to the APK. To test live: bind-mount the patched APK over the original in init's mount namespace
  (`nsenter -t 1 -m -- mount --bind ...`) and `am force-stop` the app; a reboot removes it.
  Apps in `my_stock/del-app` have no `SYSTEM` flag: Android checks their full signature, so a patched APK must move
  to `my_stock/app`. A deflated dex: re-deflate it and pad the local header extra field to the old size
  (`maintainer/themestore/patch_region.py`). A live test of a new system app: overlayfs refuses f2fs (`/data`) as a
  layer; copy the app to a tmpfs and mount `overlay -o lowerdir=<tmpfs>:/my_stock/app` from a post-fs-data script.
- **(Obsolete since ROM layers 6t/6v.) Each zygote or composer restart attached one more 8 GB OPPO swap file.** Its old file is deleted but stays open,
  so `/data` fills up (72 GB after a day of UI-restart tests). `pipa_port` `nandswap_dedup` removes the extra loop
  swaps (it needs `sys_admin` and the loop ioctls, in the rules since test build pt18, before beta6). By hand: `swapoff` and `losetup -d` each
  `loop` that `losetup` shows on `/data/nandswap/swapfile` and `/proc/swaps` does not list. Prefer a reboot.
- **Live test of a display calibration:** bind the QDCM XML over `/vendor/etc/qdcm_calib_data_*.xml` in init's
  namespace, then `setprop ctl.restart display-color-hal-1-0` and `vendor.qti.hardware.display.composer` (the UI
  restarts). Do `umount` before a new bind: stacked binds keep the old file. A SurfaceFlinger matrix preview
  (`su -c 'service call SurfaceFlinger 1015 i32 1 <16 floats>'`, `i32 0` resets) acts weaker than the same matrix in
  the PCC.
- **Adaptive tone** uses the continuous Xiaomi colour stream `front_cct_strm` (33171089) since 3s
  (`maintainer/ambientlux/`). Check it with `dumpsys color_display` (`sensorDataValid`, `sensorLux`, `targetCCT`).
- **`setprop persist.<x> ""` does not delete a persistent prop.** It stores an empty value in
  `/data/property/persistent_properties`, and that value hides a `persist.*` default from build.prop at the next boot.
  After a live test, set the prop to the ROM value, not to "".
- **Our boot jar edits (3o framework.jar, 4h oplus-framework.jar) invalidate the donor's prebuilt boot image.** ART
  rejects it at runtime (artd: `dex file checksum ... does not match ... framework.jar`), but `odrefresh --check` says
  ok, so nothing rebuilds it. 4z removes the whole prebuilt boot image (`system/framework/{,arm,arm64}/boot*`); odrefresh
  then compiles one on /data at the first boot (odsign signs it). Removing only a part makes dex2oat abort at boot.
  After a failed compile odrefresh waits (`/data/misc/odrefresh/compilation-log.txt`, status 81) before it tries again.
  Artifacts from a manual `odrefresh --force-compile` are not signed: odsign deletes them at the next boot.
- **Do not start apps with `monkey -p <pkg> 1` in tests.** monkey injects a rotation event (rotation locked to 0 =
  portrait on pipa for ~100 ms): a rotation animation and composer errors that real launches do not have. Use
  `am start -n <pkg>/<activity>` or a real tap (`maintainer/kgest`).
- **OPPO "opex" packages (`system_ext/opex/*.opex`) are signed** (zip + ext4 `opex.img`, sha256 in `description.cfg`). init mounts each one over `/system_ext/{framework,lib64}/oplusex/<pkg>`. Do not change an opex: ship the patched file in `/system_ext/pipa_port/` and bind-mount its folder from `pipa_port.rc` on `oplus.opex.done=1` (step 5d).
- **`dump.erofs --ls --path=<missing>` returns exit code 0.** Check its output for "read inode failed".
- **Package cache between two builds with the same `ro.pipa.port.layer`:** a dirty flash keeps Android's parsed
  manifest of a changed system APK. Give each step a new layer (`set_layer`), or clear
  `/data/system/package_cache/` and reboot.
- **App logs are muted on this ROM** (`persist.sys.assert.panic=false`, step 4h). For debugging set it to `true` and
  restart the app; set it back to `false` after.
- **Live APK test by bind mount:** remount the bind read-only (`busybox mount -o remount,bind,ro <target>`), else
  artd fails to compile the app (it tries to write the oat next to the APK).
- **Xiaomi thermal scene:** `mi_thermald` reads `/sys/devices/virtual/thermal/thermal_message/sconfig`; step 5l
  writes the game profile (`GAME_THERMAL_SCENE`). The active profile is in `/data/vendor/thermal/decrypt.txt`.
- **Bootloader "Device does not support slots":** `fastboot reboot bootloader` fixes it (`flash_super.sh` does it).
- **SELinux compile test:** `maintainer/sepolicy/secil_test.sh <system_ext rules> <vendor rules>` on the device.
- **KernelSU modules (SukiSU Nova; same for SukiSU 4.3):** script modules and `system.prop` work; `system/` overlays need a metamodule.
- **Gotchas from the Dolby work (tester zip beta8, never released; in v9):**
  - Live-test a persistent priv-app or a static overlay without a build: bind-mount the new APK over the ROM file
    (`nsenter -t 1 -m -- mount -o bind ...`, keep the file label), `rm -rf /data/system/package_cache/*`, then
    `setprop ctl.restart zygote`. `adb install -r` refuses persistent apps. The bind ends at the next reboot.
  - Same `ro.pipa.port.layer` between two test builds = stale package cache: after the flash
    `rm /data/misc/pipa_port/pkgcache_layer` and reboot.
  - priv_app (MiSound, the helper) can never set a system property (`neverallow priv_app_all property_socket`):
    MiSound's `persist.audio.effect.device_map` stays empty; the helper keeps the per-output effect in its prefs.
  - MiSound's classes3.dex (added by the porter) holds stock `android.media.audiofx.AudioEffectCenter` and the effect
    presenters; they pick a default effect at BOOT_COMPLETED and on device broadcasts. The helper stores an effect
    only when MiSound is in the foreground (helper 1.6).
  - COUI preference lists show the children of a hidden `PreferenceCategory`; to hide ColorOS controls, leave them
    out of the overlay XML, but keep keys that a controller needs (`key_mss_spatial_render`, else Settings crashes).
  - A changed `vendor/etc/dolby/dax-default.xml` makes DMS rebuild `/data/vendor/dolby/dax_sqlite3.db` once (Dolby
    settings and the GEQ go back to default; the DB `signature` row is the xml md5).
  - Dolby tuning measurements: use pink noise, not sweeps (profile Dynamic has a leveler and adaptive EQ).
- **Run smali and baksmali with `-j 1`.** With threads, the dex layout changes on each run (same code, other md5).
- Do not kill `system_server` to apply framework changes (it causes a warm-reset crash). Reboot.
- **Smoothness:** measure with `maintainer/perfetto/traced_heavy.sh <label>` (FrameTimeline), not only gfxinfo. Wait
  60 s after unlock and do 2 runs or more. `input tap` goes around the kernel input handlers; use real touch through
  `maintainer/kgest`.
- **Memory values belong to OPPO's scripts.** Do not let a Qualcomm or porter script write zram, swappiness or
  `watermark_scale_factor`. They raced with OPPO's `init.oplus.nandswap.sh`. Layer 6t removes the porter `mm-sys.sh`.
- **Live zram changes with `swapoff` distort test results.** Compare zram settings with reboots.
- **Port OTA (since v10; Pipa Helper > System > Updates, steps 9c-9e and 9h).** `latest.json` at the repository root
  names only public releases (SourceForge `Releases/`); test builds go to testers by hand, never by OTA. update_engine
  accepts only payloads signed with the port key (`otacerts.zip`, step 9c). A delta installs only on the exact build
  that it was made from (error 20 otherwise): keep `port-work/<tag>/img` of each published build, and never rebuild it
  (each build gets new EROFS UUIDs). The release boot image must have the first-stage `snapuserd` ramdisk ("-su"
  image). After the Virtual A/B merge the old slot does not boot: going back needs a PC flash.
- **`flash_kernel.sh` can stop with "GetVar Variable Not found".** It writes nothing. Reboot to Android and flash again
  from adb.
- **OPPO kernel code under `CONFIG_DRM_MSM` does not run on pipa.** `CONFIG_DRM_MSM` is unset and
  `msm_drm_register_client` is a stub. Use `mi_drm` (`drm_notifier_mi.h`, `CONFIG_DRM`).
- **Host OpenSSL 4 breaks the kernel build** (`extract-cert`: `undefined symbol: ENGINE_...`). OpenSSL 4 has no ENGINE
  API. Install the `openssl-3` compat package; `build_walt.sh` then builds the host tools against it.
