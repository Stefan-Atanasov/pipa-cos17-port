# Architecture

This document tells how the port is put together. It is a reference: each section gives the source files in this
repository. For the build procedure, refer to [BUILD.md](BUILD.md).

State: public release **v13** (2026-12-18, PC package + over the air) = `port.sh` default run on donor C.09 (last active step ds, build pt242, kernel walt-hi20b). Previous: v12.5 (dr, pt240, walt-hi20b), v12.4 (dq, pt238, walt-hi20b), v12.3 (dn, pt234, walt-hi20b), v12.2 (dk, pt230, walt-hi20b), v12.1 (dj, pt228, walt-hi20a), v12 (da, pt220, walt-hi19x). Older: [CHANGELOG.md](CHANGELOG.md).

## 1. Partitions

| Part | Contents | Source |
|---|---|---|
| Firmware | Bootloader, modem, DSP, `vendor_boot`, `dtbo`, `vbmeta*` | beta4 release, not changed |
| Kernel (`boot`) | Own kernel `walt-hi9` (v9). beta6 had `walt-r8kpm`. | [KERNEL.md](KERNEL.md) |
| `vendor`, `odm` | pipa device side | beta4 `super` (slot B), pinned by md5, with the step edits in section 2.3 |
| `system` (with the donor `my_*` partitions as folders), `system_ext`, `product` | ColorOS 17 | Donor OPD2515 `17.0.1.201(CN01)` (C.09, since v11; v10.x: C.07 `17.0.0.104(CN01)`), with the step edits in section 2 |

- `super.img` has 5 partitions in each slot: `system`, `system_ext`, `product`, `vendor`, `odm` (`port.sh`,
  `lpmake --virtual-ab`, group `qti_dynamic_partitions_<slot>` = 9126805504 bytes).
- `port.sh` extracts each donor `my_*.img` into its mount point folder `system/my_*`. The folders are
  `my_product`, `my_manifest`, `my_stock`, `my_region`, `my_heytap`, `my_bigball`, `my_carrier` and `my_engineering`.
- All content is in slot B. The `_a` partitions of `super` are empty (size 0).
- The beta4 `vbmeta.img` has the flags 3 (verity off, verification off). Thus the images need no signature.
- `port.sh` checks the md5 of `vendor_b.img` (`b601a907…`) and `odm_b.img` (`8e25ab23…`) before it extracts them
  (`VENDOR_MD5`, `ODM_MD5` in `port.sh`).

## 2. ROM build

### 2.1 Pipeline

`maintainer/port/port.sh` makes `super.img` in one tree:

1. Preflight: tools, inputs, md5 of the pinned images, free space (`--check` does only this).
2. Extract the donor `system`, `system_ext`, `product`, the `my_*` images, and the pinned beta4 `vendor` and `odm`.
3. Run the steps `maintainer/port/steps/NN-<step>-<name>.sh` in the order of `NN`. Each step is a separate `sh`
   process with `set -eu`. A step that fails stops the run and keeps the tree.
4. Check the SELinux labels of all files (`maintainer/tree_manifest.py`).
5. Make one image for each partition (`mkfs.erofs -zlz4hc -C65536 -T0`) and `super.img` (`lpmake`).

The helper functions for the steps are in `maintainer/port/lib.sh` (`replace_once`, `need_grep`, `forbid_grep`,
`set_layer`). A step writes a file with `cat new > old`. This keeps the owner, the mode and the SELinux label.

Donor patches find their target by a pattern, not by an offset. A pattern that is not found stops the step. Refer
to [REBASE.md](REBASE.md).

### 2.2 Which steps run

- Without options, `port.sh` runs all step files.
- Three steps are optional. They do nothing unless you set their variable:

| Step | Variable | Function |
|---|---|---|
| 2u | `PORT_WITH_2U=1` | SukiSU manager as a preload. Not used: KernelSU finds its manager only in `/data/app`. 2w replaces it. |
| 3k | `PORT_ODM_C06=1` | The OPPO interconnect stack in `odm` from C.06. Built, not tested. Refer to `maintainer/port/NOTES-3k-odm-c06.md`. |
| 3x | `PORT_NOENCRYPT=1` | `/data` without encryption, for Linux dual boot (`beta6-noenc`). Experimental. |

- Thus the last step that changes the default build is dq (v12.4, pt238; v12.3 = dn, pt234; v12.2 = dk, pt230; v12.1 = dj, pt228; v12 = da, pt220; v11 = b8, pt204; v10.4 = a9, pt195; v10.3 = a4, pt192; v10.2 ended at 9y, pt189; v10.1 ended at 9w, pt183; the first v10.1 build pt181 ended at 9v; v10 ended at 9u, pt180; v9 ended at 7x, beta6 at 3w). The table in
  section 2.3 ends at 7x. For the later steps, read the header comment of each file in `maintainer/port/steps/`. Since pt28 (2026-11-03) the donor was C.07 (17.0.0.104); since pt196 (2026-12-02, v11) it is C.09 (17.0.1.201), see [REBASE.md](REBASE.md).
- `--until <step>` stops after that step. Example: `--until 3h` gives the 3h content.
- The property `ro.pipa.port.layer` (in `system_ext/etc/build.prop`) gives the last step that called `set_layer`.
  Steps 3u, 3v and 3w do not call it. Thus beta6 shows `3t`. When this value changes, `early.sh` clears the package
  cache.

### 2.3 Steps

Before `port.sh`, each layer was a script `archive/old-layer-chain/build_beta5_<step>.sh`. It read the images of the previous
layer and wrote `port-work/<tag>-<step>/`. `archive/old-layer-chain/build_port.sh` ran them in sequence. These scripts stay in the
repository as history and as a test path for one fix. New fixes are step files only (from 3k on). The column
"Script" gives the old layer script.

