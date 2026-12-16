#!/bin/bash
# Regression cases for the Claude Code guard hook ~/.claude/hooks/outward-guard.sh (blocks gotcha commands; since 2026-12-16 asks only
# before a tablet wipe, uploads/pushes run without a prompt). Cases: guard_cases.txt, "want|command", want = pass, ask or deny. Skipped when the hook is
# not installed (other machines, other agents).
H=${GUARD_HOOK:-$HOME/.claude/hooks/outward-guard.sh}
[ -f "$H" ] || { echo "guard_test: hook not installed, skipped"; exit 0; }
fail=0
while IFS='|' read -r want cmd; do
    [ -n "$want" ] || continue
    got=$(jq -nc --arg c "$cmd" '{tool_name:"Bash",tool_input:{command:$c}}' | bash "$H" | jq -r '.hookSpecificOutput.permissionDecision // empty')
    [ "${got:-pass}" = "$want" ] || { echo "guard_test: want $want, got ${got:-pass}: $cmd"; fail=1; }
done < "$(dirname "$0")/guard_cases.txt"
[ $fail = 0 ] && echo "guard_test: OK"
exit $fail
