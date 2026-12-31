# Homebrew's libpq (psql, createdb, dropdb for db-clone) is keg-only on macOS.
# Guarded on the directory existing, so this is a no-op on Linux.
for _libpq_bin in /opt/homebrew/opt/libpq/bin /usr/local/opt/libpq/bin; do
  if [[ -d "$_libpq_bin" ]]; then
    path=("$_libpq_bin" "${(@)path:#}")
    break
  fi
done
unset _libpq_bin
