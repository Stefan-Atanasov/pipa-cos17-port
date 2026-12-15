#!/bin/sh
# Deterministic checks for rules that broke things before (user 2026-12-15: rules as checks, not only as text).
#   sh maintainer/lint.sh        all checks; exit 1 on a failure
# Runs from the pre-commit hook (maintainer/githooks). Add a check here each time an agent or a person needs the
# same correction twice; put only judgment rules in CLAUDE.md.
set -u
cd "$(dirname "$0")/.."
fail=0
bad() { echo "lint: $1" >&2; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/    /' >&2; fail=1; }
G() { git grep -nIE "$@" ':!maintainer/lint.sh' 2>/dev/null; }   # every call passes -- <paths>

# 1 layer/step scripts run with set -e: a line "! grep ..." never stops the script (docs/GOTCHAS.md)
o=$(G '^\s*! grep' -- 'maintainer/port/steps/*.sh'); [ -z "$o" ] || bad "'! grep' checks nothing under set -e: use if/then" "$o"

# 2 kernel images: only mkboot.sh may unpack with -h (magiskboot -h/repack = silent black screen)
o=$(G 'magiskboot +unpack +-h' -- '*.sh' ':!maintainer/kernel/mkboot.sh'); [ -z "$o" ] || bad "magiskboot unpack -h outside mkboot.sh" "$o"

# 3 never replace /data/adb/ksud (boot stopped at the Mi logo, 2026-10-23)
o=$(G '(cp|mv|ln)( -[a-z]+)* [^;|&]+ /data/adb/ksud *($|[;&|])|> */data/adb/ksud\b' -- '*.sh'); [ -z "$o" ] || bad "script replaces /data/adb/ksud" "$o"

# 4 no live "ksud sepolicy patch" (walt-r8kpm or later: big cores hang); use secilc + a ROM build
o=$(G '^[^#]*ksud +sepolicy +patch' -- '*.sh'); [ -z "$o" ] || bad "live ksud sepolicy patch" "$o"

# 5 BUGS 320 (step dl): the charge hold uses FCC votes; battery_charging_enabled belongs to the PD policy manager
o=$(G '^[^#]*(CHG_EN=|>[^#]*battery_charging_enabled)' -- 'port-rom/pipa_port/'); [ -z "$o" ] || bad "pipa_port writes battery_charging_enabled (BUGS 320)" "$o"

# 6 AGENTS.md = CLAUDE.md through sync_agents_md.sh (other agents read AGENTS.md; public port-repo has @AGENTS.md pointer)
if ! grep -q '^@AGENTS.md$' CLAUDE.md 2>/dev/null; then
    t=$(mktemp); cp AGENTS.md "$t"; sh maintainer/sync_agents_md.sh
    cmp -s AGENTS.md "$t" || { cp "$t" AGENTS.md; bad "AGENTS.md is not in sync: run sh maintainer/sync_agents_md.sh"; }
    rm -f "$t"
fi

# 7 secrets never in git: signing keys, keybox, PIN files, rclone config
o=$(git ls-files | grep -E '(^|/)(helper/keys|ota/keys)/|keybox|tablet-pin|flute-pin|rclone\.conf|\.(jks|pk8|keystore)$')
[ -z "$o" ] || bad "secret file tracked in git" "$o"
o=$(G -l -e '-----BEGIN ([A-Z]+ )?PRIVATE KEY-----' -- ':!maintainer/lint.sh'); [ -z "$o" ] || bad "private key text in git" "$o"

# 8 the public repo sync keeps keys and the private flute files out
for x in "--exclude='helper/keys/'" "--exclude='keys/'" "--exclude='maintainer/flute-sound-helper/'" "--exclude='maintainer/dolbytune/flute/'"; do
    grep -qF -- "$x" maintainer/sync_port_repo.sh || bad "sync_port_repo.sh lost $x"
done

# 9 host tests of service logic (maintainer/tests/*_test.sh; each exits 1 on a failure). Add one with each logic fix.
for t in maintainer/tests/*_test.sh; do [ -f "$t" ] || continue; o=$(bash "$t" 2>&1) || bad "$t failed" "$o"; done

# ---- gotchas as checks (docs/GOTCHAS.md; 2026-12-15) ----
# 10 the old layer chain is history (archive/old-layer-chain/): fixes are steps, never new layer scripts
o=$(git ls-files 'maintainer/build_beta5*'); [ -z "$o" ] || bad "old layer script in maintainer/: write a step in maintainer/port/steps/" "$o"
# 11 mksh has an alias r: a function named r does nothing
o=$(G '^\s*r\s*\(\)' -- 'port-rom/'); [ -z "$o" ] || bad "function named r (mksh alias r = fc -e -): rename it" "$o"
# 12 mksh: an unquoted | in ${v#*|} is pattern alternation (pt200): quote it "|"
o=$(G '^[^#]*\$\{[A-Za-z_][A-Za-z0-9_]*(#|%)[^}"'"'"']*\|' -- 'port-rom/'); [ -z "$o" ] || bad "unquoted | in a \${v#...} pattern: write \"|\"" "$o"
# 13 setprop persist.x "" stores an empty value that hides the build.prop default: set the ROM value
o=$(G "^[^#]*setprop +persist\.[^ ]+ +(\"\"|'')" -- 'port-rom/*.sh'); [ -z "$o" ] || bad "setprop persist.* \"\" does not delete the prop" "$o"
# 14 pipa_port domain: \$(settings get|dumpsys|cmd) returns the error text (fd gotcha); use sget / a file
o=$(G '^[^#]*\$\(\s*(settings +get|dumpsys|cmd )' -- 'port-rom/pipa_port/*.sh'); [ -z "$o" ] || bad "\$(settings get/dumpsys/cmd) in pipa_port: use sget" "$o"
# 15 do not kill system_server: reboot
o=$(G '^[^#]*(kill|pkill|killall)[^#]*system_server' -- '*.sh'); [ -z "$o" ] || bad "kills system_server: reboot instead" "$o"
# 16 monkey -p injects a rotation: start apps with am start
o=$(G '^[^#]*monkey +-p' -- '*.sh'); [ -z "$o" ] || bad "monkey -p injects rotation: am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p <pkg>" "$o"
# 17 smali/baksmali with threads change the dex layout on each run: -j 1
o=$(G '^[^#]*(ba)?smali[^ ]*\.jar"? +(d|a|disassemble|assemble) ' -- '*.sh' | grep -v -- '-j *1'); [ -z "$o" ] || bad "smali/baksmali without -j 1" "$o"
# 18 zram, swappiness, watermark_scale_factor belong to OPPO's scripts: no second writer in our runtime
o=$(G '^[^#]*(/proc/sys/vm/(swappiness|watermark_scale_factor)|zram[0-9]*/(disksize|comp_algorithm))' -- 'port-rom/' 'port-overlay/'); [ -z "$o" ] || bad "port runtime writes memory values (6t): leave them to OPPO" "$o"
# 19 duration-model SF timing with phase_offset_ns props hangs the boot
o=$(G '^\s*(setprop +)?[a-z.]*use_phase_offsets_as_durations( *= *| +)(1|true)\b' -- 'port-rom/' 'port-overlay/' 'maintainer/port/'); [ -z "$o" ] || bad "use_phase_offsets_as_durations=1 hangs SF" "$o"
# 20 keep com.oplus.romupdate (OTA / SOTA plumbing)
o=$(G '^[^#]*(pm +(disable|uninstall|hide)[^#]*|^[^\t]*\t(del|remove)[^\n]*)com\.oplus\.romupdate' -- '*.sh' '*.tsv'); [ -z "$o" ] || bad "removes com.oplus.romupdate" "$o"
# 21 things that must stay: keyboard guard poll (2j, SLPI sleep), helper QUERY_ALL_PACKAGES
git grep -q '_version176x' -- port-rom/pipa_port/service.sh || bad "service.sh lost the 2j keyboard guard (_version176x)"
git grep -q 'QUERY_ALL_PACKAGES' -- helper/AndroidManifest.xml || bad "helper lost QUERY_ALL_PACKAGES"

