#!/usr/bin/env bash
# Restore test for the weekly backup (ADR-020, control #15).
#
# Rebuilds the schema from supabase/migrations in a throwaway Postgres,
# loads the data-only dump into it, and checks that every table has the
# same row count as the live database had at dump time.
#
# Usage: restore-check.sh <dump file> <expected counts file>
#   TEST_DB_URL  connection string of the throwaway database (superuser)
#
# Prints only PASS/FAIL per table, never row counts or data, because
# workflow logs become public when the repo does.
set -euo pipefail

DUMP="$1"
EXPECTED="$2"
: "${TEST_DB_URL:?set TEST_DB_URL to the throwaway test database}"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"

psql_q() { psql "$TEST_DB_URL" -v ON_ERROR_STOP=1 -q -X "$@"; }

psql_q -f "$HERE/supabase-stub.sql" >/dev/null
for f in "$ROOT"/supabase/migrations/*.sql; do
  psql_q -f "$f" >/dev/null
done

# --disable-triggers: load rows exactly as dumped (no audit entries for
# the restore itself, no foreign-key checks against auth.users, which a
# plain Postgres doesn't have).
pg_restore --data-only --disable-triggers --no-owner --exit-on-error \
  --dbname="$TEST_DB_URL" "$DUMP"

fail=0
while read -r table expected; do
  [ -z "$table" ] && continue
  actual=$(psql_q -t -A -c "select count(*) from public.\"$table\"")
  if [ "$actual" = "$expected" ]; then
    echo "PASS  $table"
  else
    echo "FAIL  $table (restored row count differs)"
    fail=1
  fi
done < "$EXPECTED"

if [ "$fail" -ne 0 ]; then
  echo "Restore test FAILED"
  exit 1
fi
echo "Restore test passed"
