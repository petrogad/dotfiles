#!/usr/bin/env bash
# Self-check for universal/.local/bin/agent-sync: a throwaway HOME with ~/agents
# and a "private dotfiles" repo, each cloned from a local bare remote.
#   bash tests/agent-sync.sh
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

export HOME="$work/home" TMPDIR="$work/tmp" AGENT_SYNC_LOG="$work/sync.log"
export GIT_CONFIG_GLOBAL="$work/gitconfig" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$TMPDIR"
git config --global user.name test
git config --global user.email test@example.invalid
git config --global init.defaultBranch main

fail=0
check() { if eval "$2"; then echo "ok   - $1"; else echo "FAIL - $1"; fail=1; fi; }

mkrepo() { # mkrepo <bare> <clone>
  git init -q --bare "$1"
  git clone -q "$1" "$2" 2>/dev/null
  git -C "$2" commit -q --allow-empty -m init
  git -C "$2" push -q origin main
}

mkrepo "$work/agents.git" "$HOME/agents"
mkrepo "$work/private.git" "$work/dotfiles-private"
mkdir -p "$work/dotfiles-private/home/.config/zsh/env.d" "$HOME/.config/zsh/env.d"
echo 'export X=1' > "$work/dotfiles-private/home/.config/zsh/env.d/private.zsh"
ln -s "$work/dotfiles-private/home/.config/zsh/env.d/private.zsh" "$HOME/.config/zsh/env.d/private.zsh"

# The script runs from its own dotfiles clone, as the stowed link does, so it fetches that one.
mkrepo "$work/dotfiles.git" "$work/dotfiles"
mkdir -p "$work/dotfiles/bin" "$HOME/.local/bin"
cp "$repo/universal/.local/bin/agent-sync" "$work/dotfiles/bin/agent-sync"
ln -s "$work/dotfiles/bin/agent-sync" "$HOME/.local/bin/agent-sync"
sync="$HOME/.local/bin/agent-sync"
git clone -q "$work/dotfiles.git" "$work/elsewhere"
git -C "$work/elsewhere" commit -q --allow-empty -m newer
git -C "$work/elsewhere" push -q origin main

# 1. No arguments: both ~/agents and the private repo (found through the stowed link) sync.
echo plan > "$HOME/agents/plan.md"
"$sync"
check "~/agents change pushed" '[ "$(git -C "$work/agents.git" log --format=%s -1 main)" != init ]'
check "private repo change pushed" '[ "$(git -C "$work/private.git" log --format=%s -1 main)" != init ]'
check "public dotfiles fetched" '[ "$(git -C "$work/dotfiles" log --format=%s -1 origin/main)" = newer ]'
check "public dotfiles not pulled, committed or pushed" '[ "$(git -C "$work/dotfiles" log --format=%s -1)" = init ] && [ -n "$(git -C "$work/dotfiles" status --porcelain)" ]'

# 2. A private repo on a branch is left alone; ~/agents still syncs.
git -C "$work/dotfiles-private" checkout -q -b feature
echo wip > "$work/dotfiles-private/wip.txt"
echo more >> "$HOME/agents/plan.md"
before="$(git -C "$work/private.git" rev-parse main)"
"$sync"
check "branch checkout not committed or pushed" '[ "$(git -C "$work/private.git" rev-parse main)" = "$before" ] && [ -n "$(git -C "$work/dotfiles-private" status --porcelain)" ]'
check "~/agents synced despite the skipped repo" '[ -z "$(git -C "$HOME/agents" status --porcelain)" ] && [ "$(git -C "$HOME/agents" rev-parse HEAD)" = "$(git -C "$work/agents.git" rev-parse main)" ]'
check "skip is logged" 'grep -q "not main; skip" "$AGENT_SYNC_LOG"'

# 3. Explicit arguments replace the defaults.
git -C "$work/dotfiles-private" checkout -q main
echo again >> "$HOME/agents/plan.md"
"$sync" "$work/dotfiles-private"
check "only the named dir synced" '[ -n "$(git -C "$HOME/agents" status --porcelain)" ]'

# 4. A missing directory is logged, not fatal.
"$sync" "$work/nope" "$HOME/agents"
check "missing dir logged" 'grep -q "nope is not a git repo" "$AGENT_SYNC_LOG"'
check "later dir still synced" '[ -z "$(git -C "$HOME/agents" status --porcelain)" ]'

