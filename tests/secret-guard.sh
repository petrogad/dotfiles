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
# Shapes that fooled an earlier version, which tried to read all of shell.
guard deny 'echo "$(op read "op://$V/x/y")"'
guard deny 'echo "$(echo $(date); op read op://$V/x/y)"'
guard deny $'cd a && \\\nop read op://$V/x/y'
guard deny 'sudo op item get "My Secret" --reveal'
guard deny $'# don\'t\nop read op://$V/x/y\n# can\'t'
guard deny "echo \$'\\''; op read op://\$V/x/y; echo a\\'"
guard deny $'bash<<\'EOF\'\nop read op://$V/x/y\nEOF'
guard deny $'. /dev/stdin <<\'EOF\'\nop read op://$V/x/y\nEOF'
guard deny $'x=$((1 << 1))\nop read op://$V/x/y\necho 1'
guard deny $'cat <<\'EOF\' | sh\nop read op://$V/x/y\nEOF'
guard deny $'cat > f.sh <<\'EOF\'\nop read op://$V/x/y\nEOF\nsh f.sh'
guard deny "rg '--pre' x 'a|op read b'"
guard allow "grep -rnE 'sudsy get|op read|sops -d' ."
guard allow 'grep -rn "op read" docs/env'
guard allow "ssh dev \"grep -rn 'op read' docs\""
guard allow $'git -C repo commit -m "$(cat <<\'EOF\'\ndocs: secrets\n\nop read is blocked\nEOF\n)" && git push'
guard allow $'cat >> $S/notes.md <<\'EOF\'\nsops -d prints it\nEOF\nwc -l $S/notes.md'
guard allow 'rg "op inject|op read" docs'
guard allow $'git commit -m "docs: how secrets load\n\nop read is blocked by the hook; use op run"'
guard allow $'cat > README.md <<\'EOF\'\nRun this yourself:\nop read op://$V/x/y\nEOF'
guard allow 'op run --env-file .env -- node server.js'
guard allow 'git log --oneline | head'
[ $bad = 0 ] && echo "all passed"; exit $bad
