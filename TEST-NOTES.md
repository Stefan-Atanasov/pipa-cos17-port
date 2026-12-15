# Tester notes

There is no test build at the moment. Testers use the release **v12.3** (2026-12-15, update over the air; for a clean install flash the PC package v12, then update in Pipa Helper > Updates > System update;
[RELEASE-NOTES.md](RELEASE-NOTES.md)). Downloads: [DOWNLOADS.md](DOWNLOADS.md).

## Updates

- On v11: Pipa Helper > System > Updates > System update, then Install (a small update). On v10 to v10.4: the same
  path installs the full update (about 6.3 GB). The update goes into the second system slot. The tablet restarts one time at the end. Your apps and data stay.
- On v9.3 or older: flash v12 one time with the PC flash script and answer `1` (keep data). After that, Pipa Helper
  installs the updates.
- On an older test build: Check for updates. If Pipa Helper shows no update, flash v12 with the PC flash script
  (answer `1`).
- Do not install an update below 30 % battery without the charger.
- Pipa Helper updates show only releases. When there is a new test build, the maintainer gives it to the testers by
  hand (a package for the PC flash script).

## Report a problem

- Right after the problem, without a restart: Pipa Helper > System > Collect logs. Send the file. It has no personal
  data.
- After a spontaneous restart: do Collect logs after the restart. The file also has the log of the previous boot.
- Open a report on GitHub: https://github.com/Stefan-Atanasov/pipa-cos17-port/issues/new/choose. Write the build
  (Pipa Helper > System > Updates shows it), clean install or update, the steps, what you expected and what
  happened. Attach the log file.
- Before you report a battery, heat or speed problem, remove "tweak" and performance modules
  ([KNOWN-ISSUES.md](KNOWN-ISSUES.md)).
- Questions: support group https://t.me/cosforpipa.
