#!/usr/bin/env bash
# Self-check for universal/.claude/hooks/secret-guard: it refuses commands that print a secret, and
# passes text that only mentions one.
#   bash tests/secret-guard.sh
set -uo pipefail

V=vault  # kept apart from op:// for the public guard
hook="$(cd "$(dirname "$0")/.." && pwd)/universal/.claude/hooks/secret-guard"; bad=0
guard() { # guard deny|allow <command>
  out=$(jq -n --arg c "$2" '{tool_name:"Bash",tool_input:{command:$c}}' | "$hook") || out="hook failed"
  got=allow; [ -n "$out" ] && got=deny
  [ "$got" = "$1" ] || { bad=1; printf 'FAIL want %s, got %s: %s\n' "$1" "$got" "$2"; }
}
guard deny 'op read op://$V/x/y'
guard deny 'cd a && op read op://$V/x/y | head -c 4'
guard deny 'echo "token: $(op read op://$V/x/y)"'
guard deny 'echo "a; b" ; op read op://$V/x/y'
guard deny "echo it\\'s; op read op://$V/x/y; echo that\\'s"
guard deny "echo \"it's\"; op read op://$V/x/y; echo \"that's\""
guard deny 'T=$(op read op://$V/x/y); echo $T'
guard deny 'FOO=1 sudsy get prod KEY'
guard deny "ssh dev 'op read op://$V/x/y'"
guard deny 'bash -c "cd x; op read op://$V/x/y"'
guard deny $'cat > f <<EOF\n$(op read op://$V/x/y)\nEOF'
guard deny $'bash <<\'EOF\'\nop read op://$V/x/y\nEOF'
guard deny $'echo hi\nop item get foo --fields password --reveal'
guard deny $'cat > f <<\'EOF\'\nhello\nEOF\nop read op://$V/x/y'
guard deny 'sops -d secrets.yaml'
guard deny "xargs -I{} sh -c 'op read {}' < refs"
guard allow "grep -rnE 'sudsy get|op read|sops -d' ."
guard allow 'rg "op inject|op read" docs'
guard allow $'git commit -m "docs: how secrets load\n\nop read is blocked by the hook; use op run"'
guard allow $'cat > README.md <<\'EOF\'\nRun this yourself:\nop read op://$V/x/y\nEOF'
guard allow 'op run --env-file .env -- node server.js'
guard allow 'git log --oneline | head'
[ $bad = 0 ] && echo "all passed"; exit $bad
