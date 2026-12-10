#!/usr/bin/env bash
# Self-check for universal/.claude/hooks/review-nudge.
#   bash tests/review-nudge.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
hook="$root/universal/.claude/hooks/review-nudge"
fails=0
url="https://github.com/example/demo/pull/42"

check() { # check <description> <expected> <actual>
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$2', got '$3'"; fails=$((fails + 1)); fi
}
# nudge <tool_name> <tool_input json> <tool_response json> -> nudge | quiet
nudge() {
  out="$(jq -n --arg t "$1" --argjson i "$2" --argjson r "$3" \
    '{hook_event_name:"PostToolUse",tool_name:$t,tool_input:$i,tool_response:$r}' | "$hook")"
  if echo "$out" | grep -q 'review-issue-pr --pr 42'; then echo nudge; elif [ -z "$out" ]; then echo quiet; else echo "?$out"; fi
}

# Built up front: macOS bash 3.2 brace-expands {"a":1,"b":2} inside "$(...)".
ok_out="$(jq -nc --arg u "$url" '{stdout: ($u + "\n"), stderr: ""}')"
view_out="$(jq -nc --arg u "$url" '{stdout: $u}')"
t3_out="$(jq -nc --arg u "$url" '[{type: "text", text: ("Created " + $u)}]')"
exists_out="$(jq -nc --arg u "$url" '{stdout: "", stderr: ("a pull request for branch \"x\" already exists:\n" + $u)}')"
read_out="$(jq -nc --arg u "$url" '{content: $u}')"

check "gh pr create with a URL nudges" nudge \
  "$(nudge Bash '{"command":"gh pr create --fill"}' "$ok_out")"
check "failed gh pr create stays quiet" quiet \
  "$(nudge Bash '{"command":"gh pr create --fill"}' '{"stdout":"","stderr":"no commits"}')"
check "gh pr create on a branch with a PR stays quiet" quiet \
  "$(nudge Bash '{"command":"gh pr create --fill"}' "$exists_out")"
check "gh pr view stays quiet" quiet \
  "$(nudge Bash '{"command":"gh pr view 42"}' "$view_out")"
check "T3 pull_request_create nudges" nudge \
  "$(nudge mcp__t3-code__pull_request_create '{"title":"x"}' "$t3_out")"
check "other tools stay quiet" quiet \
  "$(nudge Read '{"file_path":"/x"}' "$read_out")"

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
