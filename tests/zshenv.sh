#!/usr/bin/env bash
# Self-check for universal/.config/zsh/zshenv and the `make zshenv` target.
# Runs against a temp HOME so your real ~/.zshenv is never touched.
#   bash tests/zshenv.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fails=0
check() { # check <description> <expected> <actual>
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: expected '$2', got '$3'"
    fails=$((fails + 1))
  fi
}

# 1. Missing ~/.zshenv gets created cleanly
h1="$tmp/home1"
mkdir -p "$h1"
HOME="$h1" make -C "$root" --no-print-directory zshenv >/dev/null
check "creates ~/.zshenv when missing" "1" "$(grep -c 'source ~/.config/zsh/zshenv' "$h1/.zshenv")"

# 2. Existing ~/.zshenv (e.g. installer line) gets prepended, preserving content
h2="$tmp/home2"
mkdir -p "$h2"
printf '# Installer\n. "/example/env"\n' > "$h2/.zshenv"
HOME="$h2" make -C "$root" --no-print-directory zshenv >/dev/null
check "prepends source line to existing ~/.zshenv" "1" "$(grep -c 'source ~/.config/zsh/zshenv' "$h2/.zshenv")"
check "preserves existing installer line" "1" "$(grep -c '/example/env' "$h2/.zshenv")"

# 3. Re-running make zshenv is idempotent
before=$(cat "$h2/.zshenv")
HOME="$h2" make -C "$root" --no-print-directory zshenv >/dev/null
after=$(cat "$h2/.zshenv")
check "make zshenv is idempotent" "$before" "$after"

# 4. Non-interactive `zsh -c` loads env.d/*.zsh and ~/.local/bin
h3="$tmp/home3"
mkdir -p "$h3/.config/zsh/env.d" "$h3/.local/bin"
cp "$root/universal/.config/zsh/zshenv" "$h3/.config/zsh/zshenv"
cat > "$h3/.config/zsh/env.d/test.zsh" <<'EOF'
export ZSHENV_TEST_VAR="loaded-ok"
EOF
HOME="$h3" make -C "$root" --no-print-directory zshenv >/dev/null

val=$(HOME="$h3" ZDOTDIR="$h3" zsh -c 'printf "%s" "${ZSHENV_TEST_VAR:-}"')
check "non-interactive zsh -c loads env.d exports" "loaded-ok" "$val"

has_local=$(HOME="$h3" ZDOTDIR="$h3" zsh -c 'case ":$PATH:" in *":$HOME/.local/bin:"*) echo yes ;; *) echo no ;; esac')
check "non-interactive zsh -c includes ~/.local/bin on PATH" "yes" "$has_local"

# 5. One-string commands (ssh, zsh -c) pass an unmatched glob on; scripts keep zsh's error.
val=$(cd "$h3" && HOME="$h3" ZDOTDIR="$h3" zsh -c 'echo --include=*.nope' 2>&1 || true)
check "zsh -c passes an unmatched glob on" "--include=*.nope" "$val"
echo 'echo --include=*.nope' > "$h3/script.zsh"
val=$(cd "$h3" && HOME="$h3" ZDOTDIR="$h3" zsh script.zsh >/dev/null 2>&1 && echo passed || echo stopped)
check "a zsh script still stops on an unmatched glob" "stopped" "$val"
val=$(HOME="$h3" ZDOTDIR="$h3" zsh -c 'echo $?')
check "zshenv leaves no failure status behind" "0" "$val"

# 6. Loaded again under SH_WORD_SPLIT, as agent shells do: a PATH entry with a space stays whole,
#    and an empty one (which means the current directory) is dropped.
val=$(HOME="$h3" ZDOTDIR="$h3" zsh -c 'setopt SH_WORD_SPLIT; PATH="/a b/c::/usr/bin:/bin"; . "$HOME/.config/zsh/zshenv"; case ":$PATH:" in *::*) echo empty ;; *":/a b/c:"*) echo whole ;; *) echo split ;; esac')
if [ -d /opt/homebrew/bin ]; then check "PATH survives a second load" "whole" "$val"; fi

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
