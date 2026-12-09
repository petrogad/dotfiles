#!/usr/bin/env bash
# Self-check for universal/.local/bin/{db-clone,db-drop,db-ls}.
# Uses stubbed psql/createdb/dropdb binaries in a temp dir so no real Postgres
# server is touched.
#   bash tests/db-clone.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
bin_dir="$root/universal/.local/bin"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

stub_bin="$tmp/bin"
state_dir="$tmp/dbs"
log_file="$tmp/calls.log"
mkdir -p "$stub_bin" "$state_dir"
: > "$log_file"

cat > "$stub_bin/createdb" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
echo "createdb $*" >> "$STUB_LOG"
if [ -f "$STUB_STATE/.fail_next_create" ]; then
  rm -f "$STUB_STATE/.fail_next_create"
  echo "createdb: database creation failed: source database is being accessed" >&2
  exit 1
fi
tmpl=""
while [ $# -gt 0 ]; do
  case "$1" in
    -T) tmpl="$2"; shift 2 ;;
    *) db="$1"; shift ;;
  esac
done
[ -f "$STUB_STATE/$tmpl" ] || { echo "createdb: template '$tmpl' does not exist" >&2; exit 1; }
[ ! -f "$STUB_STATE/$db" ] || { echo "createdb: database '$db' already exists" >&2; exit 1; }
touch "$STUB_STATE/$db"
STUB

cat > "$stub_bin/dropdb" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
echo "dropdb $*" >> "$STUB_LOG"
db=""
while [ $# -gt 0 ]; do
  case "$1" in
    --if-exists|--force|-f) shift ;;
    *) db="$1"; shift ;;
  esac
done
rm -f "$STUB_STATE/$db"
STUB

cat > "$stub_bin/psql" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
echo "psql $*" >> "$STUB_LOG"
db_var=""
prefix_var=""
sql=""
while [ $# -gt 0 ]; do
  case "$1" in
    -v)
      case "$2" in
        db=*) db_var="${2#db=}" ;;
        prefix=*) prefix_var="${2#prefix=}" ;;
      esac
      shift 2
      ;;
    -c)
      sql="$2"
      case "$sql" in
        *":'"*) echo "psql stub: -c does not expand psql variables; use stdin" >&2; exit 1 ;;
      esac
      shift 2
      ;;
    -d) shift 2 ;;
    -*) shift ;;
    *) shift ;;
  esac
done
if [ -n "$db_var" ]; then
  [ -f "$STUB_STATE/$db_var" ] && echo "1"
  exit 0
fi
# db-ls query simulation
for f in "$STUB_STATE"/*; do
  [ -e "$f" ] || continue
  name="$(basename "$f")"
  case "$name" in *_seed) continue ;; esac
  if [ -n "$prefix_var" ]; then
    # prefix_var is like 'app\_%' — unescape \_ and drop trailing %
    raw="${prefix_var%\%}"
    raw="${raw//\\_/_}"
    case "$name" in "$raw"*) echo "$name" ;; esac
  else
    echo "$name"
  fi
done | sort
STUB

chmod +x "$stub_bin"/*

export PATH="$stub_bin:$PATH"
export STUB_STATE="$state_dir"
export STUB_LOG="$log_file"
export DB_CLONE_RETRY_SLEEP=0

fails=0
check() { # check <description> <expected> <actual>
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: expected '$2', got '$3'"
    fails=$((fails + 1))
  fi
}

# 1. Missing PGHOST/PGUSER fails loudly
(unset PGHOST PGUSER; "$bin_dir/db-clone" app feat >/dev/null 2>&1) && rc=0 || rc=$?
check "db-clone fails without PGHOST/PGUSER" "1" "$rc"

export PGHOST="pg.example.test"
export PGUSER="dev"
touch "$state_dir/app_seed" "$state_dir/other_seed"

# 2. Clones and converts slashes to dashes
out=$("$bin_dir/db-clone" app feat/login)
check "db-clone creates branch db and prints URL" "postgres://dev@pg.example.test:5432/app_feat-login" "$out"
check "branch db exists" "yes" "$([ -f "$state_dir/app_feat-login" ] && echo yes || echo no)"

# 3. Idempotent second call reuses existing DB without calling createdb again
before=$(grep -c '^createdb ' "$log_file" || true)
out=$("$bin_dir/db-clone" app feat/login)
after=$(grep -c '^createdb ' "$log_file" || true)
check "db-clone is idempotent" "postgres://dev@pg.example.test:5432/app_feat-login" "$out"
check "idempotent call skips createdb" "$before" "$after"

# 4. --fresh drops with --force and re-clones
out=$("$bin_dir/db-clone" --fresh app feat/login)
check "db-clone --fresh prints URL" "postgres://dev@pg.example.test:5432/app_feat-login" "$out"
check "db-clone --fresh invoked dropdb --force" "1" "$(grep -c '^dropdb --if-exists --force app_feat-login$' "$log_file")"

# 5. --suffix appends _<id>
out=$("$bin_dir/db-clone" --suffix node2 app feat/login)
check "db-clone --suffix creates suffixed db" "postgres://dev@pg.example.test:5432/app_feat-login_node2" "$out"

# 6. Retries once across refresh-seed contention
touch "$state_dir/.fail_next_create"
out=$("$bin_dir/db-clone" app retry-case)
check "db-clone retries once on transient failure" "postgres://dev@pg.example.test:5432/app_retry-case" "$out"

# 7. Refuses seed target and overlong identifiers
"$bin_dir/db-clone" app seed >/dev/null 2>&1 && rc=0 || rc=$?
check "db-clone refuses branch=seed" "2" "$rc"
"$bin_dir/db-clone" app "a12345678901234567890123456789012345678901234567890123456789012345" >/dev/null 2>&1 && rc=0 || rc=$?
check "db-clone rejects >63-byte db name" "2" "$rc"

# 8. db-ls lists clones excluding *_seed and filters by project
"$bin_dir/db-clone" other branch1 >/dev/null
all_dbs=$("$bin_dir/db-ls" | tr '\n' ',')
check "db-ls lists all non-seed clones" "app_feat-login,app_feat-login_node2,app_retry-case,other_branch1," "$all_dbs"
app_dbs=$("$bin_dir/db-ls" app | tr '\n' ',')
check "db-ls <project> filters to project" "app_feat-login,app_feat-login_node2,app_retry-case," "$app_dbs"

# 9. db-drop respects --suffix, --force, and refuses seed
"$bin_dir/db-drop" app seed >/dev/null 2>&1 && rc=0 || rc=$?
check "db-drop refuses branch=seed" "2" "$rc"
"$bin_dir/db-drop" --suffix node2 app feat/login
check "db-drop --suffix removes suffixed db" "no" "$([ -f "$state_dir/app_feat-login_node2" ] && echo yes || echo no)"
check "db-drop --suffix leaves base db" "yes" "$([ -f "$state_dir/app_feat-login" ] && echo yes || echo no)"
"$bin_dir/db-drop" --force app feat/login
check "db-drop --force passes --force" "1" "$(grep -c '^dropdb --if-exists --force app_feat-login$' "$log_file" | awk '{print ($1>=2)?1:0}')"

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
