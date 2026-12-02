#!/bin/sh
# Step a6 (2026-12-02, BUGS 242): Theme Store "Install" loop for users who removed the store on v10.2 (removable
# del-app then, system app since v10.3: "not installed" for user 0 stays). service.sh (copied by step 2e) ts_existing:
# once per ROM layer, a known but not installed com.heytap.themestore is installed again for user 0
# (`cmd package install-existing --user 0`). Live test 2026-12-02 on pt192 (root shell, same commands): pm uninstall
# --user 0 -> function -> package back; second run does nothing.
set -eu
. "$PORT/lib.sh"
STEP=a6
need_grep 'cmd package install-existing --user 0 "$TS_PKG"' "$T/system_ext/pipa_port/service.sh"
need_grep '^\[ "${TS_EXISTING:-1}" = 1 \] && { ts_existing' "$T/system_ext/pipa_port/service.sh"
echo "ts_existing in service.sh"
set_layer "$STEP"
