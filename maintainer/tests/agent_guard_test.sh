#!/bin/bash
# Host test of maintainer/agent-guard/guard.sh and githooks/pre-push. The real tools are stubs: nothing is sent or wiped.
cd "$(dirname "$0")/../.." || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
mkdir "$D/guard" "$D/real"
for t in rclone gh fastboot; do
    ln -s "$PWD/maintainer/agent-guard/guard.sh" "$D/guard/$t"
    printf '#!/bin/sh\necho REAL "$@"\n' > "$D/real/$t"; chmod +x "$D/real/$t"
done
unset PIPA_OK
fail=0; n=0
err() { echo "agent_guard_test: $*"; fail=1; }
while read -r want cmd; do
    [ -n "$want" ] || continue
    n=$((n + 1))
    # shellcheck disable=SC2086
    out=$(PATH="$D/guard:$D/real:/usr/bin:/bin" $cmd 2>/dev/null); rc=$?
    case $want in
        pass) [ "$out" = "REAL ${cmd#* }" ] || err "should pass: $cmd (exit $rc)" ;;
        no)   [ $rc = 77 ] && [ -z "$out" ] || err "should be refused: $cmd (exit $rc, '$out')" ;;
    esac
done <<'EOF'
pass rclone lsjson gdrive:x
pass rclone config show pixeldrain
no rclone copy a.zip gdrive:x
no rclone --transfers 4 sync a gdrive:
no rclone delete gdrive:x
pass gh issue list -R a/b --state open
pass gh api repos/a/b/issues
pass gh pr view 3
no gh issue comment 3 -b hi
no gh issue -R a/b comment 3
no gh release create v1
no gh api repos/a/b/issues/3/comments -f body=hi
no gh api -X DELETE repos/a/b
no gh api -XPOST repos/a/b
pass fastboot devices
pass fastboot -s 123 getvar current-slot
pass fastboot -s 123 flash boot_b boot.img
pass fastboot boot x.img
no fastboot -w
no fastboot -s 123 erase userdata
no fastboot flash userdata x.img
no fastboot flashing lock
EOF
out=$(PIPA_OK=1 PATH="$D/guard:$D/real:/usr/bin:/bin" rclone copy a gdrive:); [ "$out" = "REAL copy a gdrive:" ] || err "PIPA_OK=1 does not pass"

# pre-push: name, url, "<local ref> <local sha> <remote ref> <remote sha>"
H=$PWD/maintainer/githooks/pre-push; new=$(git rev-parse HEAD); old=$(git rev-parse HEAD~1); z=0000000000000000000000000000000000000000
P=https://github.com/x/pipa-cos17-private.git
pp() { n=$((n + 1)); echo "refs/heads/m $4 refs/heads/m $5" | bash "$H" "$2" "$3" 2>/dev/null; [ $? = "$1" ] || err "pre-push $2 $3 ${4:0:7} ${5:0:7}: want exit $1"; }
pp 0 backup "$P" "$new" "$old"
pp 0 backup "$P" "$new" "$z"
pp 1 backup "$P" "$old" "$new"
pp 1 backup "$P" "$z" "$old"
pp 1 origin https://github.com/x/pipa-cos17-port.git "$new" "$old"
pp 1 backup https://github.com/x/other.git "$new" "$old"
PIPA_OK=1 pp 0 origin https://github.com/x/pipa-cos17-port.git "$new" "$old"
[ $fail = 0 ] && echo "agent_guard_test: OK ($n cases)"
exit $fail
