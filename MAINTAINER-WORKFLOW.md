# Maintainer workflow

How the port is built, fixed, tested and released, start to end. Updated 2026-12-10, after v12.2. Written so that
another maintainer (for example of an SM8250 port such as alioth) can follow the same flow.

The work is done with an AI assistant (Claude Code). Repeated tasks are written down as **skills**: short instruction
files that the assistant follows step by step, and each skill calls the scripts in `maintainer/`. Everything a skill
does is also a plain shell command, listed below, so the flow works without an assistant. The whole release is one
script: `maintainer/release.sh` (section 6).

## 1. Overview

```
donor OPPO ROM (OTA zip) ─┐
pipa vendor/odm/firmware ─┼─> port.sh (one step file per change) ─> super.img ──┬─> PC package (flash scripts)
port-rom/ (helper, rc)  ──┘                                                     └─> OTA payloads (full + deltas)
kernel tree ─> build_walt.sh ─> mkboot.sh ─> add_snapuserd.sh ─> boot.img ──────┘
```

- Host: Linux, about 150 GB free for a build and its payloads. Inputs and paths: [BUILD.md](BUILD.md).
- Layout: `COS17/` (scripts, docs, steps), `port-work/<tag>/` (build output), `port-work/ota/` (payloads),
  `port-work/kernel/` (kernel trees, boot images).
- A build has a tag `ptNN` (pt230 = v12.2). The newest step is written to `ro.pipa.port.layer` (pt230 = `dk`).
- [ARCHITECTURE.md](ARCHITECTURE.md) has one row per step: what it changes and why.

## 2. Skills

