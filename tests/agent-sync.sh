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

# 5. A sync updates the marker the stale-check hook reads. A conflict loses nothing, leaves nothing
#    half-done, and lets the marker age.
a="$HOME/agents" ok="$HOME/agents/.git/agent-sync-ok"
old() { [ -n "$(find "$ok" -mmin +5)" ]; }
pushed() { [ "$(git -C "$1" rev-parse HEAD)" = "$(git -C "$2" rev-parse main)" ]; }
at() { echo "$2" > "$1/${3:-state.md}"; git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
git clone -q "$work/agents.git" "$work/other"
remote() { git -C "$work/other" pull -q; at "$work/other" "$1"; git -C "$work/other" push -q origin main; }
remote start
touch -t 202601010000 "$ok"
"$sync" "$a"
check "a sync updates the marker" '! old'
at "$a" mine; remote theirs
touch -t 202601010000 "$ok"
"$sync" "$a"
check "conflict leaves the local commit and a clean tree" '[ "$(cat "$a/state.md")" = mine ] && [ -z "$(git -C "$a" status --porcelain)" ] && [ ! -d "$a/.git/rebase-merge" ]'
check "the marker stays old" old

# 6. That conflict merged by hand. A rebase would drop the merge, with extra.md and the resolved text.
resolve() { git -C "$a" fetch -q; git -C "$a" merge -q origin/main >/dev/null 2>&1 || true; echo "$1" > "$a/extra.md"; at "$a" "$1"; }
resolve both; remote start
"$sync" "$a"
check "kept, not pushed, when the remote moved on" '[ "$(cat "$a/state.md")" = both ] && [ -e "$a/extra.md" ] && old && grep -q "merge again by hand" "$AGENT_SYNC_LOG"'
resolve again
"$sync" "$a"
check "pushed when it holds the remote as it is now" 'pushed "$a" "$work/agents.git" && ! old'

# 7. A commit force-pushed away from the remote (a leaked file, say) is never pushed back.
c="$work/c" bare="$work/c.git" c2="$work/c2"
mkrepo "$bare" "$c"; at "$c" draft; git -C "$c" push -q origin main; git clone -q "$bare" "$c2"
gone() { ! git -C "$bare" log --format=%s main | grep -q leaked; }
leak() { git -C "$c2" fetch -q; git -C "$c2" reset -q --hard origin/main; "$@"; git -C "$c2" push -q origin main; "$sync" "$c"; git -C "$c2" reset -q --hard "$keep"; }
branchleak() { git -C "$c2" checkout -q -b side; at "$c2" leaked side.md; git -C "$c2" checkout -q main; at "$c2" more more.md; git -C "$c2" merge -q --no-edit side; git -C "$c2" branch -qD side; }
rewind() { git -C "$c2" push -q --force origin main; }
keep="$(git -C "$c2" rev-parse HEAD)"

leak at "$c2" leaked; rewind; "$sync" "$c"
check "removed commit" 'gone && pushed "$c" "$bare"'
leak at "$c2" leaked; at "$c2" new new.md; keep="$(git -C "$c2" rev-parse HEAD)"; rewind; echo mine > "$c/mine.md"; "$sync" "$c"
check "removed commit, newer work on both sides kept" 'gone && git -C "$bare" cat-file -e main:new.md && git -C "$bare" cat-file -e main:mine.md'
keep="$(git -C "$bare" rev-parse main)"; leak branchleak; rewind; "$sync" "$c"
check "removed merge" 'gone && pushed "$c" "$bare"'
leak at "$c2" leaked; rewind; at "$c" edited; "$sync" "$c"
check "removed commit that a local edit builds on: stops, keeps the edit" 'gone && [ "$(cat "$c/state.md")" = edited ]'
git -C "$c" reset -q --hard "$keep"; "$sync" "$c"
leak at "$c2" leaked; rewind
git -C "$c" checkout -q -b side; at "$c" side side.md; git -C "$c" checkout -q main; at "$c" more more.md; git -C "$c" merge -q --no-edit side; mine="$(git -C "$c" rev-parse HEAD)"; "$sync" "$c"
check "removed commit under a merge made here: stops, keeps the merge" 'gone && [ "$(git -C "$c" rev-parse HEAD)" = "$mine" ]'

exit "$fail"
