#!/usr/bin/env bash
# Self-check for the history settings `make claude` and `make antigravity` write,
# in an isolated HOME under the system temp dir.
#   bash tests/agent-history.sh
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"

fail=0
check() {
  local name="$1"; shift
  if "$@"; then
    echo "ok   - $name"
  else
    echo "FAIL - $name"
    fail=1
  fi
}

run() { env -u XDG_CONFIG_HOME make -s -C "$repo" HOME="$work" "$@" >/dev/null; }
is() { [ "$(jq -c "$2" "$1")" = "$3" ]; }

claude="$work/.claude/settings.json"
agy="$work/.gemini/antigravity-cli/settings.json"

run claude antigravity
check "claude: a fresh machine keeps 365 days" is "$claude" .cleanupPeriodDays 365
check "agy: a fresh machine has no prompt limit" is "$agy" .historySize -1

echo '{"cleanupPeriodDays": 30, "model": "opus"}' > "$claude"
echo '{"historySize": 2000, "theme": "dark"}' > "$agy"
run claude antigravity
check "claude: a shorter period is raised" is "$claude" .cleanupPeriodDays 365
check "claude: other keys survive" is "$claude" .model '"opus"'
check "agy: a limit is lifted" is "$agy" .historySize -1
check "agy: other keys survive" is "$agy" .theme '"dark"'
check "agy: the previous file is kept" is "$agy.bak" .historySize 2000

echo '{"cleanupPeriodDays": 9999}' > "$claude"
run claude antigravity
check "claude: a longer period is left alone" is "$claude" .cleanupPeriodDays 9999
check "agy: a second run changes nothing" is "$agy.bak" .historySize 2000

echo 'not json' > "$agy"
run antigravity
check "agy: an invalid file is left untouched" grep -qx 'not json' "$agy"

exit "$fail"
