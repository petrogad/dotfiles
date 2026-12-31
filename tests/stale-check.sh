#!/usr/bin/env bash
# Self-check for universal/.claude/hooks/stale-check, in a throwaway HOME and dotfiles clone.
#   bash tests/stale-check.sh
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
work="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$work"' EXIT
export HOME="$work/home" GIT_CONFIG_GLOBAL="$work/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name test
git config --global user.email test@example.invalid
git config --global init.defaultBranch main

fail=0
check() { if eval "$2"; then echo "ok   - $1"; else echo "FAIL - $1: $out"; fail=1; fi; }

git init -q --bare "$work/dotfiles.git"
git clone -q "$work/dotfiles.git" "$work/dotfiles" 2>/dev/null
dots="$work/dotfiles" priv="$work/dotfiles-private"
mkdir -p "$dots/universal/.agents" "$dots/hooks" "$priv/agents" "$HOME/.agents" "$HOME/.claude/hooks"
cp "$repo/universal/.claude/hooks/stale-check" "$dots/hooks/"
echo rules > "$dots/universal/.agents/AGENTS.md"
echo private > "$priv/agents/AGENTS.md"
git -C "$dots" add -A && git -C "$dots" commit -q -m init && git -C "$dots" push -q origin main
ln -s "$dots/hooks/stale-check" "$HOME/.claude/hooks/stale-check"
touch -t 202001010000 "$dots/universal/.agents/AGENTS.md" "$priv/agents/AGENTS.md"
echo built > "$HOME/.agents/AGENTS.md"
run() { out="$("$HOME/.claude/hooks/stale-check" </dev/null)"; }

run; check "silent when current" '[ -z "$out" ]'

touch -t 203801010000 "$priv/agents/AGENTS.md"
run; check "private overlay newer than the built file" '[[ "$out" == *"make -C $dots agents"* ]]'

git clone -q "$work/dotfiles.git" "$work/elsewhere"
for i in 1 2; do git -C "$work/elsewhere" commit -q --allow-empty -m "$i"; done
git -C "$work/elsewhere" push -q origin main
git -C "$dots" fetch -q origin main
echo local >> "$dots/universal/.agents/AGENTS.md"
run; check "behind main, local edits or not" '[[ "$out" == *"2 commits behind main"*"make -C $dots update"* ]]'

git -C "$dots" checkout -q -b feature
mkdir -p "$HOME/agents/.git" && touch "$HOME/agents/.git/agent-sync-ok"
run; check "silent when ~/agents synced just now" '[ -z "$out" ]'
touch -t 202601020304 "$HOME/agents/.git/agent-sync-ok"
run; check "says since when ~/agents has not synced" '[[ "$out" == *"not synced since 2026-01-02 03:04"* ]]'
mkdir -p "$HOME/.local/state"
printf '%s\n' "1 agent-sync: $HOME/agents: rebase conflict" "2 agent-sync: $priv: sync ok" > "$HOME/.local/state/agent-sync.log"
run; check "gives the reason for ~/agents, not another repo's sync ok" '[[ "$out" == *"rebase conflict" && "$out" != *"sync ok"* ]]'
check "names the command that checks again" '[[ "$out" == *"run: agent-sync; $HOME/.claude/hooks/stale-check "* ]]'
rm -r "$HOME/agents"
run; check "silent on a branch" '[ -z "$out" ]'

exit "$fail"
