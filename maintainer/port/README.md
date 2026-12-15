# port: single-tree build of the ColorOS 17 port

`port.sh` builds the port ROM (`super.img`) in one tree. It replaces the layer chain of `build_port.sh`.

The old chain ran 36 scripts. Each script extracted the images of the previous script, made its edits, and ran
`mkfs.erofs` and `lpmake`. That used 13-23 GB of disk for each layer. The new build does this one time:

1. Extract the donor and the pinned beta4 `vendor` and `odm` into one tree.
2. Run the steps in order. Each step edits the tree.
3. Check the SELinux labels, run `mkfs.erofs` for each partition, and run `lpmake`.

When `port.sh` was new (2026-10-29), its `--until 3h` result had the same files as the 3h images of the old chain
(`NOTES-refactor.md`). The image bytes differ: `mkfs.erofs` puts a random UUID in each image. Compare the files, not
the image md5. Since 3k, new fixes are step files only. beta6 (2026-10-30) is a default `port.sh` run (last active
step 3w). The current release v10.2 (2026-11-28, OTA) is a default run up to step 9y (pt189); v10.1 ended at 9w (pt183); the PC package v10 ended at 9u (pt180); 9x is runtime only (service.sh + sepolicy rules, no step file).

## Files

| File | Use |
|---|---|
| `port.sh` | The runner. |
| `lib.sh` | Helper functions for the steps (`replace_once`, `need_grep`, `set_layer`, `fingerprint`, ...). |
| `steps/NN-<step>-<name>.sh` | One file for each step (`00-base` to `99-9b-pstore-logs`). 172 files (2026-11-25). Steps 00-37 match the old layer scripts; later steps are new. The runner sorts them by the file name. Steps 2u, 3k, 3x and 5s are optional (off by default). `odm_closure.py` checks the odm libraries (see `NOTES-3k-odm-c06.md`). |
| `NOTES-refactor.md` | What is not 1:1, every difference, every assumption. |

The old scripts (`build_port.sh`, `build_beta5*.sh`) are history in `archive/old-layer-chain/` (2026-12-15).

## How to run

```sh
sh maintainer/port/port.sh --check <tag> <donor-img-dir>                 # preflight only, builds nothing
sudo sh maintainer/port/port.sh <tag> <donor-img-dir> [--until <step>] [--keep-tree]
```

Example:

```sh
sudo sh maintainer/port/port.sh single ~/Documents/pipa/donor/OPD2515_11.C.06/img
```

- `<tag>` is the name of the run. Use a new tag. The run deletes `port-work/<tag>/`. The runner refuses a tag that
  the old chain used (`port-work/<tag>-baked` exists) unless you set `PORT_FORCE=1`.
