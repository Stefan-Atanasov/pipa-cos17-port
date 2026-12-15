#!/bin/bash
# "Ask first" guard for every agent and shell (user 2026-12-15). ~/.local/bin/{rclone,gh,fastboot} are links to this
# file (install: maintainer/agent-guard/install.sh). Reads pass through. Uploads, GitHub writes and tablet wipes are
# refused unless PIPA_OK=1 is set for that one command, and an agent sets it only after the user said yes to it.
# This stops mistakes, not intent: a full path (/usr/bin/...) or the variable gets past it.
name=$(basename "$0")
self=$(readlink -f "$0")
real=
while read -r p; do [ "$(readlink -f "$p")" = "$self" ] || { real=$p; break; }; done < <(type -aP "$name")
[ -n "$real" ] || { echo "agent-guard: no real $name in PATH" >&2; exit 127; }

why=
words=" "; skip=0   # arguments without flags (and without the value of gh -R/--repo)
for x; do
    [ $skip = 1 ] && { skip=0; continue; }
    case $x in -R|--repo) skip=1 ;; -*) ;; *) words+="$x " ;; esac
done
case $name in
rclone)
    for x; do case $x in
        copy|copyto|copyurl|sync|bisync|move|moveto|delete|deletefile|purge|rmdir|rmdirs|mkdir|link|rcat|touch|settier|cleanup|dedupe) why="rclone $x"; break ;;
    esac; done ;;
gh)
    re=' (issue (comment|create|close|edit|reopen|delete|lock|unlock|transfer|pin|unpin)|pr (create|comment|merge|close|edit|review|ready|reopen|lock)|release (create|upload|edit|delete|delete-asset)|repo (create|edit|delete|rename|archive|unarchive|sync|fork)|gist (create|edit|delete|rename)|label (create|edit|delete|clone)|secret (set|delete|remove)|variable (set|delete)|workflow (run|enable|disable)|run (rerun|cancel|delete)) '
    [[ $words =~ $re ]] && why="gh ${BASH_REMATCH[1]}"
    if [[ $words == *" api "* ]]; then
        for x; do case $x in -f*|-F*|--field*|--raw-field*|--input*|POST|PUT|PATCH|DELETE|-X[PD]*|--method=[PD]*) why="gh api write"; break ;; esac; done
    fi ;;
fastboot)
    for x; do case $x in
        -w|erase|format|format:*|wipe-super|flashall|update|userdata|metadata|lock|unlock|lock_critical|unlock_critical) why="fastboot $x"; break ;;
    esac; done ;;
esac

if [ -n "$why" ] && [ "${PIPA_OK:-}" != 1 ]; then
    echo "agent-guard: refused '$why': upload, public write or wipe. Ask the user first. After a yes to exactly this action: PIPA_OK=1 $name ..." >&2
    exit 77
fi
exec "$real" "$@"
