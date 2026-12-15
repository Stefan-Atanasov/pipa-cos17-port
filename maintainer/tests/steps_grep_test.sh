#!/bin/bash
# Host test: check every need_grep, forbid_grep, replace_once/all and grep -q check that
# maintainer/port/steps/*.sh applies to the port-rom/pipa_port shell scripts (service.sh,
# pen_keys.sh, early.sh, hp.sh), so edits to those scripts cannot break a build step.
# Run by maintainer/lint.sh.
set -eu
COS=$(cd "$(dirname "$0")/../.." && pwd)
python3 -I - "$COS" <<'PY'
import glob
import os
import re
import shlex
import subprocess
import sys

COS = sys.argv[1]
SCRIPTS = {"service.sh", "pen_keys.sh", "early.sh", "hp.sh"}
ROM_DIR = os.path.join(COS, "port-rom", "pipa_port")
STEPS = sorted(glob.glob(os.path.join(COS, "maintainer", "port", "steps", "*.sh")))

def script_for(token):
    base = os.path.basename(token)
    return os.path.join(ROM_DIR, base) if base in SCRIPTS else None

def grep_matches(pat, path, strip_comments=False):
    if strip_comments:
        lines = [l for l in open(path, encoding="utf-8", errors="surrogateescape")
                 if not re.match(r"^[ \t]*#", l)]
        res = subprocess.run(["grep", "-q", "--", pat], input="".join(lines), text=True)
        return res.returncode == 0
    return subprocess.run(["grep", "-q", "--", pat, path]).returncode == 0

checked = 0
fail = 0

for step in STEPS:
    sname = os.path.basename(step)
    for lno, raw in enumerate(open(step, encoding="utf-8", errors="replace"), 1):
        s = raw.strip()
        if not s or s.startswith("#"):
            continue
        if not any(sc in s for sc in SCRIPTS):
            continue
        if not any(k in s for k in ("need_grep", "forbid_grep", "replace_once", "replace_all", "grep -q")):
            continue
        try:
            toks = shlex.split(s, comments=True)
        except ValueError:
            continue

        # Handle: grep -q <p1> <f> || need_grep <p2> <f>  (either pattern passes)
        if "||" in toks and "need_grep" in toks:
            i = toks.index("||")
            lhs, rhs = toks[:i], toks[i + 1:]
            if len(lhs) >= 4 and lhs[0] == "grep" and lhs[1] == "-q" and len(rhs) >= 3 and rhs[0] == "need_grep":
                f = script_for(rhs[2])
                if f:
                    checked += 1
                    if not (grep_matches(lhs[2], f) or grep_matches(rhs[1], f)):
                        print(f"steps_grep_test: FAIL {sname}:{lno}: neither {lhs[2]!r} nor {rhs[1]!r} in {os.path.basename(f)}")
                        fail = 1
                    continue

        # Handle: need_grep / forbid_grep / replace_once / replace_all
        cmd = toks[0] if toks else ""
        if cmd in ("need_grep", "forbid_grep") and len(toks) >= 3:
            pat, f = toks[1], script_for(toks[2])
            if f:
                checked += 1
                ok = grep_matches(pat, f)
                if cmd == "need_grep" and not ok:
                    print(f"steps_grep_test: FAIL {sname}:{lno}: need_grep not found in {os.path.basename(f)}: {pat!r}")
                    fail = 1
                elif cmd == "forbid_grep" and ok:
                    print(f"steps_grep_test: FAIL {sname}:{lno}: forbid_grep present in {os.path.basename(f)}: {pat!r}")
                    fail = 1
            continue

        if cmd in ("replace_once", "replace_all") and len(toks) >= 4:
            f = script_for(toks[1])
            if f:
                checked += 1
                old = toks[2].encode().decode("unicode_escape") if cmd == "replace_once" else toks[2]
                want = 1 if cmd == "replace_once" else int(toks[4])
                got = open(f, encoding="utf-8", errors="surrogateescape").read().count(old)
                if got != want:
                    print(f"steps_grep_test: FAIL {sname}:{lno}: {cmd} anchor found {got}x (want {want}) in {os.path.basename(f)}: {old!r}")
                    fail = 1
            continue

        # Handle direct grep -q checks in steps:
        #   if grep -v '^[[:space:]]*#' <f> | grep -q <pat>; then ... exit 1 / die
        #   if grep -q <pat> <f>; then ... exit 1 / die
        #   grep -q <pat> <f> || die ...
        #   grep -q <pat> <f> && die ...
        if toks[:2] == ["if", "grep"] and "-v" in toks and "|" in toks:
            pipe = toks.index("|")
            lhs, rhs = toks[1:pipe], toks[pipe + 1:]
            if len(lhs) >= 4 and len(rhs) >= 3 and rhs[0] == "grep" and rhs[1] == "-q":
                f = script_for(lhs[3])
                pat = rhs[2].rstrip(";")
                if f:
                    checked += 1
                    if grep_matches(pat, f, strip_comments=True):
                        print(f"steps_grep_test: FAIL {sname}:{lno}: forbidden non-comment pattern in {os.path.basename(f)}: {pat!r}")
                        fail = 1
            continue

        if toks[:3] == ["if", "grep", "-q"] and len(toks) >= 5:
            pat, f = toks[3], script_for(toks[4].rstrip(";"))
            if f:
                checked += 1
                if grep_matches(pat, f):
                    print(f"steps_grep_test: FAIL {sname}:{lno}: forbidden pattern present in {os.path.basename(f)}: {pat!r}")
                    fail = 1
            continue

        if toks[:2] == ["grep", "-q"] and len(toks) >= 5:
            pat, f, op = toks[2], script_for(toks[3]), toks[4]
            if f and op in ("||", "&&"):
                checked += 1
                ok = grep_matches(pat, f)
                if op == "||" and not ok:
                    print(f"steps_grep_test: FAIL {sname}:{lno}: required pattern not found in {os.path.basename(f)}: {pat!r}")
                    fail = 1
                elif op == "&&" and ok:
                    print(f"steps_grep_test: FAIL {sname}:{lno}: forbidden pattern present in {os.path.basename(f)}: {pat!r}")
                    fail = 1
            continue

if checked < 100:
    print(f"steps_grep_test: FAIL only {checked} checks parsed (expected >= 100)")
    sys.exit(1)
if fail == 0:
    print(f"steps_grep_test: OK ({checked} step patterns across {len(SCRIPTS)} scripts)")
sys.exit(fail)
PY