- `--until <step>` stops after this step. Step names: the files in `steps/` (`base baked 1c 2a ... 2z 3a ... 3z 4a ... 4z 5a ... 5x 5z 6a ... 6w 7a ... 7z 8a 8b 8c 8d ... 8z 9a ... 9w 9y 9z a1 ... a9 b1 b2 b3 b4 b5 b6 b7 b8`; 9t retired in pt181, now `drafts/99-9t-no-panorama-workstation.sh.off`; see `steps/`). The default is the last step (b3). Steps after v9: 7y helper 2.3, 7z MiSound without the beta4 enabler, 8a helper 2.4, 8b face preview rotation, 8c composer plane alpha clamp; after v9.1: 8d charger mode, 8e pen buttons, 8f charger init, 8g game identity, 8h helper effects page, 8i Qualcomm display extension, 8j back gesture and Wi-Fi display, 8k C2 audio encoder, 8m SAU app updates, 8n optimise apps, 8o MSP 2.3.0, 8p Wi-Fi log capture, 8q collect logs, 8r smooth refresh, 8s helper 2.8 (animation style waits for Apply) (v9.2 = pt150); after v9.2: 8t 32-bit Adreno set, 8u helper 2.9 pen defaults (v9.3 = pt151); after v9.3: 8v Xiaomi pen apps and the double tap to wake switch, 8w libgsl Adreno 650 DRM entry, 8x battery health, 8y hotspot 5 GHz, 8z helper 3.1 tiles, 9a dual Wi-Fi, 9b previous-boot kernel log in Collect logs, 9c OTA key, 9d OTA install, 9e Virtual A/B compression, 9f game main thread on the prime core, 9h OTA mirrors and deltas, 9i Google switch, 9j floating windows, 9l BGMI refresh rule, 9m persistent error log, 9o charging limit with the screen off, 9q no Low screen resolution, 9r Auto refresh 120 Hz, 9s lock screen refresh, 9t no panorama workstation (4 floating windows), 9u face unlock with more users and the camera 3 guard (v10 = pt180); after v10: 9v and 9w floating windows with the full tablet panorama (v10.1 = pt183), 9y Theme Store and OPPO Music as removable preloads (v10.2 = pt189); after v10.2: 9z Theme Store with any account country (system app), a1 no OPPO usage statistics and no ad services, a2 Mi Canvas on the first boot, a3 volume panel on the right, a4 helper 4.0 (v10.3 = pt192); after v10.3: a5 root modules paused over the OTA merge, a6 Theme Store install-existing, a7 bigger main log, a8 helper 4.1, a9 module pause at the first start (v10.4 = pt195); after v10.4: b1 a9 marker per update (BUGS 244), b2 C.09 boot noise (oplus_kmsg_wb_helper rc, ueventd RUS firmware path), b3 launcher Recents engine at animation level 3 (floating windows as Recents cards, BUGS 246). Step 2u does nothing without `PORT_WITH_2U=1`, step 3k nothing without `PORT_ODM_C06=1`, step 3x nothing without `PORT_NOENCRYPT=1` (unencrypted /data for Linux dual boot; clean flash only), step 5s nothing without `PORT_MAINTAINER_ADB=1` (maintainer tests only; never in a release). The default build ends at b3 (v10.4 ended at a9; v10.3 ended at a4; v10.2 ended at 9y; v10.1 ended at 9w; v10 ended at 9u; v9.3 ended at 8u; v9.2 ended at 8s; v9.1 ended at 8c; v9 ended at 7x; beta7.2 ended at 5x; beta6 ended at 3w). `--until 3h` gives the old chain's 3h.
- `--keep-tree` keeps `port-work/<tag>/tree`. Without it, the runner deletes the tree after a good run. After a
  failed run, the tree always stays.
- `--check` does the preflight and stops.

Set variables with `sudo env NAME=value sh ...` (plain `sudo` can remove them).

| Variable | Default | Use |
|---|---|---|
| `PORT_OVERLAY_SRC` | `COS17/port-overlay` | The frozen beta4 files for `PORT-EDITS.tsv` (md5 list `maintainer/c06-vs-beta4/port-overlay.md5`). It needs `system/` and `system_ext/`. The full beta4 tree `port-work/roundtrip/src` also works. |
| `PORT_WITH_2U` | `0` | Set to `1` to apply step 2u. The old chain does not have 2u in 3h. |
| `PORT_ODM_C06` | `0` | Set to `1` to apply the optional step 3k: the OPPO interconnect stack in the odm from C.06 ("Tier 1"). Read `NOTES-3k-odm-c06.md` first. |
| `PORT_NOENCRYPT` | `0` | Set to `1` to apply the optional step 3x: `/data` without encryption (`beta6-noenc`, Linux dual boot). Clean flash only. Experimental. |
| `PORT_FORCE` | `0` | Set to `1` to overwrite a work dir that `port.sh` did not make. |
| `PIPA_ROOT`, `PIPA_OWNER` | the folder that holds `COS17/`, the owner of `COS17/` | Base folder and owner of the result files. |
| `ANDROID_HOME` | `~/Android/Sdk` of the `PIPA_OWNER` user | Android SDK (build-tools 37.0.0, platform android-37.0) for the jar steps. |

### Preflight

The preflight stops the run when one of these is true:

