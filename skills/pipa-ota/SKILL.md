---
name: pipa-ota
description: Make, test and publish an OTA update of the COS17 pipa port (full + delta A/B payloads, Pixeldrain/Drive/SourceForge mirrors, latest.json). Use for "make the OTA", "release with OTA", "delta from ptNN", "upload the update".
---
# OTA: payloads -> mirrors -> latest.json -> tablet test -> publish

How it works (Pipa Helper 3.6 and later; v10 has 3.7; steps 9c-9e + 9h, BUGS 193): the helper reads `latest.json` of the public repo. It offers
"Install update" when `build` is higher than the installed tag. It takes the delta whose `from` is the exact installed
tag (variant included) first, then the full payload. It probes each mirror (1 MiB range request: 206 + magic `CrAU`)
and sorts them by speed. `service.sh ota_check` tries each payload and each mirror in that order. update_engine checks
the signature (otacerts.zip = port key only) and the source hashes. A failed attempt does not touch the running slot.
Guards: `-noenc` build, battery below 30 % without the charger, a Linux/UEFI boot image in the other slot.

## Rules

- A delta works only from the exact build it was made from. Make deltas only from **published** builds (builds that
  users have). Test builds between two releases do not matter: nobody runs them, so they need no payload.
- Users jump directly from their build to the newest one. Upload only the payloads of the newest release:
  1 full payload (for everyone) + 1 delta for each recent published build (the last 2-3 releases, plus a public test
  build that testers run). A user on an older build gets the full payload.
- Keep `img/` of each published build (move it to `/mnt/reference/pipa/port-work/<tag>/img`). It is the delta source.
  Never rebuild it: each build gives other EROFS UUIDs, so a rebuilt image is not the published one.
- v9.3 and older cannot update over the air (no port OTA key, no install in the helper). Their users flash v10 (the
  first OTA release) once with the PC scripts.
- The OTA writes system, system_ext, product, vendor, odm, boot, dtbo, vendor_boot, vbmeta, vbmeta_system. It does not
  write the firmware (abl, modem, tz ...). A release with new firmware: PC flash only (no `ota` block).
- The payload holds the release kernel (now `boot-walt-hi18-su.img`, since v10.3). A no-KSU kernel (BUGS 194) would need its own
  payload: until then, the OTA puts the KSU kernel back.
- Never publish `maintainer/ota/keys/`. Sign only with the port key (`OTA_KEY` = negative test only).
- **One channel (user, 2026-11-26).** OTA delivers only the SourceForge releases (`Releases/vX`, everyone gets
  them): `docs/latest.json` = the newest release. Test builds go to testers by hand (Drive 7z, PC flash, keep data),
  never by OTA. A tester stays on the release until the next release OTA or until he flashes a test build.
  - At each release, add a delta from each test build that testers run (`FROM=<test tag>`, ~100 MB each), next
    to the delta from the previous release. Without it they get the full payload (also works).
  - A release that is the same build as a tester's test build: his helper says "up to date" (correct).
  - **v10.4 (2026-12-02, pt195) is the OTA base**: v11 = full + deltas from pt195 (v10.4), pt192 (v10.3 PC package),
    pt189 (v10.2); older builds take the full payload. v11 changes the donor (C.07 -> C.09): deltas are large.
  - Older note: v10.2 (2026-11-28, pt189, OTA only) was the OTA base: latest.json = v10.2 build 189 (deltas from pt183 = v10.1,
    pt180 = v10 and pt181 + full). The next release = delta from pt189 (`OLD_IMG=/mnt/reference/pipa/port-work/pt189/img`)
    + full, plus deltas from pt183 and pt180 (PC package v10 users) and from each tester build. `docs_check.py` stops a tester build in
    latest.json (allowed only up to v9.3).
  - Keep `docs/latest.json` identical to the repo copy (the sync copies it).
- A release entry goes public with the release sync (user OK, skill pipa-public-docs).

## Steps

1. Build and test the ROM (skill pipa-rom-build). New tag = ptNEW. Free space: about 7 GB for each full payload.
   Before it: `sh COS17/maintainer/sota_check.sh '' '' <previous donor ota>`: no PATCHED-NEWER app and no new opex hotfix (a new one -> bundle it like b6, BUGS 247). Odex check: every app/jar a step patches has no prebuilt `oat/` in the tree (each patch step deletes it; dc/dj stop if one is there); on the tablet the patched code must run (e.g. `/proc/<pid>/maps` shows no stale .odex of that app). Public summary: docs/MAINTAINER-WORKFLOW.md.
