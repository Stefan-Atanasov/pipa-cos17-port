#!/bin/bash
# Link the guard in front of the real tools. Undo: bash maintainer/agent-guard/install.sh remove
set -eu
G=$(cd "$(dirname "$0")" && pwd)/guard.sh
B=$HOME/.local/bin
mkdir -p "$B"
for t in rclone gh fastboot; do
    if [ -e "$B/$t" ] && [ "$(readlink -f "$B/$t")" != "$G" ]; then echo "$B/$t exists and is not the guard: skipped" >&2; continue; fi
    if [ "${1:-}" = remove ]; then rm -f "$B/$t"; echo "removed $B/$t"; else ln -sfn "$G" "$B/$t"; echo "$B/$t -> guard"; fi
done