- An input links to `/mnt/reference` (the maintainer's second disk), and this disk is not mounted.
- A donor image, a tool (`fsck.erofs`, `mkfs.erofs`, `lpmake`, ...) or an input of a step is missing.
- The md5 of `work/parts/vendor_b.img` is not `b601a907363d01e78697cd5d4f60edf6`, or the md5 of `odm_b.img` is not
  `8e25ab23745ad3d9abb7a3312abe3e23`.
- Less than 40 GB is free in `port-work`.

Each step lists its own inputs in `#NEEDS:` lines at the top. The preflight checks them for all selected steps. An
optional step has a line `#OPTIONAL: <VAR>`: the preflight checks its inputs only when `<VAR>=1`.

### Safety checks during the run

- The runner checks for 20 GB free space before `mkfs.erofs` and before `lpmake`.
- The runner stops when `lpmake` exits with an error or prints an error line.
- The runner stops when the size of `super.img` is not the sum of the images plus less than 1 MiB.
  (In 3h, the difference was 68 156 bytes.) A full disk makes a short `super.img` without an error. Do not flash a
  file that fails this check.
- The runner makes a new image only for a partition that a step changed. It copies the input image of the other
  partitions. With all steps, every partition changes.

### Result

All files are in `port-work/<tag>/`:

| Path | Content |
|---|---|
| `img/super.img` | The sparse super image, and the five partition images. |
| `report/PORT-REPORT.txt` | Time of each step, image sizes, the final md5. |
| `report/steps/NN-<step>-<name>.log` | The output of each step. |
| `report/<partition>.tsv` | `tree_manifest.py` output (path, mode, owner, md5, xattrs) for each new partition. |
| `report/port.log`, `report/mkfs_*.log`, `report/lpmake.log` | Logs of the runner. |

To flash: `sh flash_super.sh -y <super.img> <md5>` (md5 from `PORT-REPORT.txt`). The maintainer also adds a name to
the `case` list of `flash_super.sh`.

## Steps

The runner starts each step as its own `sh` process, in the order of the number `NN`. The step name is the second
part of the file name (`23-2u-sukisu-preload.sh` has the name `2u`).

A step gets these variables: `T` (tree root with `system system_ext product vendor odm`), `W` (work dir),
`R` (report dir), `ORIG` (`$W/orig`), `HERE` (`COS17/maintainer`), `PORT`, `ROM` (`COS17/port-rom`), `MOD`, `TOOLS`,
`PARTS`, `DONOR_IMG`, `TAG`, `OWNER`, `P` (`port-work`), `PORT_OVERLAY_SRC`.

A step does not extract, label-check, run `mkfs.erofs`, or run `lpmake`. The runner does that.

### Order and lineage

The old chain is not a straight line. These facts matter:

- Step 2u is skipped by default. In the old chain, 2v is built on 2t and 2w is built on 2s. Thus the 3h images do not
  have the SukiSU preload of 2u.
- Step 2y (test layer) is not part of the chain. It has no step file. 3i and 3j are steps 36 and 37 (added
  2026-10-29; the tablet runs them since 3j).
- Step 3g needs the system_ext SELinux files as the 3e tree had them. Step 3f saves them in `$ORIG`. Step 3g
  restores them and applies the rules again.
- Step 3f checks that the system tree did not change since 3c. Step 3c records a fingerprint in `$ORIG`.

### Table: step, old layer script, partitions touched

"Touched" means that the step changes files in this partition. The old layers sometimes built more partitions than
they changed (for example 3a to 3c built `system` again without a change).

| NN | Step | Old layer script | Partitions touched |
|---|---|---|---|
| 00 | base | `build_beta5.sh` | system, system_ext |
| 01 | baked | `build_beta5_baked.sh` | system, system_ext, vendor, odm |
| 02 | 1c | `build_beta5_1c.sh` | system_ext, vendor |
| 03 | 2a | `build_beta5_2a.sh` | system |
| 04 | 2b | `build_beta5_2b.sh` | vendor |
| 05 | 2c | `build_beta5_2c.sh` | system, system_ext |
| 06 | 2d | `build_beta5_2d.sh` | system |
| 07 | 2e | `build_beta5_2e.sh` | system, system_ext |
| 08 | 2f | `build_beta5_2f.sh` | system_ext |
| 09 | 2g | `build_beta5_2g.sh` | system_ext |
| 10 | 2h | `build_beta5_2h.sh` | system_ext |
| 11 | 2i | `build_beta5_2i.sh` | system_ext |
| 12 | 2j | `build_beta5_2j.sh` | system_ext, product |
| 13 | 2k | `build_beta5_2k.sh` | system_ext |
| 14 | 2l | `build_beta5_2l.sh` | system_ext, product |
| 15 | 2m | `build_beta5_2m.sh` | system_ext |
| 16 | 2n | `build_beta5_2n.sh` | system_ext, product |
| 17 | 2o | `build_beta5_2o.sh` | system |
| 18 | 2p | `build_beta5_2p.sh` | system, system_ext |
| 19 | 2q | `build_beta5_2q.sh` | system_ext |
| 20 | 2r | `build_beta5_2r.sh` | system_ext |
| 21 | 2s | `build_beta5_2s.sh` | system, system_ext |
| 22 | 2t | `build_beta5_2t.sh` | system_ext |
| 23 | 2u | `build_beta5_2u.sh` | none by default (system, system_ext with `PORT_WITH_2U=1`) |
| 24 | 2v | `build_beta5_2v.sh` | system_ext |
| 25 | 2w | `build_beta5_2w.sh` | system, system_ext |
| 26 | 2x | `build_beta5_2x.sh` | system, system_ext |
| 27 | 2z | `build_beta5_2z.sh` | system, system_ext |
| 28 | 3a | `build_beta5_3a.sh` | system_ext |
| 29 | 3b | `build_beta5_3b.sh` | system_ext |
| 30 | 3c | `build_beta5_3c.sh` | system_ext |
| 31 | 3d | `build_beta5_3d.sh` | system_ext, odm |
| 32 | 3e | `build_beta5_3e.sh` | system_ext, vendor |
| 33 | 3f | `build_beta5_3f.sh` | system, system_ext |
| 34 | 3g | `build_beta5_3g.sh` | system_ext |
| 35 | 3h | `build_beta5_3h.sh` | product |
| 36 | 3i | `build_beta5_3i.sh` | product |
| 37 | 3j | `build_beta5_3j.sh` | vendor |
| 38 | 3k | none (new) | odm, only with `PORT_ODM_C06=1` |
| 39 | 3l | none (new) | product |
| 40 | 3m | none (new) | product, vendor |
| 41 | 3n | none (new) | system_ext |
| 42 | 3o | none (new) | system |
| 43 | 3p | none (new) | product |
| 44 | 3q | none (new) | vendor, system (`my_product`) |
| 45 | 3r | none (new) | vendor |
| 46 | 3s | none (new) | system |
| 47 | 3t | none (new) | system |
| 48 | 3u | none (new) | system_ext |
| 49 | 3v | none (new) | system_ext |
| 50 | 3w | none (new) | system_ext |
| 51 | 3x | none (new) | vendor, only with `PORT_NOENCRYPT=1` |
| 52 | 3y | none (new) | system_ext, vendor |
| 53 | 3z | none (new) | system_ext |
| 54 | 4a | none (new) | vendor |
| 55 | 4b | none (new) | system |
| 56 | 4c | none (new) | system (`my_stock` from the donor) |
| 57 | 4d | none (new) | system (`my_product`) |
| 58 | 4e | none (new) | system (`my_product`), system_ext |
| 59 | 4f | none (new) | product |
| 60 | 4g | none (new) | system, system_ext |
| 61 | 4h | none (new) | system, system_ext |
| 62 | 4i | none (new) | odm, vendor, system (`my_product`) |
| 63 | 4j | none (new) | system_ext |
| 64 | 4k | none (new) | system (`my_stock`) |
| 65 | 4l | none (new) | system (`my_product`), system_ext |
| 66 | 4m | none (new) | system_ext |
| 67 | 4n | none (new) | system_ext |
| 68 | 4o | none (new) | system_ext |
| 69 | 4p | none (new) | system_ext |
| 70 | 4q | none (new) | system |
| 71 | 4r | none (new) | system_ext |
| 73 | 4t | none (new) | system |
| 74 | 4u | none (new) | system, system_ext |
| 75 | 4v | none (new) | system_ext |
| 76 | 4w | none (new) | system_ext |
| 77 | 4x | none (new) | product |
| 78 | 4y | none (new) | system_ext |
| 79 | 4z | none (new) | system |
| 80 | 5a | none (new) | system |
| 81 | 5b | none (new) | system_ext |
| 82 | 5c | none (new) | system |
| 83 | 5d | none (new) | system_ext |
| 84 | 5e | none (new) | system |
| 85 | 5f | none (new) | system, system_ext, vendor |
| 86 | 5g | none (new) | system, system_ext |
| 87 | 5h | none (new) | system_ext, vendor |
| 88 | 5i | none (new) | system_ext, vendor |
| 89 | 5j | none (new) | system_ext, vendor |
| 90 | 5k | none (new) | system_ext, vendor |
| 91 | 5l | none (new) | system, system_ext, vendor |
| 92 | 5m | none (new) | system_ext |
| 93 | 5n | none (new) | system_ext |
| 94 | 5o | none (new) | system_ext |
| 95 | 5p | none (new) | system_ext |
| 96 | 5q | none (new) | system_ext |
| 97 | 5r | none (new) | system |
| 98 | 5s (optional, `PORT_MAINTAINER_ADB=1`) | none (new) | product |
| 99 | 5t onwards (`99-<step>-*.sh`, run in name order, newest c4 perf HAL + c5 Dolphin, 2026-12-08) | none (new) | see each step's header and `docs/ARCHITECTURE.md` section 2.3 |

The order of `build_port.sh` is the order of the numbers.

## How to add a step

1. Choose the next number and a short name. Example: `39-3l-short-name.sh`. The step name (`3l`) must be unique.
   Do not use `2y`: the old test layer has this name.
2. Copy a small step (for example `15-2m-layer-caching-off.sh`) and change it.
3. Start with the header comment: what the step does and why. Keep it as short as the old layer headers.
4. Add `#NEEDS: "<path>" ...` lines for every input file outside the tree (patch tools, APKs, ROM files).
5. Source `lib.sh` and set `STEP=<name>`. Edit the tree only through `$T`.
6. Check every input before you change it: the md5 of a stock file, or an anchor that must occur once
   (`replace_once`). A different donor must stop the step with a clear message.
7. Write to existing files with `cat new > old`. Never use `sed -i` or `mv` on a file in the tree. The same inode
   keeps the label, owner and mode. A new file needs `chown`, `chmod` and `setfattr -n security.selinux`.
8. Do not use `! grep -q x file`. `set -e` ignores it. Use `forbid_grep`, or `if grep -q ...; then ...; exit 1; fi`.
9. If the step changes a system or system_ext file that Android caches, call `set_layer "$STEP"`. `early.sh` clears
   the package cache when `ro.pipa.port.layer` changes.
10. If the step needs the old state of a file that a later step changes, save a copy in `$ORIG`. Say it in a comment.
11. Test with `sudo sh port.sh <tag> <donor> --until <step> --keep-tree`. Look at `report/steps/<NN-...>.log`.
12. Add the step to the table above and to `docs/ARCHITECTURE.md` (section 2.3). The maintainer also records it in
    the private notes.

## What to do on a new donor

The first steps stop on a new donor. This is expected. It is the safety net.

0. Run `sh maintainer/sota_check.sh <new ro.build.version.ota> '' <previous donor ota>` (also before each release on the same donor): OPPO's SOTA app updates and opex hotfixes for the donor build. Opex = a folder overlay (opex.cfg ovlMountPath): a folder the port patches -> bundle the new APK before its patch steps (b6); the helper never installs opex. `PATCHED-NEWER` = download that APK, run its patch step(s) on it and bundle it; `NEWER` = unpatched app the port users cannot get (no OPPO updater), candidate to bundle. A patched app shows `patched-older` on the tablet (7l bump): compare with the donor's own versionCode.
1. Run `sh port.sh --check ...` first.
2. Start the build. `port.sh` extracts the new donor before step `base`. When a step stops, the tree stays in
   `port-work/<tag>/tree`.
3. Read the message of the step. These steps check the donor files:

   | Step | Check |
   |---|---|
   | base | md5 of the stock `oplus-services.jar`, rows of `PORT-EDITS.tsv`, md5 of the engineer-patched jar |
   | baked | stock and baked md5 of the six baked files, md5 of the odm `init.oplus.mm-sys.sh`, anchors for `replace_once` |
   | 2a, 2c, 3c, 3d | text anchors in feature lists, CIL files and `virtual_daemon.rc` (`replace_once` needs exactly one match) |
   | 2b | md5 and instruction word of `xiaomi-keyboard` |
   | 2p | `IPE_STOCK_MD5` of `IPeManager.apk` |
   | 3b | `SUI_MD5` and `SUI_NEW` of `SystemUI.apk` |
   | 2h, 2w, 2x, 2z, 3e, 3f | the patch tools in `module/tools/` and `maintainer/` stop on an unknown binary or text |

4. Make the fix again from the new file (`module/tools/*`, `patch_framework.sh`, `ipe-fluid/`, `gamefilter/`).
   Change the md5 in the step. Start the build again from the start. There is no resume: a step that stopped can
   leave half of its edits in the tree.
5. Before you flash a rebase, scan the changed libraries for new `waitForService` imports. They hang `system_server`:
   `sudo bash maintainer/wfs_scan.sh <old tree> <new tree>` (for example an extracted tree of the
   previous build and `port-work/<tag>/tree`).
6. Update `c06-vs-beta4/PORT-EDITS.tsv` with `maintainer/port_diff.py`:
   `port_diff.py changes OLD_DONOR PORT -o OUT`, then `port_diff.py rebase OLD_DONOR PORT NEW_DONOR -o OUT`.
   Read `OUT/apply.sh` and `OUT/conflicts/` before you use them.
7. After the build: flash, run `maintainer/device_check.sh <tag>`. Do the checks in the list "re-verify on a new
   donor" at the end of the `port.sh` output.
