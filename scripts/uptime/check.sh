#!/usr/bin/env bash
# Hourly uptime check (Phase 6, ADR-022, control #14).
#
# Fails (non-zero exit -> GitHub emails the repo owner) if any of:
#   1. the login page doesn't load with HTTP 200 and the site name
#   2. http:// doesn't redirect to https://
#   3. the security headers are missing (HSTS, CSP)
#   4. the TLS certificate expires within 14 days
#   5. the database doesn't answer a trivial query (also keeps the
#      Supabase free-tier project from pausing after a week idle)
#
# Prints only PASS/FAIL lines: logs become public with the repo.
#   SITE_URL       default https://thesmoketraining.com
#   BACKUP_DB_URL  read-only backup_reader connection string (secret)
set -uo pipefail

SITE="${SITE_URL:-https://thesmoketraining.com}"
HOST="${SITE#https://}"; HOST="${HOST%%/*}"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail=0
pass() { echo "PASS  $1"; }
bad()  { echo "FAIL  $1"; fail=1; }

# 1. Login page
code=$(curl -sS -o "$TMP/body" -D "$TMP/headers" -w '%{http_code}' --max-time 20 "$SITE/login" 2>/dev/null || echo 000)
if [ "$code" = "200" ] && grep -q "Smoke Training" "$TMP/body"; then
  pass "Login page loads (HTTP 200)"
else
  bad "Login page (HTTP $code)"
fi

# 2. HTTP -> HTTPS
redir=$(curl -sS -o /dev/null -w '%{http_code} %{redirect_url}' --max-time 20 "http://$HOST/" 2>/dev/null || echo "000 -")
case "$redir" in
  30[1278]\ https://*) pass "HTTP redirects to HTTPS" ;;
  *) bad "HTTP redirect (got: ${redir%% *})" ;;
esac

# 3. Security headers
if grep -qi '^strict-transport-security:' "$TMP/headers" && grep -qi '^content-security-policy:' "$TMP/headers"; then
  pass "Security headers present (HSTS, CSP)"
else
  bad "Security headers missing"
fi

# 4. Certificate expiry
end=$(echo | openssl s_client -connect "$HOST:443" -servername "$HOST" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)
if [ -n "$end" ]; then
  days=$(( ( $(date -d "$end" +%s) - $(date +%s) ) / 86400 ))
  if [ "$days" -ge 14 ]; then pass "TLS certificate valid for $days more days"; else bad "TLS certificate expires in $days days"; fi
else
  bad "TLS certificate could not be read"
fi

# 5. Database (read-only role; never echo the connection string)
if [ -z "${BACKUP_DB_URL:-}" ]; then
  bad "Database check: BACKUP_DB_URL not set"
elif [[ ! "$BACKUP_DB_URL" =~ ^postgres(ql)?://backup_reader\.[a-z0-9]+:[A-Za-z0-9]+@[A-Za-z0-9.-]+:[0-9]+/[A-Za-z0-9_]+(\?[A-Za-z0-9=\&_-]*)?$ ]]; then
  bad "Database check: BACKUP_DB_URL is malformed (value not shown)"
else
  got=$(PGCONNECT_TIMEOUT=15 psql "$BACKUP_DB_URL" -X -q -t -A -c "select count(*) >= 0 from public.sessions" 2>/dev/null || true)
  if [ "$got" = "t" ]; then pass "Database answers"; else bad "Database did not answer"; fi
fi

if [ "$fail" -ne 0 ]; then echo "Uptime check FAILED"; exit 1; fi
echo "All checks passed"