# 5. Two local commits on a line the remote changed to the same end result: a rebase conflicts
#    halfway, a merge does not.
a="$HOME/agents" ok="$HOME/agents/.git/agent-sync-ok"
git clone -q "$work/agents.git" "$work/other"
remote() { git -C "$work/other" pull -q; echo "$1" > "$work/other/state.md"; git -C "$work/other" add -A; git -C "$work/other" commit -q -m "$1"; git -C "$work/other" push -q origin main; }
remote start; "$sync" "$a"
for v in half end; do echo $v > "$a/state.md"; git -C "$a" commit -qam $v; done
remote end
touch -t 202601010000 "$ok"
"$sync" "$a"
check "merged where a rebase conflicts" 'grep -q "merged origin/main" "$AGENT_SYNC_LOG" && [ "$(git -C "$a" rev-parse HEAD)" = "$(git -C "$work/agents.git" rev-parse main)" ]'
check "a sync updates the marker" '[ -z "$(find "$ok" -mmin +5)" ]'

# 6. A real conflict: nothing lost, nothing half-merged, and the marker keeps its age.
echo mine > "$a/state.md"; git -C "$a" commit -qam mine
remote theirs
touch -t 202601010000 "$ok"
"$sync" "$a"
check "conflict leaves the local commit and a clean tree" '[ "$(cat "$a/state.md")" = mine ] && [ -z "$(git -C "$a" status --porcelain)" ] && [ ! -e "$a/.git/MERGE_HEAD" ]'
check "the marker stays old" '[ -n "$(find "$ok" -mmin +5)" ]'

# 7. That conflict resolved by hand but not pushed yet, then the remote takes its change back. A
#    rebase would drop the merge, and extra.md with it, and put "mine" over the resolved text.
git -C "$a" merge -q origin/main >/dev/null 2>&1 || true
echo both > "$a/state.md"; echo x > "$a/extra.md"
git -C "$a" add -A; git -C "$a" commit -qm resolved
remote end
"$sync" "$a"
check "a hand-made merge is kept" '[ "$(cat "$a/state.md")" = both ] && [ -e "$a/extra.md" ]'

# 8. The script's own merge, when the push fails and the remote then goes back to an older text:
#    the older local edits must not win over that newer decision.
mkrepo "$work/c.git" "$work/c"
at() { echo "$2" > "$1/doc.md"; git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
at "$work/c" draft; git -C "$work/c" push -q origin main
git clone -q "$work/c.git" "$work/c2"
at "$work/c" wip; at "$work/c" final
at "$work/c2" final; git -C "$work/c2" push -q origin main
printf '#!/bin/sh\nexit 1\n' > "$work/c.git/hooks/pre-receive"; chmod +x "$work/c.git/hooks/pre-receive"
"$sync" "$work/c"
check "merged, push refused" '[ -n "$(git -C "$work/c" rev-list -n1 --merges origin/main..HEAD)" ] && grep -q "c: push failed" "$AGENT_SYNC_LOG"'
rm "$work/c.git/hooks/pre-receive"
at "$work/c2" draft; git -C "$work/c2" push -q origin main
"$sync" "$work/c"
check "the newer remote text survives the next run" '[ "$(git -C "$work/c.git" show main:doc.md)" = draft ] && [ "$(git -C "$work/c" rev-parse HEAD)" = "$(git -C "$work/c.git" rev-parse main)" ]'

# 9. A commit force-pushed away from the remote stays away, with and without newer work on both sides.
drop() { git -C "$work/c2" fetch -q; git -C "$work/c2" reset -q --hard origin/main; at "$work/c2" leaked; git -C "$work/c2" push -q origin main; "$sync" "$work/c"
  git -C "$work/c2" reset -q --hard HEAD~1; }
drop; git -C "$work/c2" push -q --force origin main
"$sync" "$work/c"
check "a removed commit is not pushed back" '[ -z "$(git -C "$work/c.git" log --format=%s main | grep leaked)" ] && [ "$(git -C "$work/c" rev-parse HEAD)" = "$(git -C "$work/c.git" rev-parse main)" ]'
drop; echo new > "$work/c2/new.md"; git -C "$work/c2" add -A; git -C "$work/c2" commit -qm new; git -C "$work/c2" push -q --force origin main
echo mine > "$work/c/mine.md"
"$sync" "$work/c"
check "nor when both sides have newer work, which is kept" '[ -z "$(git -C "$work/c.git" log --format=%s main | grep leaked)" ] && git -C "$work/c.git" cat-file -e main:new.md && git -C "$work/c.git" cat-file -e main:mine.md'

exit "$fail"