# ---- talk "rules as checks": no patch-over comments, no new poll loops ----
# 22 a new comment that justifies a quick fix is an escape hatch: fix the cause (stock behaviour rule) or log the
#    open cause in BUGS-TODO.md. Only lines added in this commit are checked; history comments stay.
o=$(git diff --cached -U0 -- 'port-rom/' 'port-overlay/' 'maintainer/port/steps/' 'helper/' 2>/dev/null | grep -E '^\+[^+]' \
    | grep -iE '(#|//|/\*).*\b(workaround|hack|hacky|quick ?fix|band-?aid|for now|temporary fix|temp fix|just in case|should be enough|to be safe)\b')
[ -z "$o" ] || bad "comment justifies a patch-over: fix the root cause, or log the open cause in BUGS-TODO.md and describe what the code does" "$o"
# 23 ratchet: no new sleep calls in the ROM runtime (stock behaviour: event-driven). Lower the number when a poll
#    goes; raise it only with the user's OK and the BUGS id of the reason.
SLEEP_MAX=26
n=$(git grep -hE '^[^#]*\bsleep\b' -- 'port-rom/*.sh' | wc -l)
[ "$n" -le $SLEEP_MAX ] || bad "port-rom has $n sleep calls (max $SLEEP_MAX): use an event (inotify, uevent, blocking read, settings observer), not a poll"
[ "$n" -lt $SLEEP_MAX ] && echo "lint: sleep calls down to $n: lower SLEEP_MAX in maintainer/lint.sh" >&2

[ $fail = 0 ] && echo "lint: OK"
exit $fail
