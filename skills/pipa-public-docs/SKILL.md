---
name: pipa-public-docs
description: Update and publish the public docs of the COS17 pipa port (GitHub Stefan-Atanasov/pipa-cos17-port). Use after a release, after a change that users see (install, flash scripts, modules, bug reports), or when the user says "update the GitHub docs / README".
---
# Public docs: edit, check, publish

Source of truth: `COS17/docs/*.md` (+ `RELEASE-NOTES-v<cur>.md`, `CHANGELOG-beta7.1-to-v<cur>.md`, `BUGS-TODO.md`, `maintainer/release/github/` issue forms). Never edit `port-work/port-repo/` by hand: the sync overwrites it.

1. Edit in `docs/` (ASD-STE100: short sentences, active voice). What goes where:
   - Install, downloads, modules, bug reports, doc map: `README.md`. Open problems + workarounds: `KNOWN-ISSUES.md` (current release only; fixed items go out, git keeps history). Per-release detail: `RELEASE-NOTES-v<cur>.md`.
   - Build/flash internals: `BUILD.md`; kernel: `KERNEL.md`; tests: `TESTING.md`. A new doc needs a row in the README doc map.
   - Not public before the release: test kernels (hiNN-test), unreleased steps, tester kits. No PixelOS URL, no secrets, no tester names beyond what they posted publicly.
2. On a release: update the links, file names and md5 in `DOWNLOADS.md`; bump "current release" in README, KNOWN-ISSUES, ARCHITECTURE, BUILD, KERNEL (grep `v<old>`); update `cp "$COS/RELEASE-NOTES-v…"` and `CHANGELOG-…` lines in `maintainer/sync_port_repo.sh`; refresh the BUGS-TODO.md "Updated" header. Update `docs/latest.json` (version, build = the pt number, date) and its `ota` block with skill **pipa-ota** (payloads, deltas from the previous release and from the testers' builds, mirrors, `latest_ota.py`): Pipa Helper 3.3+ reads it for the notification and Install update. latest.json names only SourceForge releases (one channel, user 2026-11-26); test builds go to testers by hand.
3. Check: `python3 maintainer/docs_check.py` (dead links, doc map, retired Google doc, PixelOS URL, old y/Enter flash wording, stale "Updated" dates). Fix every ERROR.
4. Publish:
   - Docs only (between releases, code not tested yet): copy the changed files to `../port-work/port-repo/` (docs and `docs/latest.json` at the root, `.github/` from `maintainer/release/github/`), `git diff --stat`, commit, push.
   - Full (after a release or tested build): `sh maintainer/sync_port_repo.sh "<message>"` (copies code + docs, makes BUGS.md, refuses keys/blobs, pushes).
5. Commit the same change in COS17 too. No Co-Authored-By / Claude-Session trailers (user rule). Push only when the user asked for it.
