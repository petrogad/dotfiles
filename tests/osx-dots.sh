#!/usr/bin/env bash
# Self-check for the Makefile `osx-dots` target, in an isolated HOME under the
# system temp dir.
#   bash tests/osx-dots.sh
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

run() { make -s -C "$repo" HOME="$1" osx-dots; }

shared="$work/shared home"
mkdir -p "$shared"
run "$shared" >/dev/null
check "no file yet: the shared LinearMouse config is linked" test -L "$shared/.config/linearmouse/linearmouse.json"
run "$shared" >/dev/null
check "a second run keeps the link" test -L "$shared/.config/linearmouse/linearmouse.json"

own="$work/own home"
mkdir -p "$own/.config/linearmouse"
echo '{"own": true}' > "$own/.config/linearmouse/linearmouse.json"
out="$(run "$own")"
check "own file: it is not replaced by a link" test ! -L "$own/.config/linearmouse/linearmouse.json"
check "own file: its content stays" grep -qx '{"own": true}' "$own/.config/linearmouse/linearmouse.json"
check "own file: a notice says so" grep -q 'leaving it alone' <<<"$out"
check "own file: the other configs are still linked" test -L "$own/.aerospace.toml"

# Older checkouts linked the whole folder, which makes the repo's file look like a real one.
folded="$work/folded home"
mkdir -p "$folded/.config"
stow --ignore ".DS_Store" --target="$folded" --dir="$repo" osx
check "folded link: the test starts from a linked folder" test -L "$folded/.config/linearmouse"
out="$(run "$folded")"
check "folded link: it becomes a link to the shared config" test -L "$folded/.config/linearmouse/linearmouse.json"
check "folded link: no notice" test -z "$out"

exit "$fail"
