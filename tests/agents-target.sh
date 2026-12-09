#!/usr/bin/env bash
# Self-check for the Makefile `agents` target in an isolated HOME.
#   bash tests/agents-target.sh
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

fake_home="$work/home"
fake_priv="$work/private"
mkdir -p "$fake_home/.codex" "$fake_priv/agents/skills/priv-demo"

cat > "$fake_priv/agents/AGENTS.md" <<'EOF'
## Private test overlay

Private test line.
EOF

cat > "$fake_priv/agents/skills/priv-demo/SKILL.md" <<'EOF'
---
name: priv-demo
description: Test private skill.
---
EOF

# Seed Codex with an installer-marked block to verify it is preserved.
cat > "$fake_home/.codex/AGENTS.md" <<'EOF'
<!-- demo-installer:start -->
Installer block stays.
<!-- demo-installer:end -->
EOF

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

make -s -C "$repo" HOME="$fake_home" PRIVATE="$fake_priv" agents

built="$fake_home/.agents/AGENTS.md"
check "built AGENTS.md exists" test -f "$built"
check "built AGENTS.md includes public content" grep -q '^# Agent instructions' "$built"
check "built AGENTS.md includes private overlay" grep -q 'Private test line.' "$built"

check "~/.claude/CLAUDE.md symlinks to built AGENTS.md" test "$(readlink "$fake_home/.claude/CLAUDE.md")" = "$built"
check "~/.gemini/GEMINI.md symlinks to built AGENTS.md" test "$(readlink "$fake_home/.gemini/GEMINI.md")" = "$built"

check "Codex copy includes built AGENTS.md" grep -q 'Private test line.' "$fake_home/.codex/AGENTS.md"
check "Codex copy preserves installer block" grep -q 'Installer block stays.' "$fake_home/.codex/AGENTS.md"
check "Codex AGENTS.md is a real file, not a symlink" test ! -L "$fake_home/.codex/AGENTS.md"

for dir in \
  "$fake_home/.agents/skills" \
  "$fake_home/.claude/skills" \
  "$fake_home/.gemini/config/skills" \
  "$fake_home/.gemini/skills"; do
  check "public skill stowed in ${dir#"$fake_home/"}" test -L "$dir/agent-docs"
  check "public SKILL.md readable in ${dir#"$fake_home/"}" test -f "$dir/agent-docs/SKILL.md"
  check "private skill stowed in ${dir#"$fake_home/"}" test -L "$dir/priv-demo"
  check "private SKILL.md readable in ${dir#"$fake_home/"}" test -f "$dir/priv-demo/SKILL.md"
done

# Simulate T3 Code's isolated GEMINI_HOME linking ~/.gemini/GEMINI.md and ~/.gemini/config/skills.
profile="$work/t3-profile"
mkdir -p "$profile/config"
ln -s "$fake_home/.gemini/GEMINI.md" "$profile/GEMINI.md"
ln -s "$fake_home/.gemini/config/skills" "$profile/config/skills"
check "T3 profile GEMINI.md resolves" grep -q 'Private test line.' "$profile/GEMINI.md"
check "T3 profile skill resolves through symlinked dir" test -f "$profile/config/skills/agent-docs/SKILL.md"

# Real ~/.gemini/GEMINI.md is preserved, not overwritten.
rm "$fake_home/.gemini/GEMINI.md"
echo "hand-written gemini rules" > "$fake_home/.gemini/GEMINI.md"
out="$(make -s -C "$repo" HOME="$fake_home" PRIVATE="$fake_priv" agents)"
check "real ~/.gemini/GEMINI.md is left alone" grep -q 'hand-written gemini rules' "$fake_home/.gemini/GEMINI.md"
check "real ~/.gemini/GEMINI.md prints notice" grep -q 'exists and is not a symlink' <<<"$out"
rm "$fake_home/.gemini/GEMINI.md"

# Oversized built file triggers the 24,000-byte warning.
python3 -c 'print("x" * 25000)' > "$fake_priv/agents/AGENTS.md"
out="$(make -s -C "$repo" HOME="$fake_home" PRIVATE="$fake_priv" agents)"
check "oversized built AGENTS.md warns about 24000-byte cap" grep -q '24000 bytes' <<<"$out"

exit "$fail"
