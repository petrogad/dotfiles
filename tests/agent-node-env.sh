#!/usr/bin/env bash
# Self-check for universal/.claude/hooks/agent-node-env: an agent's zsh passes on a glob that matches
# nothing and splits an unquoted variable, as bash does.
#   bash tests/agent-node-env.sh
set -euo pipefail

hook="$(cd "$(dirname "$0")/.." && pwd)/universal/.claude/hooks/agent-node-env"
command -v zsh >/dev/null || { echo "skip: zsh not installed"; exit 0; }
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

CLAUDE_ENV_FILE="$tmp/env" HOME=/nonexistent "$hook"
got="$(cd "$tmp" && zsh -fc 'source ./env; echo --include=*.nomatch; F="a b"; for x in $F; do echo "<$x>"; done' 2>&1 | tr '\n' ' ')"
want='--include=*.nomatch <a> <b> '
if [ "$got" = "$want" ]; then echo "ok"; else echo "FAIL: expected '$want', got '$got'"; exit 1; fi
