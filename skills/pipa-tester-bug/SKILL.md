---
name: pipa-tester-bug
description: Triage a tester/user bug report for the COS17 pipa port (regression check, live check, log request, BUGS row). Use when a report like "@tester ... doesn't work" arrives.
---
# Tester report triage

1. `grep -n -i "<keywords>" BUGS-TODO.md` (rows 1..N, done/fixed notes), `notes/VERIFY-*.md`. Note which build the tester has (v10.2 = pt189, v10.1 = pt183, v10 = pt180, v9.3 = pt151; Pipa Helper > System > Updates shows it).
2. If a fix exists: find its step (`ls maintainer/port/steps | grep <layer>`), check it is in the tester's build and still active on the tablet (mounts, props, files, md5). Say "regression" only with evidence.
3. Reproduce on the tablet if possible (pipa-tablet skill); otherwise ask the tester precise questions.
4. Log request (v9.2+): "Right after the problem, without a reboot: Pipa Helper > System > Collect logs, send the file (no personal data). For Google/app bugs turn on detailed logs first, then off again." Spontaneous restart: the bundle only has the new boot; ask root users for `su -c 'ls -l /sys/fs/pstore; cat /sys/fs/pstore/*' > /sdcard/pstore.txt` before the next reboot. Public reports go to GitHub Issues (form in maintainer/release/github/).
5. Add or update the BUGS-TODO.md row (report, date, build, findings, next step). Reply to the user in a few lines with a paste-ready tester message if needed.