| Step | Script | Contents |
|---|---|---|
| base | `build_beta5.sh` | Donor `system`, `system_ext`, `product` and the port edits in `maintainer/c06-vs-beta4/PORT-EDITS.tsv` (face unlock, OppoCamera, MiSound, media profiles, power profile, the beta4 boot-hang libraries, CIL rules). |
| baked | `build_beta5_baked.sh` | Files of the older module: panel colour (QDCM), audio curves, brightness table, patched `oplus-services.jar`. |
| 1c | `build_beta5_1c.sh` | GNSS service off, pen sysfs permissions (`vendor` ueventd). |
| 2a | `build_beta5_2a.sh` | Old FaceUnlock app and AOD removed. |
| 2b | `build_beta5_2b.sh` | Keyboard drain patch (`vendor` `xiaomi-keyboard`), pen sysfs init file. |
| 2c | `build_beta5_2c.sh` | Interconnect SELinux rule, native pen 120 Hz lock. |
| 2d | `build_beta5_2d.sh` | pipa helper app (first form). |
| 2e | `build_beta5_2e.sh` | `pipa_port` service and SELinux domain in the ROM, boot rotation and logo, helper app. |
| 2f | `build_beta5_2f.sh` | Pen button and pen message fixes. |
| 2g | `build_beta5_2g.sh` | AudioX retry loop off (sysconfig). |
| 2h | `build_beta5_2h.sh` | Null guards in the OPPO gpuservice extension (necessary with the own kernel). |
| 2i | `build_beta5_2i.sh` | SELinux labels and rules for the UI First kernel nodes (`maintainer/uifirst-policy/`). |
| 2j | `build_beta5_2j.sh` | Keyboard guard (idle drain), `loc_sys_service` off, Perfetto works (no vsock relay). |
| 2k | `build_beta5_2k.sh` | Charger shim reports the battery as genuine. |
| 2l | `build_beta5_2l.sh` | SurfaceFlinger off the little CPU cores, SurfaceFlinger timing in `product/etc/build.prop`. |
| 2m | `build_beta5_2m.sh` | SurfaceFlinger layer caching off (screen glitches). |
| 2n | `build_beta5_2n.sh` | system_server animation threads as UX, UI apps fully compiled. |
| 2o | removed 2026-11-14 | Was: all app-wide `refresh_rate_config` rules at 120 Hz in Auto and 120 Hz modes. Replaced by 6r (stock OPPO rules). |
| 2p | `build_beta5_2p.sh` | Pen battery in the ColorOS live alert: OPPO IPeManager patched in place (`maintainer/ipe-fluid/patch_ipemanager.py`), `pipa_port` `PEN_FLUID`, helper without its own pill. |
| 2q | `build_beta5_2q.sh` | `pipa_port` loop with shell builtins (idle CPU 14.7 → 2.3 % of a core), smoothness defaults once for each install, package-cache reset for each layer, OIFace cpusets, nandswap duplicate guard. |
| 2r | `build_beta5_2r.sh` | `pipa_port` `KSWAPD_NO_PRIME` (kswapd on CPUs 0-6), pen "connected" once at boot. |
| 2s | `build_beta5_2s.sh` | `pipa_port` `ANIM_TIER` (launcher animation tier, default 3) and the helper Quick Settings tile "Animations". |
| 2t | `build_beta5_2t.sh` | `sget` reads settings with `settings get` into a file; a failed read keeps the animation tier. |
| 2u | `build_beta5_2u.sh` | Optional (section 2.2). SukiSU manager 4.2.1-r1 as a removable preload. Not released. |
| 2v | `build_beta5_2v.sh` | First-boot defaults (animation blur off, on-screen keyboard on), face preview rotation from `cmd display get-displays`. Public beta5. |
| 2w | `build_beta5_2w.sh` | `oplus-services.jar` without the knuckle sensor (idle drain). The SukiSU manager installs once on the first boot (`KSU_MANAGER`). |
| 2x | `build_beta5_2x.sh` | `surfaceflinger` does not wait for OPPO display HALs (Game Filter froze the screen). |
| 2z | `build_beta5_2z.sh` | Panel goes to 60 Hz when idle (`oplus_vrr_config.json`). |
| 3a | `build_beta5_3a.sh` | `CryptoEngShim` (software `ICryptoeng`): privacy password and app lock work. |
| 3b | `build_beta5_3b.sh` | SystemUI keeps the idle 60 Hz after a screen-off (OTI pause with auto-resume). |
| 3c | `build_beta5_3c.sh` | Interconnect to the phone: SELinux rules, two virtual SIM slots. |
| 3d | `build_beta5_3d.sh` | AIDL virtual modem in `odm` (calls on the pad). |
| 3e | `build_beta5_3e.sh` | Echo reference in the non-VoIP mixer paths (`vendor`). No measured effect. |
| 3f | `build_beta5_3f.sh` | Game Filter and colour enhancement as a colour matrix (`maintainer/gamefilter/`), face eye guard (`LD_PRELOAD` of `libpipa_eyeguard.so`), Eye Protect Bedtime patch, `pipa_port` enforcing (`maintainer/sepolicy/pipa_port_enforce.py`). |
| 3g | `build_beta5_3g.sh` | `pipa_port` property-set and one-time-path rules. |
| 3h | `build_beta5_3h.sh` | `ro.surface_flinger.has_HDR_display=true` (HDR profiles and HDR output). |
| 3i | `build_beta5_3i.sh` | Wide colour. Use only with 3j: 3i alone gives composer glitches. |
| 3j | `build_beta5_3j.sh` | Composer HAL (`vendor`) skips `SET_LAYER_GENERIC_METADATA` (YouTube HDR plays). |
| 3k | step only | Optional (section 2.2). The `odm` interconnect stack from C.06 instead of C.05. |
| 3l | step only | `ro.mediaserver.64b.enable=true`: 64-bit mediaserver (video thumbnails work). |
| 3m | step only | `media.settings.xml` points to `media_profiles_kona.xml` (the first zygote64 no longer stops at boot). |
| 3n | step only | The `pipa_port` loop sleeps 1 s with the screen off: the pen is ready about 1 s after screen-on. |
| 3o | step only | `framework.jar` (`maintainer/propspoof/`): per-app device identity. Netflix sees a Pixel 6 (Widevine L1), Google Photos sees a Pixel XL. Games (since pt36) see a gaming device, so that they show their high frame rates: RedMagic Nova (NP03J) for Racing Master and PUBG (tested), the other games get the device of the crDroid `PixelPropsUtils` list (Apache-2.0). Only listed packages change; other apps see the real device. To add a game, add its package to `GAMES` in `PipaAppIdentity.java`. |
| 3p | step only | `product/etc/sysconfig/pipa-photos.xml`: the feature `com.google.android.apps.photos.NEXUS_PRELOAD`. Google Photos finds an original Pixel by this feature. |
| 3q | step only | QDCM `standard_hdr` = the Natural features with a P3 matrix (the stock HDR LUT made whites green). EDR (`oplus.software.display.enhance_brightness_with_uidimming`) off: apps got 4.9x HDR headroom without a backlight boost. |
| 3r | step only | QDCM `hal_native` (ColorOS "Standard") = the Natural matrix with a warmer white (R 1.0, G 0.99, B 0.962). |
| 3s | step only | `oplus-services.jar` (`maintainer/ambientlux/`): adaptive tone reads the continuous Xiaomi colour stream (`front_cct_strm`, lux and CCT), a stronger curve, Bedtime never cooler than adaptive, dark room locks 3600 K. |
| 3t | step only | `oplus-services.jar` (`maintainer/batterylog/`): no OplusBatteryService error line at each battery update. Log only. |
| 3u | step only | Pen dock: the service reads both dock hall sensors (`hall3`, `hall4`). Dock in at once, dock out after a second read 0.5 s later. |
| 3v | step only | The `pipa_port` main loop starts about 1 s after `sys.boot_completed` (was about 24 s). The colour restore runs in the background. |
| 3w | step only | 27 `pipa_port` SELinux rules for the face camera worker (enroll preview, face unlock). Pen back button = standard stylus second button (`keys.conf`). beta6. |
| 3x | step only | Optional (section 2.2). `vendor/etc/fstab.qcom`: `/data` without file and metadata encryption. Clean flash only. |
| 3y | step only | SELinux noise: rules and `dontaudit` for the denial loops of the bug doc (tcm socket, vendor props, OPPO scheduler nodes; Android 17 `priv_app_36`/`platform_app_36` domains). |
| 3z | step only | Charge limit and smart charging: the charger shim records the ColorOS settings, `pipa_port` stops and starts charging at the limit (`battery_charging_enabled`). |
| 4a | step only | `vendor/etc/media_codecs_c2.xml`: hardware HEVC decoder up to 4096x4096 (the O-Live wallpapers are 2500x2500). |
| 4b | step only | pipa helper 0.7: Dolby check on each audio device change and every 60 s with the screen on. |
| 4c | step only | Melody (OPPO earbuds app) from the donor `my_stock/del-app`. |
| 4d | step only | CN Google services on by default (first boot of a clean flash). |
| 4e | step only | Circle to Search: launcher and SystemUI patches (in place, signature kept), two feature files. |
| 4f | step only | Overlay `PipaContextualSearchOverlay`: the `contextual_search` service uses the Google app. |
| 4g | step only | pipa helper 0.8 = default assistant (once, when the Google app is installed); it starts Circle to Search. |
| 4h | step only | Touch log spam: `persist.sys.assert.panic=false`; no urcc HAL lookup (oplus-framework); Osense, WindowStateExtImpl and PMS log calls removed. oplus-framework is a boot jar: odrefresh compiles on the first boot. |
| 4i | step only | Screen attention (keep the screen on while you look): C.06 `odm/lib64/libaiboost.so`, `libaiboost.so` in `vendor/etc/public.libraries.txt`, AppFeature `com.aiunit.aon.is_cpu_support_only` (the NPU path crashes on SM8250). |
| 4j | step only | `persist.sys.display.enable_on_connect.external_force=true`: a USB-C monitor is enabled without the consent dialog that ColorOS does not show. |
| 4k | step only | OShare (`maintainer/oshare/patch_oshare.py`, in place, signature kept): `b0.y()` accepts the BLE peer when the TEE has no OPPO key, so tablet → OPPO phone works without the interconnect. |
| 4l | step only | No `cn.google.services` (GMS turns on Quick Share); pipa_port: Quick Share components on once (`QUICK_SHARE`), App Market updates of OShare removed at boot (`OSHARE_ROLLBACK`). |
| 4m | step only | Charge hold reads the type 5 stop field. Charger shim reads sysfs telemetry and health, writes records with `.tmp` + rename, reports failed writes, and removes a record older than the boot. |
| 4n | step only | `uifirst-policy/qos_block.cil`: QoS proc label, system_server access and ioctl allowlist. `ro.oplus.osense.uaf_qos_enable=true`. |
| 4o | step only | Own IOplusTouch V2 service maps game mode, tap, swipe, smoothness, edge, corner, IME grip and direction to Xiaomi touch modes. Rotation tested. Games-app slider test open. |
| 4p | step only | Bypass charging: the charger shim answers `setChgConfig(25)` with 1 and `getChgConfig(24)` from the record; `chg_hold` stops the battery charge (`battery_charging_enabled`=0, the charger powers the tablet) while a fresh `1+switch=1` exists, with a 15 % floor. The plug check reads `usb/present` (`usb/online` is 0 on a PC port). Hold tested; Battery-app switch test open. |
| 4q | step only | System VINTF manifest without `oplusSensor`, `urcc` and `hummingbird`: pipa has no server for them, and a declared name makes native `waitForService` clients wait for ever. Boot tested (pt30). |
| 4r | step only | Own-code HAL shims in one host (`maintainer/halshims`): `gameopt` (game key threads get sched_assist UX, always reset), `displaypanelfeature` and `misc` (donor answers, read-only), and the 4o touch shim. `gameopt` keeps the pipa vendor label `oplus_absent_service`: a second label for a name stops servicemanager at boot. Boot, registration and touch rotation tested (pt30); game test open. |
| 4t | step only | Game Eye Care (Games app): `oplus-services.jar` adds a warm, slightly darker DisplayTransformManager level (152) while the switch is on and a game is in full screen. OPPO does it in the panel (id 228), which pipa does not have. Tested live. |
| 4u | step only | Settings > About device shows the ColorOS banner card (`maintainer/aboutcard/patch_settings_otacard.py`, in place, signature kept): the card no longer needs `com.oplus.ota`, a tap on it starts nothing ("Version up to date"). `ro.build.version.oplusrom.display=17.0`. |
| 4v | step only | Circle to Search after a 600 ms hold on the gesture bar (was 800 ms): `maintainer/cts/patch_navhandle_longpress.py` changes the long-press constant of the NavigationGestureDetector copies in OplusLauncher and SystemUI. |
| 4w | step only | Bypass charging: after a charge below 15 %, the charge-current cap comes back only at 20 % (no cap/charge switching at 14/15 % under a game load). |
| 4x | step only | `persist.sys.oplus.disableCompressDedup=1`, `persist.sys.oplus.disableTurboPocket=1`: OPPO idle maintenance keeps the file defrag but skips the dedup scan and Turbo Pocket (they need OPPO-only f2fs ioctls and an OPPO UFS driver). |
| 5a | step only | `services.jar` (`maintainer/extdisplay/patch_ext_modes.sh`): external display modes without FLAG_SIZE_OVERRIDE, so a USB-C monitor can use its high refresh modes (e.g. 2560x1440@120). |
| 5b | step only | `persist.wm.debug.enforce_display_extended_mode=true` + pipa_port `EXT_DISPLAY` (`mirror_built_in_display=0` once): a USB-C monitor is an extended ColorOS screen with its own taskbar (the stock check wants 12 GB RAM). |
| 5c | step only | `oplus-services.jar` (`maintainer/flexwin/patch_float_limit.sh`): more than one floating window also with launcher animation tier 3/4. |
| 5d | step only | PC Screen Extend / Mirror (OPPO PC Connect): patched `odmf.jar` (`maintainer/odmf/patch_odmf_pcextend.sh`, no `color-format` 19 in surface decode mode) in `/system_ext/pipa_port/odmf/`; `pipa_port.rc` bind-mounts it over the signed odmf opex overlay folder. |
| 5e | step only | `oplus-services.jar` (`maintainer/extdisplay/patch_ext_density.sh`): a USB-C monitor keeps its native size; density = short side x 200 / 1440 (1440p: 200 dpi, like Windows 125 %). |
| 5f | step only | SELinux rules from a full capture (`maintainer/sepolicy/rules_5f_*.cil`): UI First hints for SurfaceFlinger, bootanim and apps, f2fs GC policy nodes for init and system_server, read-only props; dontaudit for probes. Find My Device first removed (needs OPPO RPMB/TEE); since pt57 it stays, because the ColorOS setup wizard `com.coloros.bootreg` needs its provider (without it: grey screen after a clean flash). |
| 5g | step only | Full blur at animation tier 3: app feature `com.oplus.blur.support_upgrade_anim_material_blur` (launcher dock and folders; ColorOS allows them only at tier 1-2 without it) and `debug.systemui.gaussblur_level=2` (Quick Settings blur; SystemUI has none at tier 3). Helper 0.9: two-state Animations tile (Fast = tier 3, ColorOS = tier 1). |
| 5h | step only | SELinux clean-up from the boot logs: the OPPO part of the perf HAL may mark system_server/cameraserver threads as UX (`ux_state`), frame boost for more app domains, read-only props; dontaudit for diag, probes and `noatsecure` (`maintainer/sepolicy/rules_5h_*.cil`). |
| 5i | step only | SELinux round 2 from a full capture (audit rate 2000): UI First / frame boost hints for SurfaceFlinger, bootanim, mediaserver, audioserver, cameraserver and more app domains, game service GPU reads; dontaudit for probes and third-party app probes. Bedtime: each Bedtime key is restored on its own (the old restore switched Bedtime on again). |
| 5j | step only | SELinux round 3: camera and media provider UX hints, dex2oat /data search; dontaudit for the perf HAL scene writes (pipa_port owns that node) and app emulator checks. |
| 5k | step only | Last SELinux items from an advanced capture (camera, recording, split screen, toggles). Result: 0 denials from ROM domains, apps and root. |
| 5l | step only | Xiaomi game thermal profile while a game is in the foreground: helper 1.0 (`GameKeeper`, UID importance listener, appCategory game) sets `pipa_game_fg`; pipa_port writes `mi_thermald` `sconfig` `GAME_THERMAL_SCENE` (default 20 = no CPU caps below 46 °C skin) and -1 otherwise. |
| 5m | step only | SukiSU-Ultra manager v4.3.0-r1 (41140) in `system_ext/pipa_port/SukiSU.apk` (the same level as kernel walt-r17); new layer. beta7. Replaced by the Nova manager in 7u. |
| 5n | step only | Face camera worker guard `libpipa_camguard.so` (LD_PRELOAD): no SIGABRT when the HAL retries with an ANativeWindow in a dark room; dontaudit for OPPO crash log collection. beta7. |
| 5o | step only | Last SELinux noise (dontaudit only): OPPO game service virtual device lookup, game anti-cheat /proc probes, a system app search of the Play services folder. beta7. |
| 5p | step only | OPPO game optimizer (oiface) and horae also for games that target SDK 34 (the donor policy stops at `untrusted_app_32`); Play services frame boost hint. beta7. |
| 5q | step only | OPPO game service may mark game threads as UI First (ux_task_app ioctl, the set of 5i). beta7. |
| 5r | step only | OShare versionCode 17999036 in place (`maintainer/oshare/bump_version.py`): the OPPO App Market cannot replace the patched OShare (4k). beta7. |
| 5s | optional (`PORT_MAINTAINER_ADB=1`) | Maintainer test builds only: this host's adb key in `product/etc/security/adb_keys` and USB debugging on at the first boot, for unattended clean-flash tests. `build_release.sh` refuses such an image. Never published. |
| 5t | step only | Blur entry and first-boot defaults. `maintainer/wallpapers/patch_blur_entry.py` patches Wallpapers.apk: Personalization > More > "Textured visual effects" shows at animation tier 3 (ColorOS hid it above tier 2). `service.sh` sets Visual blur (`system_material_blur_enable=1`) and Contour glow (`system_material_stroke_enable=1`) on at the first boot, and retries the SukiSU manager install every 60 s. Helper 1.1: Animations tile "Fast" = tier 3, "Slow" = tier 2. Secure keyboard off once (`SECURE_KEYBOARD_OFF`). beta7.1. |
| 5u | step only | Google apps: Play Store 84932800, Gboard 176071774, Google app 301827586 (base APK and splits from `port-inputs/apps-5u`) in `/system_ext/pipa_port/apps/<package>/`. `service.sh` installs each one time as a normal app when the installed version is older. Gboard becomes the keyboard only over Sogou or no keyboard. The Circle to Search assistant is set after the install and checked every 5 minutes until the Google app exists. SELinux: `rules_5u_system_ext.cil` (AOSP `selinux_check_access` set for `pipa_port`; `pm install <file>` failed without it, thus beta7 had no SukiSU manager after a clean flash) + dontaudit idmap2 getattr. beta7.1. |
| 5v | step only | Battery.apk (`maintainer/battery/patch_long_charge.py`, same-size dex edit, OPPO signature kept): no "Set charging limit to 80%" pop-up after each boot (the charger notify mask bits 28/29 become 0). |
| 5w | step only | Software echo canceller: `maintainer/aecshim` wrapper HAL `vendor/lib/hw/audio.primary.pipaaec.so`, chosen by `ro.hardware.audio.primary=pipaaec`; it loads the real `audio.primary.kona.so` (never renamed: the sound trigger HAL dlopens it by name) and runs WebRTC AEC3 + AGC2 on VOICE_COMMUNICATION input. Switches `persist.vendor.audio.pipa_aec`, `persist.vendor.audio.pipa_aec_gain`. |
| 5x | step only | Log causes and quiet logs: `my_product/etc/power_profile/power_profile.xml` with `cpu.*` from stock HyperOS (`maintainer/power_profile/`); `maintainer/logspam/patch_logspam.py` table 5x (UAHPerfManager native urcc calls return at once; 3 QoS scene warnings removed); `system_ext_property_contexts` for 11 empty vendor props; `rules_5x_system_ext.cil` (pipa_port sets `persist.log.tag`, audioserver reads `/proc/<system_server>`); `service.sh` `log_check` + helper 1.2 Logs tile (`persist.log.tag=I` unless global `pipa_verbose_logs=1`). |
| 5z | step only | Dolby 1:1 with HyperOS: the stock HyperOS 2 `vendor/lib{,64}/soundfx/libhwdap.so` replaces beta4's patched copy (it hid DMS errors). Inputs: `port-inputs/dolby-5z` (private). |
| 6a | step only | Measured speaker EQ (pink noise, USB mic) added to the audio optimizer of the 4 speaker tunings in `vendor/etc/dolby/dax-default.xml`; the user EQ in MiSound stays free on top. Values, graph and a standalone script for other ports: `maintainer/dolby-eq/`. `rules_6a_system_ext.cil`: priv_app reads the stock Dolby tuning-control props. |
| 6b | step only | Settings > Sound > Sound effect settings: overlay `maintainer/overlays/misound` (English) shows only the MiSound / Dolby entry. The ColorOS AudioX ("OReality") modes need OPPO effect libraries that the Xiaomi vendor does not have. |
| 6c | step only | No DSP voice wake-up: the flags `oplus.software.audio.voice_wakeup_*` and `speechassist.oneshot.support` in `my_product/etc/extension/com.oplus.oplus-feature.xml` are commented out. The "Hey Breeno" model needs the Qualcomm SVA engine (vendor uuid `68ac2d41-...`), which pipa's sound trigger does not have: the audio HAL crashed in a loop. |
| 6e | step only | Bluetooth audio sharing to two headphones: `ro.oplus.audio.support.audio_sharing=true` (BUGS 90). |
| 6f | step only | Device name "Xiaomi Pad 6" (`ro.vendor.oplus.market.name`), not the donor name (BUGS 92). |
| 6g | step only | `ro.density.screenzoom=310,340,370,410,450`. Note: the tablet Display size page shows only Small/Standard (stock); no Large step (BUGS 93). |
| 6h | step only | `vendor.display.vds_allow_hwc=1` for Miracast (BUGS 80; not enough alone: SF `debug.sf.enable_hwc_vds` is still 0). |
| 6i | step only | Passive USB-C earphones: framework overlay `config_useDevInputEventForAudioJack` (BUGS 88). |
| 6j | step only | Wi-Fi ini `gEnableForceTargetAssert=1` (as stock; does not fix B1). |
| 6k | step only | Keyboard cover fold: xiaomi-keyboard checks `/proc/nanokbd`; needs kernel walt-r20 (BUGS 95). |
| 6l | step only | Keyboard polish: fold angle 45-185, Super key = all apps (oplus-services dex edit), on-screen keyboard default (BUGS 96). |
| 6m | step only | Values ColorOS reads that only OPPO odm/vendor set: English market name, screen size 11.0", fstrim enhance, compensate dexopt, touchpad two-finger and 5 GHz hotspot features (feature audit). |
| 6n | step only | Hide Settings > System navigation > "Digital assistant from Google" (corner swipe; cannot work next to Circle to Search; in-place Settings dex edit) (BUGS 98). Off since 7s (moved to `port/drafts`). |
| 6o | step only | "Never" in Display > Auto screen off (feature + app feature). |
| 6p | step only | Remove the beta4 porter launcher overlay (150 dp side margins); OPPO tablet values 80/102 dp apply (BUGS 94). |
| 7g | step only | Default density 370 -> 410 (system + my_product `ro.sf.lcd_density`; 6g screenzoom re-centred 350,380,410,430,450): same physical UI size as OnePlus Pad 3 / Pad 2 Pro (420 at ~315 ppi). User 2026-11-16. |
| 6q | step only | Hide the OTG connection switch (no OPPO charger HAL; USB host works by Type-C role): app feature `com.android.systemui.otg_auto_close_alarm_disable` (BUGS 100). |
| 6r | step only | Stock OPPO refresh: donor `refresh_rate_config.xml` rules + a 144 Hz 5th column on app-wide rules (Settings > High > FPS Max 144 and the per-app "Supported apps" switches work); `oplus_vrr_config.json` touch_idle `darkmode_enable: true` (LCD: panel idles to 60 Hz in dark mode too). BUGS 110/109/36. |
| 6s | step only | ColorOS HWUI split as on stock OPPO: vendor build.prop `ro.oplus.display.enable_skiavk=true`, porter's forced `debug.hwui.renderer=skiavk` + `ro.hwui.use_vulkan=true` commented: Vulkan for launcher/SystemUI/camera/wallpapers, OpenGL for apps (BUGS 109). |
| 6t | step only | Memory as on stock OPPO tablets (BUGS 89, 99): the porter's zram and loop swap script is removed, so the OPPO `init.oplus.nandswap.sh` runs again (zram 5632 MB zstd on pipa). The Qualcomm post-boot memory writes are removed. The OPPO lmkd thresholds are 700/1000/1200 MB. Needs kernel walt-r23. |
| 6u | step only | 3 kswapd threads at `boot_completed` (OPPO multi kswapd, fewer direct reclaim stalls). Pen input is on only while a BT pen is connected (`PEN_BT_ONLY`, BUGS 89, 99, 111). |
| 6v | step only | Remove `nandswap_dedup` from `pipa_port`. OPPO `init.oplus.nandswap.sh` (6t) does not attach extra swap areas, so the dedup is not necessary (BUGS 89). |
| 6w | step only | SELinux rules for stock OPPO functions that were blocked: the OPPO perf HAL pauses hybridswapd during app launches and reads `/proc/oplus_healthinfo`; the OPPO nandswap script may change the hybridswap nodes (audit 2026-11-15). |
| 7a | step only | `vm_swappiness` 100 (and hybridswapd swappiness 100) on a pipa with more than 6 GB RAM, instead of the OPPO value 200. A/B test: same smoothness as 60, best app retention (BUGS 118). |
| 7c | step only | Game Space (`com.oplus.games`) 10.44.6 instead of the donor 10.40.22. Same OPPO signing certificate. The step stops if the donor has another `OplusGames.apk`. Input: `blobs/OplusGames-10.44.6.apk`. |
| 7e | step only | The OPPO perf HAL works as the UI First scene engine, as on stock OPPO: SELinux labels for the 4.19 boost sysctls and rules for the scene, boost and `frame_rate` nodes (BUGS 113). |
| 7h | step only | Camera RAW10 and RAW12 buffers (GCam HDR+) work again: `libgrallocutils.so` from PixelOS replaces the beta4 copy. The beta4 copy treated RAW10 and RAW12 as Qualcomm custom formats and the allocation failed (BUGS 121). |
| 7i | step only | Fixed network location provider: the OPPO NLP `com.oplus.location`, as on stock. A static RRO sets `config_enableNetworkLocationOverlay` to false. This ends the random choice between GMS NLP and OPPO NLP after an update (BUGS 101). |
| 7j | step only | No "High-risk app" block page for sideloaded APKs: app feature `com.oplus.packageinstaller.skip_appdetail=true`, and the phonemanager `AutoTestScanApksService` is disabled. The installer shows its plain Install button. There is no install-time virus verdict (BUGS 126). |
| 7k | step only | Landscape home screen on the 16:10 panel: static RRO `com.port.pipa.overlay.launchergrid` (`workspaceTopPercentage`, side padding 130 dp). The page indicator does not touch the labels and the dock (BUGS 125). |
| 7l | step only | Update guard for all patched apps: `android:versionCode` is raised in place, so an App Market or SOTA update does not replace the patched app. `service.sh` `PATCHED_ROLLBACK` removes a `/data` update of these packages at boot (BUGS 127). |
| 7m | step only | Settings > Display size has Small, Standard and Large (in place dex edit of the Settings compact-window checks). `ro.density.screenzoom` gives Small, Standard and Large = 340, 370, 410 (BUGS 93). |
| 7n | step only | SELinux rules for the SOTA data folder `/data/cota` (`priv_app` and `data_cota_file`) from the donor vendor policy, added to `system_ext` because the Xiaomi vendor does not have them (BUGS 127). |
| 7o | step only | Live Clock (photo frame clock) styles: the donor `_lvy` styles are copied to `_sw600dp` in `my_product`, because the Wallpapers app looks for `_sw600dp` on a non-OPPO tablet (BUGS 107). |
| 7p | step only | The lock screen to home clock animation ("one shot") also works at the Fast animation tier 3: in place dex edits in OplusLauncher, SystemUI and the KeyguardPersonalityClocks plugin. |
| 7q | step only | Animation tier 3 from the first boot: `persist.sys.oplus.anim_level=3` in `system_ext/etc/build.prop`. SystemUI reads the property only at its start, so it ran tier 1 after a clean flash until the next reboot. |
| 7r | step only | Face unlock works again after the PIN once it was locked out: `facehal-rs` accepts a HardwareAuthToken timestamp up to 65535 ms in the future (was 5000 ms; the pipa gatekeeper clock runs about 5.8 s ahead) (BUGS 132). |
| 7s | step only | Helper 2.0 assistant: gesture bar long press starts Circle to Search, corner swipe starts the Gemini app. The SystemUI `isAssistantAvailable` checks are patched. Step 6n is off: the Settings corner swipe switch shows again (BUGS 98, 49). |
| 7t | step only | Miracast and Screencast: `debug.sf.enable_hwc_vds` 0 -> 1 in `system/build.prop`. SurfaceFlinger composes the WFD virtual display with HWC, and the picture has no green and red lines (BUGS 80). |
| 7u | step only | SukiSU Nova manager v3.0.0 (`com.sukisu.nova`, 35000) in `system_ext/pipa_port/SukiSU.apk` for kernel walt-hi9. `service.sh` installs it one time and removes an old `com.sukisu.ultra` manager. |
| 7v | step only | Gboard becomes the default keyboard only after the setup wizard ends (`gboard_default()` in `service.sh`), because OPPO put Sogou back during the wizard (BUGS 135). |
| 7w | step only | Helper 2.1: every MiSound switch also writes effect parameter 25, so the MiSound page shows Dolby again after a clean flash (BUGS 136). |
| 7x | step only | Helper 2.2: Quick Settings tile "Live blur" (global `pipa_live_blur`, default off). Live blur re-blurs the shade 60 times a second, but it costs more janky frames than the stock static blur. Reboot to apply. |
| 7y | step only | Helper 2.3, no audio dropout on a volume step or when the sound settings open. |
| 7z | step only | MiSound without the beta4 "PipaFxEnabler" thread. |
| 8a | step only | Helper 2.4, a tap on an effect in MiSound is never undone. |
| 8b | step only | Face enrollment preview upright from the first frame, also after a flip. |
| 8d | step only | Offline charging animation. Charger mode starts the charger service again, as on stock HyperOS, instead of OPPO's QuickBoot. |
| 8e | step only | Xiaomi Smart Pen buttons, one press = one action, near and away from the screen. |
| 8f | step only | Offline charging animation, part 2. 8d alone did nothing (pt133 test: Mi logo). |
| 8g | step only | Device identity per game, chosen by the user in Pipa Helper > Games. |
| 8h | step only | Pipa Helper app round 2 (user review): Effects page (animation style -> service anim_check reads global pipa_anim_level; animation speed; visual blur, contour glow, live/window/animation blur; Apply = global pipa_fx_restart -> service restarts SystemUI + launcher), Games (performance profile = global pipa_game_scene 20/13/10/0; identity list of all apps), Keyboard > Super key (BUGS 155: global pipa_kb_super -> ... |
| 8i | step only | Qualcomm SurfaceFlinger extension on, as stock HyperOS. Replaces 7t. |
| 8j | step only | services.jar patch (`maintainer/services/patch_back_wfd.sh`): back from the left edge in two-pane Settings with the search keyboard open no longer closes all of Settings (BUGS 157), plus the WFD fix in the same jar. |
| 8k | step only | MediaRecorder with AAC audio failed in every app ("prepare failed"; GCam 8.8 video: StagefrightRecorder "Failed to create audio encoder", ACodec "Unexpected nullptr for codec information"). |
| 8m | step only | ColorOS SAU app updates (built-in OPPO apps such as MSP com.heytap.htms, which the OPPO account needs at >= 2.1.4; the ROM has 1.11.7). |
| 8n | step only | Pipa Helper 2.6 > System > "Optimise apps". The helper sets global pipa_dexopt = 1; the pipa_port service (dexopt_check) runs ART's background dexopt job once (`pm bg-dexopt-job`, the stock job of the idle + charging maintenance window), sets 2 while it runs, 0 after, and pipa_dexopt_last = end time. |
| 8o | step only | MSP (com.heytap.htms, "HeyTap mobile services") 1.11.7 -> 2.3.0. |
| 8p | step only | Event-driven log capture, no idle cost. * port-rom/pipa_port.rc: init property triggers start the oneshot service pipa_b1_cap (domain pipa_port): sys.oplus.wifi.coldreset=1 (ColorOS asks for a cold reset after a failed Wi-Fi switch), sys.oplus.wifi.trace=1 (ColorOS "framework stuck"), Wi-Fi HAL / wificond restarting, and sys.pipa.b1capture=<any new value> by hand. |
| 8q | step only | Pipa Helper 2.7 "Collect logs" + Wi-Fi failure notice + Games list fix. |
| 8r | step only | Fewer refresh mode switches during interaction. |
| 8s | step only | Helper 2.8 + animation style waits for Apply. * BUGS 164 (user): the "Live blur" Quick Settings tile (7x BlurTile) is gone; the switch stays in Pipa Helper > Effects (global pipa_live_blur, read by service.sh blur_check as before). |
| 8t | step only | 32-bit apps draw again (32-bit Adreno set from stock HyperOS). |
| 8u | step only | Helper 2.9 + pen defaults for kernel walt-hi15. * Default long press 380 -> 500 ms (helper DEFAULT, pen_keys.sh PEN_DEFAULT, service.sh fallback; the kernel default is 500 too): with hi15 a press that starts with the pen away turns into a near press when the pen reaches the screen before the long press fires, so a longer long press leaves more time to bring the pen down. |
| 8v | step only | Xiaomi pen apps as on HyperOS, and the double tap to wake switch. |
| 8w | step only | Vendor lib64/libgsl.so with the Adreno 650 entry for the DRM path (patch by a dev). 5 bytes in ioctl_drm_device_getinfo_ext: the chip case 0x06010800 (Adreno 618) becomes 0x06050002 (Adreno 650, pipa) with highest bank bit 16 and UBWC 4.0 (the mainline sm8250 values). |
| 8x | step only | Settings > Battery > Battery health shows "Maximum capacity". |
| 8y | step only | Settings > Personal hotspot > AP band offers 5 GHz again. pipa's vendor Wi-Fi HAL does not support getUsableChannels (NOT_SUPPORTED), so OPPO's OplusSoftapP2pBandControl gets empty channel lists and canUseSoftap5GBand() returns false. maintainer/wifi5g/patch_softap5g.sh drops the country-list condition of OPPO's own "cannot get channel list from driver" fallback (the country reads as null here), so 5 GHz follows ... |
| 8z | step only | Helper 3.1 Quick Settings tiles as on HyperOS. * Dolby Atmos tile (DolbyTile): on = Dolby, off = the effect used before Dolby on this output (Xiaomi Sound or Original), as on HyperOS; remembered per output like a choice in MiSound (DolbyKeeper.setUserEffect). 3.1.1: the "off" effect (live-tested: Xiaomi Sound -> Dolby -> Xiaomi Sound). |
| 9a | step only | Dual Wi-Fi acceleration (two Wi-Fi networks at once), as on HyperOS. |
| 9b | step only | Collect logs adds the kernel log of the previous boot (pstore ramoops), so a spontaneous restart can be read from a tester's bundle without a su command. |
| 9c | step only | The ROM trusts our OTA key, so update_engine accepts our A/B payloads (maintainer/ota/make_payload.sh). |
| 9d | step only | "Install update" in Pipa Helper (3.4). The helper writes global pipa_ota_payload and pipa_ota = 1; the pipa_port service (service.sh ota_check, copied by step 2e) runs update_engine_client, which installs the signed A/B payload into the other slot (key: step 9c), and reports the progress in global settings. |
| 9e | step only | Virtual A/B compression (VABC) with userspace snapshots for our OTA installs. |
| 9f | step only | PUBG main thread on the prime core, as stock. The donor gameopt HAL binds a game's main thread to the last (prime) cluster (GameoptIoctl::bindMainThread, frame boost ioctl 0xc028df01); the port's gameopt shim (step 4r, halshims.jar) now does the same with the tool fbgctl (maintainer/fbgctl), once per game lease, reset with the lease. |
| 9h | step only | OTA from several mirrors, delta updates first (Pipa Helper 3.6). latest.json "ota": {"payloads": [{"from": "<build tag>"?, "offset", "size", "headers", "urls": [...]}]} (maintainer/ota/latest_ota.py). |
| 9i | step only | Settings > System & update > Google settings with the stock CN "Google Mobile Services" switch is back. |
| 9j | step only | Up to 4 floating windows (was 2; the 3rd one minimised the oldest). |
| 9l | step only | BGMI gets the PUBG MOBILE refresh rule. * system/my_product/etc/refresh_rate_config.xml (columns Auto-90-60-High120-FPSMax144, after 6r): com.pubg.imobile (BGMI, OPPO CN donor entry, not tuned for this India-only game) "3-2-2-1-4", no flags -> as com.tencent.ig: "3-1-2-1-4" disableViewOverride="true" adfr="true" (90 Hz setting: 90 instead of 60; the game's own frame-rate request wins over view votes, as for PUBG ... |
| 9m | step only | Collect logs also covers restarts. Before: logcat and dmesg live only in RAM (4 MB logd buffers = ~13 min on a busy tablet) and are lost at every restart; the previous boot left only the pstore kernel log (warm restarts only). |
| 9o | step only | The charging limit (Settings > Battery, 80 % etc.) also holds while the screen is off. pipa_port checks the limit in its loop, which runs only while the CPU is awake; screen off the tablet sleeps between the fuel gauge's 1 % wake-ups and could charge past the limit (stock OPPO checks in its kernel driver). |
| 9q | step only | Settings > Display > Screen resolution Low is removed. Step 9g (OPPO's forced-size resolution switch, pt164-pt172) moved to maintainer/port/drafts/. |
| 9r | step only | Auto refresh like the donor (OPPO Pad Mini, 120 Hz panel). The beta4 porter's refresh_rate_config.xml has defaultRateId 0-0-0-0-4: in Auto (secure oplus_customize_screen_refresh_rate 0) windows without a rule got the panel maximum (144). |
| 9s | step only | Lock screen at 144 Hz in Auto and High 120. OplusRefreshRatePolicyImpl.getKeyguardRefreshRateId() returns the config's maxrefreshsettings when it is not 0. |
| 9u | step only | Face unlock with more than one user, quiet face log, no camera provider crash in a dark room. |
| 9v | step only | OPPO's full tablet panorama (Find N / OPPO Pad multi-window) on the 8 GB pipa. |
| 9w | step only | The launcher and SystemUI have their own copies of OPPO's panorama RAM test. 9v lowered only the system_server one (oplus-services), so on pt181 system_server ran tablet panorama while * OplusLauncher (com.oplus.quickstep.panorama.a.w(), RAM rounded up to GB > 8) said "panoramic not supported": in Recents the floating windows stayed on top of the cards (reproduced with a real swipe-up-and-hold, kgest); * SystemUI ... |
| 9y | step only | Put back two donor preloads that the beta4 edit list removes as debloat (PORT-EDITS.tsv "/my_stock/del-app/KeKeThemeSpace" and "/my_stock/del-app/Music", "remove debloat"): * KeKeThemeSpace = Theme Store (com.heytap.themestore): themes, icons, fonts; Settings has 12 and the launcher 5 references to it. |
| 9z | step only | Theme Store loads its content with any OPPO account country. The China Theme Store (com.heytap.themestore 17.11.18, put back as a del-app by 9y) takes the content region from the signed-in account; with a non-China account (for example HK) it shows "region mismatch" / "No Data". maintainer/themestore/patch_region.py makes UserInfoManager.B() skip the account country (SIM / device region, as when signed out); one ... |
| a1 | step only | OPPO usage statistics and the Android ad services off. * my_stock/priv-app/DCS (com.oplus.statistics.rom): OPPO's data collection service (usage statistics upload). |
| a2 | step only | Mi Canvas (Xiaomi drawing app, com.miui.creation 3.1.7) on the first boot. |
| a3 | step only | The volume panel on the right side (user wish; ColorOS has no setting for it). |
| a4 | step only | Helper 4.0. * BUGS 231: System > External display > USB-C monitor: Extend (own desktop with a taskbar, needs a mouse) or Mirror (same picture as the tablet) = Settings.Secure mirror_built_in_display 0/1 (AOSP DisplayManager reads it when the monitor connects: unplug and plug in again; live-tested 2026-11-28). 5b still sets Extend once per install. |
| a5 | step only | Root modules stop the first start after an OTA. Repro on the maintainer tablet (NeoZygisk 2.4 + Vector 2.2 + AlwaysStrong 1.0.6.1, OTA pt189 -> pt192): the snapshot merge stalled at once (2040 of 1.1 M ops), every read of the new system hung (IO pressure full 98 %), no touch, two forced restarts froze the same way; the next start with the modules disabled merged in 131 s. service.sh (copied by step 2e): after a ... |
| a6 | step only | Theme Store "Install" loop for users who removed the store on v10.2 (removable del-app then, system app since v10.3: "not installed" for user 0 stays). service.sh (copied by step 2e) ts_existing: once per ROM layer, a known but not installed com.heytap.themestore is installed again for user 0 (`cmd package install-existing --user 0`). |
| a7 | step only | "Collect logs" bundles held only ~10 s of the main log (OPPO log spam), so a tester's pause/resume was never in it. ro.logd.size.main=16M: logd reads persist.logd.size.main, then ro.logd.size.main, then persist.logd.size (ColorOS ships 8M), so this wins over the global size; a user value for persist.logd.size.main still wins. |
| a8 | step only | Helper 4.1 + custom game identity. * Updates (user 2026-12-02: testers opened the browser downloads instead of "Install update"): "Check for updates" opens the install dialog (Install now / Release notes / Later) when an OTA exists; the PC package page only for builds that cannot install (noenc, no payload). "Install update" sits right below "Check for updates". |
| a9 | step only | A5 pauses root modules at the end of an install, but an install from v10.3 or older runs the old service without a5. early.sh (copied by step 2e, post-fs-data before zygote): a running snapuserd = merge pending; with an enabled module it pauses the modules the a5 way (ota.mods, slot "-": service.sh waits for the merge and turns them on again) and restarts once (sys.powerctl; marker ota.mods_reboot: one restart ... |
| b1 | step only | The a9 marker ota.mods_reboot ("one restart per update") now names its update in line 1: ota.slot of the install (or layer + slot). |
| b2 | step only | Two C.09 additions that need OPPO's own vendor policy and hardware. |
| b3 | step only | Floating windows go into Recents as cards at animation level 3 (BUGS 246): OplusLauncher's swipe-to-Recents animation-engine switch ignores the level (`maintainer/flexwin/patch_recents_engine.py`, same-size in-place dex patch). |
| b4 | step only | Helper 4.2 installs the SOTA APKs itself (Sota.java: PackageInstaller session, no user prompt). |
| b5 | step only | OPPO Settings shows that row only when persist.sys.oplus.sota_ver_curr has a value (SOTAVersionPreferenceController -> DeviceInfoUtils.getFormattedSOTAVersion). |
| b7 | step only | Home gesture works after a clean install (BUGS 248): `persist.sys.oplus.anim_level=3` also in `my_product/build.prop` (it loads after system_ext), so no launcher restart during the setup wizard. |
| b8 | step only | Settings shows the donor's real Android security update (`ro.build.version.security_patch` from the donor product build.prop into system + my_manifest; BUGS 249: data cannot go back to v10.x). |
| b9 | step only | Helper jobs cannot hang. - service.sh: settings/cmd/pm/am run through toybox timeout (one hung binder call blocked the main loop and with it Collect logs, OPPO app updates and the other helper requests until a restart); logs 5 min, dexopt 1 h limits; job_stale() resets a run file older than its limit + 2 min. - collect_logs.sh: logcat -t 150000 before the redact sed (100+ MB of spam text took 15+ min), own work ... |
| c1 | step only | Browser video at full rate at 120/144 Hz and Auto (BUGS 251): `ignore_emitevent: false` in `oplus_vrr_config.json`, so apps learn about OPPO touch-idle 60 Hz switches (AOSP behaviour). |
| c2 | step only | One SurfaceFlinger timing at 120/144 Hz (SF offset -2.5 ms everywhere, app 1 ms; BUGS 258: each late/early switch slipped a refresh) and `sys.oplus.cpuctl_extension=true` in `pipa_port.rc` (stock SystemUI/display/mem cpuctl groups, BUGS 257). |
| c3 | step only | OPPO touch idle `content_gap_ms` 800 -> 2000 (BUGS 259): the panel stays at 120/144 Hz for 2 s after an animation, so the next touch does not pay the 60 -> 120 switch (touch to motion 55 -> 34 ms). |
| c4 | step only | QTI perf HAL as on stock (BUGS 263): `/data/vendor/perfd` created at boot (stock init.qcom.rc lines, `default_values` removed each boot), `/dev/cpu_dma_latency` owner root (the root HAL lacked `dac_override`, every launch PM QoS lock failed), learning module AdaptLaunch + AppClassifier from the stock Xiaomi vendor, UFS resource [11,4] unsupported (no clkscale in this kernel). |
| c5 | step only | libdolphin (QTI SurfaceFlinger extension) on (BUGS 262): inert hint 0x109E in `perfboostsconfig.xml` answers its perf-ready probe (it was retrying every 1-3 s forever). Per-app features that need the AIDL perf2 HAL stay off. |
| c6 | step only | OPLUS SurfaceFlinger must not latch unfinished app buffers (BUGS 265): product build.prop `oplus.debug.sf.latch_unsignaled=0` (the AOSP latch props do not stop OPLUS SF). Before, SF's GPU composition waited in kgsl for the app's GPU job and the display commit waited for SF. |
| c7 | step only | Display composer HAL threads on the big cores (BUGS 273: validate on the little cores started most late SF runs). |
| c8 | step only | Prime core (cpu7) available while the screen is on (BUGS 271; Xiaomi post_boot parked it). |
| c9 | step only | HWUI Vulkan for every app, as on stock OPPO (`ro.hwui.use_vulkan=true`, BUGS 274). |
| d1 | step only | SurfaceFlinger stock OPPO time budget at 120/144 Hz (SF phase -5 ms, BUGS 275). |
| d2 | step only | SurfaceFlinger main thread and RenderEngine on the big cores (BUGS 276). |
| d3 | step only | SF holds device-composited frames until their earliest present time (BUGS 280). |
| d6 | step only | QTI perf HAL may write Xiaomi's thermal boost node, so launch/scroll boosts reach mi_thermald (BUGS 282). |
| d7 | step only | Charger shim answers OplusBatteryService's "Update" query with JSON (no error every second, BUGS 283). |
| d8 | step only | Call audio when the tablet answers a phone's call over Bluetooth (HFP client, libhfp struct fix, BUGS 285). |
| d9 | step only | New default look: Rich animations + live blur, set once per install (also after an update). |
| da | step only | Boot crash fixes found by device_check (Contacts preInflate, OPPO subsys at midnight, BUGS 288). |
| db | step only | Screen resolution Low back (draft 9g, BUGS 196); the 9q boot reset of the density props removed; service.sh 7m writes the display size index. |
| dc | `oplus-services.jar` | Back gesture zones scaled at Low (`patch_invalid_region.sh`, BUGS 203). |
| dd | step only | Smart Sidebar density at Low (BUGS 206). |
| de | step only | Battery > High performance mode: CPU/GPU floors (powerhint.json FIXED_PERFORMANCE + pipa_hp, BUGS 291). |
| df | step only | Pipa Helper 4.5 "Install from file" (local OTA, BUGS 289); old SukiSU Ultra manager removed at each start (BUGS 292). |
| dg | `OplusLauncher.apk` | No 1px icon path: app close icon no longer square at Low (BUGS 208). |
| dh | `Bluetooth.apk` | The tablet never sends AT+NREC=0: the phone keeps its echo canceller, no echo for iPhone callers (BUGS 294). |
| dj | `services.jar` | `getInitialDisplayDensity` scaled by base/initial size for app callers at Low: Game Turbo panel size (BUGS 296). No step di. |
| dk | `PipaFrameworkOverlay` (6i) | Screen attention: `config_defaultAttentionService` = OPPO AON (`com.aiunit.aon`) + `config_adaptive_sleep_available`; without them Android never started the attention service and the switch fell back to off (BUGS 298). |
| dl | `pipa_port` (`service.sh`, SELinux) | Custom charging limit on USB-PD fast chargers: keep 100 mA cap alongside `night_charging=1` + `battery_input_suspend=1` at stop so `pd_policy_manager_pipa` leaves fast charge (BUGS 320). |
| dm | `OplusLauncher.apk` | `RoundCornerLoader.a()` uses `min(w, h)` so landscape rotations no longer multiply cached corner radius by `1.6x` (stadium corners, BUGS 304). |
| dn | `oplus-services.jar` | Auto-brightness reads continuous `tcs3701 front_cct_strm` (33171089, 5 Hz) instead of on-change type 5, copies only `values[0]` into `float[7]` (`mIRRatio=0`), and unregisters on screen-off (BUGS 322). |
| do | `pipa_port`, `PipaHelper.apk`, SELinux | Battery report + Collect logs SELinux/ABX fix (BUGS 317), `log_check` stops fighting LSPosed `lspd` (BUGS 184), Pipa Helper 4.9 Russian UI + automatic first-boot language (BUGS 323). |
| dp | `services.jar` | Hold SurfaceFlinger display projection while `init.svc.bootanim == "running"` on display 0 (including OPPO's 60 s `OtaBootAnimGate` hold via `PipaBootAnimWatcher`): fixes Low-res 1.25× logo shift and mid-boot rotation clipping / lockscreen strip during OTA updates (BUGS 205). |
| dq | `oplus_vrr_config.json`, `service.sh`, `PipaHelper.apk` | Screen recording defaults to 60 Hz (`"virtual:com.oplus.screenrecorder": 2`, stock SD870 setting) with a Pipa Helper 4.9 Display & Effects toggle (60 Hz / 120 Hz) synced to `multi_device_reduce_refresh_rate` (BUGS 305). |
| dr | `services.jar` | Physical DPI follows the forced display size on display 0 (`DisplayContent.updateBaseDisplayMetrics`): Screen resolution Standard reports 247 ppi like the stock mode switch, so apps that size by inches (Gboard, OPPO Gallery dialogs, lock screen clock) keep the High layouts (BUGS 324). |
| ds | `my_product/overlay/PipaCornersOverlay.apk` | Status bar 32dp instead of the donor display overlay's 40dp (8.8" panel value): the overlay now has source (`maintainer/overlays/corners`, built with `--no-resource-deduping` so the sw640dp/sw755dp copies stay and beat the donor's qualified values); corner radius 46 px unchanged (BUGS 325). |
| (4o/4r) | `halshims.jar` | IOplusTouch node 26 (Game Space "Touch sampling rate"): COSA writes the rate in hex (`78` = Standard, `f0` = Ultra touch). pipa's panel has no rate control, so a rate above 120 Hz turns on the Xiaomi touch game mode (mode 0); the pen is off in that mode. |

### 2.4 Where properties go

- SurfaceFlinger and media properties must be in `product/etc/build.prop`. The pipa `vendor/build.prop` loads after
  `system` and `system_ext` and sets other values.
- Examples: 2l (SurfaceFlinger phase offsets), 3h `has_HDR_display`, 3i `has_wide_color_display`, 3l
  `ro.mediaserver.64b.enable`, 3m `media.settings.xml`.
- `ro.pipa.port.layer` is in `system_ext/etc/build.prop`.

### 2.5 Donor boot hangs

The C.06 donor waits for services that pipa does not have. Without the fixes below, the boot stops:

- `libupdateprof.qti.so` and `libtrigger-handler.so` come from beta4 (`PORT-EDITS.tsv`).
- The base step patches the IEngineer wait in `oplus-services.jar`.
- Step 2x changes the SurfaceFlinger waits for OPPO display HALs to `checkService` (`module/tools/patch_sf_waits.py`).

## 3. The `pipa_port` service

The ROM includes the port runtime. No KernelSU module is necessary.

| Path in the ROM | Source in this repository |
|---|---|
| `/system_ext/pipa_port/` | `port-rom/pipa_port/` (`service.sh`, `early.sh`, `pen_keys.sh`, `keys.conf`, `config.prop`) and proprietary files (`facehal/`, `chargershim.jar`, `xiaomi_touch_ioctl`, refer to [BLOBS.md](BLOBS.md)) |
| `/system_ext/pipa_port/cryptoeng.jar` | `maintainer/cryptoeng/` (step 3a) |
| `/system_ext/pipa_port/SukiSU.apk` | SukiSU Nova manager v3.0.0 (step 7u; step 2w started it) |
| `/system_ext/etc/init/pipa_port.rc` | `port-rom/pipa_port.rc` |

### 3.1 Start sequence (`pipa_port.rc`)

1. `post-fs-data`: init makes `/data/misc/pipa_port`, runs `early.sh` and starts `pipa_subsys0` and `pipa_subsys1`
   (virtual modem HALs for the interconnect). It sets `persist.radio.multisim.config=dsds` and
   `persist.vendor.radio.virtualcomm=1`.
2. `early.sh` clears the package cache when `ro.pipa.port.layer` changes, makes the OIFace cpusets and removes
   extra nandswap files.
3. `sys.boot_completed=1`: init starts `pipa_port` (`service.sh`). The main loop runs once each second (screen on).

All three services run as root in the SELinux domain `pipa_port`.

### 3.2 Files on the tablet

| Path | Contents |
|---|---|
| `/data/misc/pipa_port/` | State (colour mode, adaptive and Bedtime state, one-time markers, the face HAL copy). |
| `/data/misc/pipa_port/config.prop` | User settings (root). Reboot after a change. A root shell reads this file: put only trusted content in it. |
| `/data/local/tmp/pipa_port.log` | Service log. Also `pipa_pen.log`, `chargershim.log`, `cryptoeng.log`, `facehal.log`. |

The face HAL runs from a copy in `/data/misc/pipa_port/facehal`, because of the linker namespaces.

### 3.3 Switches in `config.prop`

Each switch is 1 (on) or 0 (off). The defaults are in `port-rom/pipa_port/config.prop`.

| Switch | Default | Function |
|---|---|---|
| `FACE_HAL` | 1 | Start the face unlock HAL as root and start it again if it stops. |
| `CHARGER_SHIM` | 1 | Give ColorOS an OPPO charger HAL that reads the Qualcomm power supply nodes. |
| `CRYPTOENG` | 1 | Start the `ICryptoeng` shim (privacy password, app lock). |
| `PEN_WAKE` | 1 | Enable the pen in the touch driver after each screen-on. |
| `PEN_KEYS` | 1 | Map the pen buttons to actions (`keys.conf`). |
| `PEN_WATCH` | 1 | Tell ColorOS that a pen is connected. Lock 120 Hz while the pen is out of the dock. Read the dock sensors. |
| `PEN_FLUID` | 1 | Show the pen battery in the ColorOS live alert (patched IPeManager). |
| `COLOR_MODE_RESTORE` | 1 | Set the colour mode again after ColorOS resets it at boot. |
| `ADAPTIVE_RESTORE` | 1 | Set adaptive colour and Bedtime mode again after boot. |
| `BLUR_DEFAULT` | 1 | Set animation blur off if the user did not set it. |
| `STYLUS_BUTTONS_DEFAULT` | 1 | Merge the pen buttons into drawing apps if the user did not set it. |
| `SMOOTH_DEFAULT` | 1 | One time for each install: window blur, material blur and animation blur off; on-screen keyboard with a hardware keyboard on. |
| `HELPER_GRANTS` | 1 | Give the helper app its notification and overlay permissions. |
| `KSU_MANAGER` | 1 | Install the SukiSU Nova manager one time as a normal app (KernelSU finds it only in `/data/app`). |
| `KB_EVENT_LINK` | 1 | Link `/dev/input/event12` to the keyboard case while it is attached. |
| `KEYBOARD_GUARD` | 1 | Run `xiaomi-keyboard` only while the keyboard case is connected. |
| `SF_BIG_CORES` | 1 | Set the UI First scene that keeps SurfaceFlinger and RenderEngine off the little cores. |
| `SYSTEM_UX` | 1 | Mark the system_server threads `android.anim`, `android.display` and `android.ui` as UX. |
| `KSWAPD_NO_PRIME` | 1 | Keep kswapd (memory reclaim) off the prime core. |
| `ANIM_TIER` | 1 | Set the launcher animation tier (`persist.sys.oplus.anim_level`) from `ANIM_LEVEL` (default 3; override in `/data/misc/pipa_port/config.prop`, no tile since helper 1.9). A change restarts the launcher. |
| `ANIM_LEVEL` | 3 | The default animation tier (a value, not a switch). |
| `SPEED_COMPILE` | 1 | Compile SystemUI, Settings, the Wi-Fi page and the launcher fully, one time for each ROM build (180 s after boot). `SPEED_APPS` changes the list. |
| `LID_SYNC` | 0 | Magnetic case sync. The helper app does this. |

### 3.4 Rules for scripts in the service

- Give `input`, `am`, `settings` and `pm` the input `/dev/null`. Do not use pipes with these tools: in the
  `pipa_port` domain, system_server cannot use the pipe and the call fails.
- To read a setting, use `sget` (`service.sh`). It writes the value to a file.
- Test each new command in the domain: `su -c 'runcon u:r:pipa_port:s0 <command>'`. Write the output to a file.
- Code that the service starts runs in the `pipa_port` domain. It needs rules in `pipa_port_rules.cil` (section 5).

## 4. The pipa helper app

`com.port.pipa.helper` (version 3.7 in v10) is a persistent privileged system app. The source is in `helper/`.

| Part | Function |
|---|---|
| `DolbyKeeper` | Keeps the Dolby and MiSound effects on the output mix (event driven, no polling). Selects the stock Dolby tuning per output and volume. Remembers the effect the user picks in MiSound per output (speaker, Bluetooth, wired, USB) and applies it when the output changes; automatic changes by MiSound are undone. |
| `PenKeeper`, `PenPill` | Low pen battery notification (15 %). The pen pill shows only when `pipa_pen_fluid` is 0. |
| `LidKeeper` | Sets the "lock with cover" switch (`lid_behavior`). |
| `LogTile`, `DolbyTile`, `HotspotTile`, `ExtraDimTile` | Quick Settings tiles "Logs", "Dolby Atmos" and "Hotspot" (helper 3.1, step 8z) and "Extra dim" (helper 3.2). The "Live blur" tile (step 7x) was removed in helper 2.8 (step 8s). The "Animations" tile was removed in helper 1.9. Pipa Helper > Effects sets the animation style; override: `ANIM_LEVEL` in `/data/misc/pipa_port/config.prop`. |
| `UpdateJob` | Pipa Helper > System > Updates (helper 3.3 and later, steps 9c-9e and 9h): reads `latest.json` of the public repository, compares its build with the installed build, and asks the `pipa_port` service to install the A/B payload (delta first, then full) into the other slot. |
| `LogsKeeper` | Pipa Helper > System > Collect logs (step 8q; 9b and 9m add the previous boot and a persistent error log). |
| Assistant service | Voice interaction service: gesture bar long press starts Circle to Search, corner swipe starts Gemini (step 7s). |
| `BootReceiver` | Starts the keepers after boot. |

- Path: `/system/priv-app/PipaHelper`, with `privapp-permissions-pipa-helper.xml` (`WRITE_SECURE_SETTINGS`).
- Build: `helper/build.sh` (aapt2, javac, d8, zipalign, apksigner; no Gradle). Output: `helper/out/PipaHelper.apk`.
  Step 2e needs this file.
- Signing: the helper has its own key (`helper/keys/`, not in this repository), not the platform key. An update must
  have the same key. You cannot update a persistent system app with `adb install`.

## 5. SELinux

- The ROM is enforcing.
- The domain `pipa_port` is declared in `system_ext_sepolicy.cil` (and `_debug.cil`) by step 2e. It is enforcing
  since step 3f. Steps 3g and 3w add rules.
- Rule sources:

| Rules | Source | Step |
|---|---|---|
| `pipa_port` domain | `maintainer/sepolicy/pipa_port_rules.cil` | 3f, 3g, 3w |
| UI First kernel nodes | `maintainer/uifirst-policy/sa_block.cil` | 2i |
| beta4 "pipa port" block (service finds, a TEE rule) | `PORT-EDITS.tsv` | base |
| Interconnect (`ISubsysRadio`, `system_app` and `hal_radio_default`) | step files | 2c, 3c, 3d |

- SELinux denials are in logcat (tag `auditd`) and `dmesg`: the kernel has `CONFIG_AUDIT=y`. The default audit rate
  drops most denials. For a capture, set `persist.logd.audit.rate` to 2000 and reboot.
- init checks property sets in user space. For a permissive domain, it logs nothing. Thus test property-set rules
  with a boot in enforcing mode.
- Before you build a policy change, compile it on the tablet with `/system/bin/secilc` and the eight policy inputs.
  A non-zero exit means an error.

WARNING: Do not use a live `ksud sepolicy patch` on kernel `walt-r8kpm`. It stopped the kernel (watchdog reset). Test
rules with `secilc` and a ROM build.

## 6. Kernel parts that the ROM uses

| Kernel feature | Used by |
|---|---|
| OPPO UI First (`/proc/oplus_scheduler/sched_assist/`, `/proc/sys/kernel/sched_assist_scene`) | ColorOS, `pipa_port` (`SF_BIG_CORES`, `SYSTEM_UX`) |
| `kernel.ux_prefer_big`, `kernel.frame_rate` | Placement of UI threads |
| OPPO frame boost (`/proc/oplus_frame_boost/`, `/proc/sys/fbg/`) | ColorOS (labels from step 2i) |
| OPPO Hans channel (netlink 29) | ColorOS app freezer (`hans`) |
| SukiSU Nova 3.0.0 (builtin), susfs 2.3.0 | Root, root hiding |
| nanosic keyboard driver (`/sys/devices/virtual/nanodev/nanodev0/`) | `KEYBOARD_GUARD` |
| `ovnet` network device | Network sharing with a phone (interconnect) |

The kernel has no vsock. Thus `traced` is off (step 2e). Refer to [KERNEL.md](KERNEL.md).
