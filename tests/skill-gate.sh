#!/usr/bin/env bash
# Self-check for universal/.claude/hooks/skill-gate. Builds throwaway transcripts and repos.
#   bash tests/skill-gate.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
hook="$root/universal/.claude/hooks/skill-gate"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0

check() { # check <description> <expected> <actual>
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$2', got '$3'"; fails=$((fails + 1)); fi
}
# decision <transcript> <cwd> <prompt> [subagent_type] -> deny | allow
decision() {
  out="$(jq -n --arg t "$1" --arg c "$2" --arg p "$3" --arg s "${4:-general-purpose}" \
    '{tool_name:"Agent",transcript_path:$t,cwd:$c,tool_input:{prompt:$p,subagent_type:$s}}' | "$hook")"
  if echo "$out" | grep -q '"deny"'; then echo deny; else echo allow; fi
}

plain="$tmp/plain"; mkdir -p "$plain/.git"
repo="$tmp/repo"; mkdir -p "$repo/.git" "$repo/.agents/skills/repo-local-stack"
printf -- '---\nname: repo-local-stack\ndescription: Bring up the stack.\n---\n' > "$repo/.agents/skills/repo-local-stack/SKILL.md"

echo '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Agent","input":{"prompt":"x"}}]}}' > "$tmp/one-spawn.jsonl"
: > "$tmp/fresh.jsonl"

check "a repo without skills needs no skills line"  allow "$(decision "$tmp/fresh.jsonl" "$plain" "do it")"
check "a second spawn has no extra condition"       allow "$(decision "$tmp/one-spawn.jsonl" "$repo" "Load repo-local-stack first")"
check "brief naming no repo skill is denied"        deny  "$(decision "$tmp/fresh.jsonl" "$repo" "build the page")"
check "brief naming the repo skill is allowed"      allow "$(decision "$tmp/fresh.jsonl" "$repo/sub" "Load repo-local-stack first")"
check "'Skills: none apply' is allowed"             allow "$(decision "$tmp/fresh.jsonl" "$repo" "Skills: none apply. Fix it")"
check "lookup agents skip the brief check"          allow "$(decision "$tmp/fresh.jsonl" "$repo" "find X" Explore)"
agenthome="$tmp/agenthome"; mkdir -p "$agenthome/.claude/agents"
printf -- '---\nname: reviewer\ntools:\n  - Read\nskills:\n  - review-rubric\n---\nbody\n' > "$agenthome/.claude/agents/reviewer.md"
printf -- '---\nname: worker\nskills: []\n---\nbody\n' > "$agenthome/.claude/agents/worker.md"
printf -- '---\nname: inline-one\nskills: [review-rubric]\n---\n' > "$agenthome/.claude/agents/other-file-name.md"
check "agent type that preloads skills skips it"    allow "$(HOME="$agenthome" decision "$tmp/fresh.jsonl" "$repo" "review it" reviewer)"
check "inline skills list, name not file name"      allow "$(HOME="$agenthome" decision "$tmp/fresh.jsonl" "$repo" "review it" inline-one)"
check "agent type with empty skills is checked"     deny  "$(HOME="$agenthome" decision "$tmp/fresh.jsonl" "$repo" "build it" worker)"
check "unknown agent type is checked"               deny  "$(HOME="$agenthome" decision "$tmp/fresh.jsonl" "$repo" "build it" nobody)"
mkdir -p "$repo/.claude/agents" && cp "$agenthome/.claude/agents/reviewer.md" "$repo/.claude/agents/"
mkdir -p "$tmp/emptyhome"
check "repo's own agent definitions count"          allow "$(HOME="$tmp/emptyhome" decision "$tmp/fresh.jsonl" "$repo/sub" "review it" reviewer)"
ln -s "$tmp/gone.md" "$agenthome/.claude/agents/aaa-dangling.md"
check "a dangling agent link does not skip the gate" deny "$(HOME="$agenthome" decision "$tmp/fresh.jsonl" "$repo" "build it" worker 2>/dev/null)"
rm -rf "$repo/.claude"
fakehome="$tmp/home"; mkdir -p "$fakehome/.claude/skills/global-skill" "$fakehome/dev"
printf -- '---\nname: global-skill\ndescription: g\n---\n' > "$fakehome/.claude/skills/global-skill/SKILL.md"
check "global skills in ~ are not repo skills"      allow "$(HOME="$fakehome" decision "$tmp/fresh.jsonl" "$fakehome/dev" "do it")"
mkdir -p "$tmp/wt/.bare" && mv "$repo" "$tmp/wt/main"
check ".bare root uses the main worktree's skills"  deny  "$(decision "$tmp/fresh.jsonl" "$tmp/wt" "build the page")"
out="$(echo 'not json' | "$hook" 2>&1)" && rc=0 || rc=$?
check "a hook error allows the call, exit 1"        "1" "$rc"

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
