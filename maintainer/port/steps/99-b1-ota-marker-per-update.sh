#!/bin/sh
# Step b1 (2026-12-02, BUGS 244): the a9 marker ota.mods_reboot ("one restart per update") now names its update in
# line 1: ota.slot of the install (or layer + slot). A flash back to v10.3 kept an old marker, and the next update
# skipped the module pause (freeze). The change is in early.sh (copied by step 2e); this step checks it.
set -eu
. "$PORT/lib.sh"
STEP=b1
SE=$T/system_ext
need_grep 'cat /data/misc/pipa_port/ota.slot 2>' "$SE/pipa_port/early.sh"
need_grep 'head -n 1 "' "$SE/pipa_port/early.sh"
forbid_grep '! -e "' "$SE/pipa_port/early.sh"
echo "a9 marker tied to the update"