The full skill files are in the [skills/](skills/) folder of this repository (one `SKILL.md` each; they name the
maintainer's own tablet serial and paths: change those for your device).

| Skill | Use it for | Main scripts |
|---|---|---|
| ROM build (`pipa-rom-build`) | Build a test ROM (`ptNN`), flash or install it, check it, record it. | `maintainer/port/port.sh`, `maintainer/flash_super.sh`, `maintainer/device_check.sh` |
| Kernel (`pipa-kernel`) | Change, build, test-boot, flash or roll back the WALT kernel (`walt-hiNN`). | `maintainer/kernel/build_walt.sh`, `mkboot.sh`, `add_snapuserd.sh`, `flash_kernel.sh` |
| OTA (`pipa-ota`) | Make the full and delta payloads, upload them, test them on the tablet, write `latest.json`. | `maintainer/ota/make_payload.sh`, `install_local.sh`, `latest_ota.py` |
| Public docs (`pipa-public-docs`) | Update `docs/` and publish them to GitHub with the release. | `maintainer/docs_check.py`, `maintainer/sync_port_repo.sh` |
| Tablet (`pipa-tablet`) | Control and measure the tablet over adb: unlock, logs, refresh rate, frame traces, power. | `maintainer/tab.sh`, `maintainer/perfetto/`, `maintainer/power_sample.sh` |
| Tester bug (`pipa-tester-bug`) | Sort a bug report: known or regression, reproducible, which logs are needed; add a row in `BUGS-TODO.md`. | Pipa Helper > System > Collect logs |
| Delegate (`pipa-delegate`) | Hand long reading jobs (log or source comparisons, doc audits, web research) to a second assistant, then check its result. | — |

## 3. Rules for every change

- **Stock behaviour first.** A fix makes the port behave like a stock OPPO device: event-driven, battery friendly, no
  polling loops. Compare with a stock OPPO device (the maintainer's ColorOS 17 phone) or the donor's own files.
  Smoothness tuning beyond stock is allowed when it is measured.
- **ROM, not modules.** Port fixes go into the ROM build as a step. Root modules are only for extras.
- **Find the cause first.** Logs, `logcat -b crash`, perfetto traces, decompiled code (jadx, baksmali). Write the cause
  in the step header and in the `BUGS-TODO.md` row.
- **Measure before and after.** Frame traces (perfetto FrameTimeline, thread states), power (battery current with the
  charger input suspended), app start times. A fix without a measurement is a guess.
- **One step file per change** in `maintainer/port/steps/99-<id>-<name>.sh`. The header says: date, BUGS number,
  cause, fix, live test. The step ends with `set_layer <id>`. Never edit a build tree by hand: rebuild.
- **Test live before the build where possible.** A patched jar or APK can be tested with a root bind mount
  (`mount --bind` over the system file, then restart zygote) without a new build. A reboot removes it.

## 4. Patching system apps and jars

- **smali:** `baksmali d` the dex, change the method (a wrapper around the original is safest: rename the original
  and call it), `smali a -a <api>`, put the dex back, `zipalign`. Examples: `maintainer/services/patch_*.sh`.
- **Same-size dex patch:** for a one-instruction change (for example a branch), change the bytes in place, then fix the
  dex SHA-1 and Adler-32 header and the zip CRCs. The APK signing block stays valid for the platform check.
  Examples: `maintainer/hfpfix/patch_bt_nrec.py`, `maintainer/launcher-1px/`.
- **odex check (each time):** delete the prebuilt `oat/` (odex/vdex) of every app or jar that a step patches. If the
  odex stays, the old prebuilt code runs and the patch has no effect, or ART rejects the odex at boot. Steps dc and
  dj stop when an `oat/` folder for their jar is still there. On the tablet, check that the process does not map a
  prebuilt odex of the patched file (`release.sh device` does this for services.jar).
- **Patched apps get OPPO updates (each release).** OPPO ships newer versions of system apps as SOTA updates and opex
  hotfixes. The port has no OPPO updater, so `maintainer/sota_check.sh` asks OPPO's server for the donor build:
  - `PATCHED-NEWER`: an app the port patches has a newer OPPO build: download it, run its patch step(s) on the new
    APK, bundle it in the ROM, rebuild. Never ship the old patched app over a newer OPPO one.
  - `NEWER`: an unpatched system app is newer: candidate to bundle.
  - opex hotfix for the donor: bundle it like step b6 (it replaces files that init mounts over a system folder).
  - Apps updated from the store into `/data/app` (for example Game Turbo) cannot be patched in the ROM: fix the
    framework side instead (step dj).

## 5. Kernel

```sh
cd COS17
TREE=../port-work/kernel/walt-oppo CLEAN=0 bash maintainer/kernel/build_walt.sh > ../port-work/kernel/build-hiNN.log 2>&1
bash maintainer/kernel/mkboot.sh <Image> ../port-work/kernel/bootimg/boot-walt-hiNN.img ""
bash maintainer/kernel/add_snapuserd.sh <mkboot output> ../port-work/kernel/bootimg/snapuserd_ramdisk-cp2a <boot out>
bash maintainer/kernel/flash_kernel.sh test <trim.img>     # boots once, nothing written
bash maintainer/kernel/flash_kernel.sh flash <boot.img>    # rollback = the previous boot image
```

- Use `mkboot.sh`, not `magiskboot` repacks: a wrong header (`os_patch_level`) gives a black screen with no error.
- A boot image for a flash or an OTA **must have the first-stage snapuserd** (`add_snapuserd.sh`). A test boot does
  not show the problem; the first start after an OTA does (the tablet falls back to the old slot).
- Kernel changes and their reasons: [KERNEL.md](KERNEL.md), [SM8250-FINDINGS.md](SM8250-FINDINGS.md).

## 6. Release (one script)

`maintainer/release.sh` runs each part and stops at the first error. Uploads and the public sync run only when you
call them.

```sh
R="bash maintainer/release.sh"
$R check                                   # 1. patched apps (SOTA/opex) check
$R build   pt230 <donor img dir>           # 2. ROM build (+ odex check of the tree)
$R device  pt230                           # 3. device_check on the tablet (0 FAIL) + odex check live
$R payload pt230 <boot.img> pt228 pt220 pt204  # 4. full payload + deltas from the published builds users run
$R install pt230-from-pt228                # 5. dirty install on the tablet, as a user does it, then reboot
$R device  pt230                           #    check again after the update
$R upload  pt230 v12.2 pt228 pt220 pt204   # 6. SourceForge + Google Drive + Pixeldrain; compare the hashes
$R latest  pt230 v12.2 2026-12-10 urls.txt # 7. docs/latest.json (latest_ota.py checks every mirror first)
$R docs                                    # 8. docs_check.py: 0 errors (also: every doc names this release as current, incl. the '## Get vX' top of DOWNLOADS.md, no fixed BUGS left in KNOWN-ISSUES; a new PC package also goes into that top section)
$R publish "v12.2"                         # 9. public GitHub sync: from now on Pipa Helper offers the update
```

Details per part:

1. **Check:** see section 4. The release waits until patched apps are current.
2. **Build:** `sudo sh maintainer/port/port.sh ptNN <donor img dir>`. Check the log for `FAILED` and the layer line.
3. **Device check:** `device_check.sh` (about 60 checks: props, services, SELinux denials, crashes, kernel, files
   against the build report). Wait about 2 minutes after the boot: some services start late. Then the manual checks
   of [TESTING.md](TESTING.md) section 3.1 for the features the release touches.
4. **Payloads:** a delta works only from the exact build it was made from. Make deltas only from **published** builds
   (and builds that testers run). Keep `img/` of every published build: a rebuilt image has other EROFS UUIDs and
   is not a valid delta source.
5. **Dirty test:** the update must keep apps and data. Pipa Helper > System > Updates, or Install from file, or
   `install_local.sh` (the same update_engine path). Check the slot, the build tag, the kernel version.
6. **Mirrors:** SourceForge (stable, start it first), Google Drive, Pixeldrain. Compare each mirror's hash with the
   local file.
7. **latest.json:** `version`, `build` (the pt number), `date`, and the `ota` block. Pipa Helper offers the update
   when `build` is higher than the installed tag and picks the delta whose `from` equals the installed tag.
8. **Docs:** RELEASE-NOTES, CHANGELOG, KNOWN-ISSUES, DOWNLOADS, the current release in README, BUILD, ARCHITECTURE,
   KERNEL; BUGS rows marked released. A second assistant (skill delegate) audits the docs for stale lines.
9. **Publish:** `latest.json` goes public last, after the tablet test.

Never publish `maintainer/ota/keys/` (the OTA signing key) or `helper/keys/` (the helper signing key).
