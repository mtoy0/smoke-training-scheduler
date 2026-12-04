#!/usr/bin/env bash
# Data-only backup of the app tables (ADR-020, control #15).
#
# Usage: dump.sh <output dir>
#   BACKUP_DB_URL  connection string for the read-only backup_reader role
#
# Writes <out>/backup.dump (pg_dump custom format) and <out>/counts.txt
# (row count per table, for the restore test). The schema itself is not
# dumped: it lives in supabase/migrations and is rebuilt from there.
set -euo pipefail

OUT="$1"
: "${BACKUP_DB_URL:?set BACKUP_DB_URL (backup_reader connection string)}"
TABLES=(profiles locations sessions bookings audit_log)

# Guard: check the connection string's shape BEFORE any tool sees it.
# pg_dump echoes a malformed string in its error message, and GitHub only
# masks a secret when the whole value matches, so a mangled secret could
# print its password into the (eventually public) log. Never echo it here.
if [[ ! "$BACKUP_DB_URL" =~ ^postgres(ql)?://backup_reader\.[a-z0-9]+:[A-Za-z0-9]+@[A-Za-z0-9.-]+:[0-9]+/[A-Za-z0-9_]+(\?[A-Za-z0-9=\&_-]*)?$ ]]; then
  echo "BACKUP_DB_URL is not a valid backup_reader connection string (value not shown)." >&2
  echo "Expected: postgresql://backup_reader.<project-ref>:<letters+digits password>@<host>:<port>/<db>?sslmode=require" >&2
  exit 1
fi
mkdir -p "$OUT"

table_args=()
for t in "${TABLES[@]}"; do table_args+=(--table="public.$t"); done

# --enable-row-security: dump through RLS (backup_reader's read-all
# policies) instead of needing a superuser that bypasses it.
pg_dump "$BACKUP_DB_URL" \
  --data-only --format=custom --enable-row-security \
  --no-owner --no-privileges \
  "${table_args[@]}" \
  --file="$OUT/backup.dump"

: > "$OUT/counts.txt"
for t in "${TABLES[@]}"; do
  n=$(psql "$BACKUP_DB_URL" -X -q -t -A -v ON_ERROR_STOP=1 -c "select count(*) from public.\"$t\"")
  echo "$t $n" >> "$OUT/counts.txt"
done
echo "Dump written ($(du -h "$OUT/backup.dump" | cut -f1))"