2. Payloads (the script sets TMPDIR; the full payload takes ~6 min, a delta ~2 min):
   ```sh
   cd ~/Documents/pipa; B=port-work/kernel/bootimg/boot-walt-hi18-su.img
   OTA_COMPRESS=zstd sh COS17/maintainer/ota/make_payload.sh ptNEW $B
   FROM=ptOLD OLD_IMG=/mnt/reference/pipa/port-work/ptOLD/img OTA_COMPRESS=zstd sh COS17/maintainer/ota/make_payload.sh ptNEW $B
   rm -f port-work/ota/*/payload.bin
   ```
   Output: `port-work/ota/ptNEW/ota-ptNEW.zip`, `port-work/ota/ptNEW-from-ptOLD/ota-ptNEW-from-ptOLD.zip` (+ `.txt`).
3. Mirrors. Start SourceForge first (6 GB takes hours). Compare each mirror hash with the local file.
   - SourceForge: `printf 'mkdir /home/frs/project/pipa-cos17-port/OTA/<version>\n' | sftp -b - sf-pipa`, then
     `rsync -t -e ssh <zips> sf-pipa:/home/frs/project/pipa-cos17-port/OTA/<version>/` (no `--partial`: a partial file
     becomes visible). URL `https://downloads.sourceforge.net/project/pipa-cos17-port/OTA/<version>/<zip>`.
   - Pixeldrain (Free plan: no rclone, the filesystem API is forbidden):
     `K=$(rclone config show pixeldrain | sed -n 's/^api_key = //p'); curl -s -u ":$K" -T <zip> https://pixeldrain.com/api/file/<zip name>`
     -> `id`, `hash_sha256`. URL `https://pixeldrain.com/api/file/<id>`. Never print or copy the key.
   - Drive: `rclone copy <zip> "gdrive,root_folder_id=1Kd7b5rWhc0WC5Io_fCQKGUZ7yncnyech:ota/ptNEW" --drive-chunk-size 256M`,
     `rclone lsjson --hash` -> ID, md5. URL `https://drive.usercontent.google.com/download?id=<ID>&export=download&confirm=t`.
   - Not Gofile: its direct links need an account cookie.
4. `python3 -I COS17/maintainer/ota/latest_ota.py --into COS17/docs/latest.json --payload ptNEW <url> <url> ...
   --payload ptNEW-from-ptOLD <url> ...` (it checks every mirror first). Set `version`, `build`, `date` in
   `docs/latest.json` too (`docs_check.py` checks them). Add the SourceForge URL only after its upload ended.
5. Tablet test before publishing (skill pipa-tablet; cancel the "Use USB for" popup; `svc power stayon usb`, reset
   to `false` after): the tablet runs the previous published build. Push the `ota` object as a file and set
   `settings put global pipa_update_ota "$(cat f)"` and `pipa_update_latest "<version>|<build>|<date>|<notes url>|<downloads url>"`
   (su). Pipa Helper > System > Install update: the dialog shows the delta size; `logcat -s PipaHelper.Update` shows
   the mirror order; the Restart button restarts; the log shows `ota: running the new system`; logcat shows
   `MergeCompleted`. Then delete both settings.
6. Publish with the release sync (pipa-public-docs, user OK). Then check
   `curl -s -o /dev/null -w "%{http_code}" https://raw.githubusercontent.com/Stefan-Atanasov/pipa-cos17-port/main/latest.json` = 200.
7. Move `port-work/ptNEW/img` to the HDD (next delta source). Record the tag, the payload md5s and the URLs in HISTORY.md.

## Test aids and errors

- Negative test: `OTA_KEY=<throwaway key> FROM=... make_payload.sh` -> must fail with error 26, nothing written.
- Root install without the helper: `bash maintainer/ota/test_install.sh <name>` (file:// from /data/ota_package).
- `pipa_ota_error` = "<text> (error N)": 9 download, 10/11/21/32 damaged file, 26 signature, 20/27-29 does not fit
  the installed system, 51 older build, 60 storage. Full log: `/data/misc/pipa_port/ota.log`, `ota:` lines in
  `/data/local/tmp/pipa_port.log`.
- The service loop skips checks while the screen is off: a request starts at the next screen-on.
- After the merge, the old slot is unbootable (Virtual A/B): going back = PC flash.
- New slot that does not start: the bootloader tries it 7 times (GPT retry count), then starts the old slot.
- Rehearsal before a release (2026-11-28, v10.2): flash the OTA base (keep data), `bash maintainer/ota/install_local.sh port-work/ota/<new>-from-<base>` (real service path; screen on), restart, check the build, slot, helper, new apps, `tab.sh crash`.
