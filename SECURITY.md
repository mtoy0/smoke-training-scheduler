# Security

## Reporting
Found an issue? Email the maintainer instead of opening a public issue.

## Roles (least privilege)
| Role | Can do | Cannot do |
|---|---|---|
| Client | Book/cancel own sessions, view own bookings and profile | See other clients, edit sessions |
| Trainer | Manage sessions, rosters, clients, check-ins | View audit log internals, change roles, access secrets |
| Operator (security) | Read audit log, monitor logs/alerts, manage infra | Use the app's service key from the browser |

## Controls tracker
Status: ⬜ not started · 🟨 in progress · ✅ done (with evidence link)

| # | Control | Standard | Phase | Status | Evidence |
|---|---|---|---|---|---|
| 1 | MFA on all admin/dev accounts | ASVS V2 · CSF PR.AA | 0 | 🟨 | GitHub: authenticator app (TOTP), no SMS. Supabase and Netlify: GitHub SSO (inherit GitHub 2FA). Pending: Cloudflare TOTP (domain account), Stripe, business Gmail (trainer-owned) |
| 2 | No secrets in repo; push protection + gitleaks | ASVS V14 · CSF PR.DS | 0 | 🟨 | `.gitignore` blocks `.env*`; gitleaks scan clean before first commit; commits SSH-signed and Verified. Push protection pending: free only on public repos, so turn it on at launch ([DEV_SETUP](docs/DEV_SETUP.md)) |
| 3 | Dependency scanning (Dependabot, npm audit) | OWASP Top 10: Vulnerable Components · CSF ID.RA | 0 | 🟨 | Dependency graph, Dependabot alerts and security updates on. Initial `npm audit` after scaffolding: 0 vulnerabilities. Next: `npm audit` in CI ([DEV_SETUP](docs/DEV_SETUP.md)) |
| 4 | Threat model documented | CSF ID.RA | 1 | 🟨 | STRIDE model in [THREAT_MODEL.md](docs/THREAT_MODEL.md); review at the end of each phase |
| 5 | Data minimization (no health data in v1) | ASVS V8 · CSF PR.DS | 1 | 🟨 | Schema stores no health, payment, address or DOB data; see "Not stored" in [DATA_MODEL.md](docs/DATA_MODEL.md) |
| 6 | Auth with CAPTCHA, trainer MFA required | ASVS V2 · CSF PR.AA | 2 | ✅ | Email confirmation; 12-char minimum + complexity; current password required to change it; OTP/link expiry 15 min. CAPTCHA enforced server-side: direct API sign-in without a token returns `400 captcha_failed`. **TOTP two-step login required for trainer/operator** (forced setup, code on every sign-in), optional for clients (ADR-013); tested 2026-11-30. Generic login and reset responses (no account enumeration). Known gap: leaked-password check is Pro-only |
| 7 | Roles stored server-side (not user-editable metadata) | ASVS V4 | 2 | ✅ | Signup trigger hard-codes `role = 'client'`; users have no UPDATE grant on `profiles`; roles changed only by an admin in SQL (operator account promoted this way 2026-11-30) |
| 8 | RLS on every table; cross-tenant test passes | ASVS V4 · OWASP Top 10: Broken Access Control | 3 | ✅ | Deny-by-default (ADR-011) + per-table grants and RLS policies (migration `20261201020000_access_rules.sql`). Trainer access requires a two-step-verified session (`aal2`) **in the database**, not just the app. Automated test `supabase/tests/rls_tests.sql`: **25/25 PASS** on the live database 2026-11-30, incl. Client A cannot read/edit Client B, no self-promotion to trainer, trainer without 2-step code gets no client data, operator sees no client data, logged-out gets nothing. Mutation-tested: breaking a rule makes tests fail |
| 9 | Server-side input validation | ASVS V5 · OWASP Top 10: Injection | 4 | 🟨 | DB check constraints on names, phone, times, seats. `?next=` redirect validated (open-redirect protection, `src/lib/safe-redirect.ts`). Booking input validated in the database function (party size, guest names 1–40 chars, future scheduled slot). Booking form UI pending |
| 10 | Atomic booking (no double-booking / overbooking) | ASVS V11 · OWASP: Business logic | 4 | ✅ | `book_session()` locks the slot row (`FOR UPDATE`) and counts seats: private slots allow one booking, group slots fill up to capacity (ADR-015/016). A unique index stops duplicate bookings by the same client. 12-hour client cancel window. Trainer bookings for people without accounts use the same locked seat rules (ADR-017). `supabase/tests/booking_tests.sql` **45/45 PASS** on the live database 2026-12-01; mutation-tested, including the NULL-owner cancel fix |
| 11 | Audit log of sensitive actions | ASVS V7 · CSF DE.CM | 5 | ✅ | Database triggers log every booking, slot, payment and role change with who/when; append-only (edits, deletes and TRUNCATE blocked even for the admin); no names stored; operator-only with `aal2` (ADR-018). `supabase/tests/audit_tests.sql` **25/25 PASS** on the live database 2026-12-01, mutation-tested. Operator `/audit` screen |
| 12 | Security headers (CSP, HSTS, frame-ancestors) | ASVS V14 · OWASP Top 10: Misconfiguration | 6 | ✅ | CSP allowlist (self + Turnstile + Supabase), frame-ancestors none / X-Frame-Options DENY, nosniff, Referrer-Policy, Permissions-Policy, COOP, HSTS in production (ADR-019). Verified locally with no CSP violations; live on `https://thesmoketraining.com` behind a Let's Encrypt cert with HTTP→HTTPS redirect. **Live check 2026-12-01** (DevTools, `https://thesmoketraining.com/login`): HSTS `max-age=31536000; includeSubDomains`, `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, production CSP (no `unsafe-eval`), `Referrer-Policy: strict-origin-when-cross-origin`, no `X-Powered-By`, auth pages `Cache-Control: private, no-store`. `Cross-Origin-Opener-Policy` and `Permissions-Policy` also present. Known gap: `'unsafe-inline'` scripts (nonce CSP later). External scan comes with ZAP (#16) |
| 13 | Rate limiting on login/booking | ASVS V2/V11 | 6 | ✅ | Supabase Auth limits reviewed: sign-ups/sign-ins 30 per 5 min per IP, OTP verifications 30 per 5 min per IP. **Bookings (ADR-021):** database trigger limits each client to 5 new bookings/hour, 8 upcoming, 5 cancellations/24 h; 2-step-verified trainer exempt, password-only trainer not. `supabase/tests/rate_limit_tests.sql` **13/13 PASS** on the live database 2026-12-01 (booking tests still 45/45), mutation-tested |
| 14 | Error monitoring + uptime alerts | CSF DE.CM | 6 | ⬜ | |
| 15 | Weekly backups + tested restore | CSF RC.RP | 6 | ✅ | Weekly GitHub Actions dump as read-only `backup_reader` → automatic restore test into a throwaway Postgres (row counts must match) → `age`-encrypted to the operator's public key, kept 35 days (ADR-020, [RUNBOOK_BACKUP](docs/RUNBOOK_BACKUP.md)). Verified locally end to end incl. negative tests. **Live 2026-12-01:** GitHub Actions run #2 green (dump → 4/4 restore PASS → encrypt → artifact); decrypt drill on the laptop produced a valid `PGDMP` file, then deleted. `dump.sh` refuses any secret that isn't a well-formed `backup_reader` URL, without echoing it |
| 16 | OWASP ZAP baseline scan, findings fixed | CSF ID.RA | 6 | ⬜ | |
| 17 | Incident response one-pager | CSF RS.MA | 7 | ⬜ | |
| 18 | Out-of-band receipts (Stripe + business Gmail, IDs match DB) — ADR-007 | CSF RC.RP | 5 | ⬜ | |
| 19 | Data retention: booking receipts auto-purged after session; past bookings stripped to date + type — ADR-008 | ASVS V8 · CSF PR.DS | 5 | 🟨 | In the app: daily pg_cron job clears booker and guest names 7 days after the session; audit entries deleted after 1 year (ADR-018); job confirmed in `cron.job` on the live database; tested. Pending: Gmail receipt purge (needs business Gmail) |
| 20 | Business Gmail: separate account, MFA on | ASVS V2 · CSF PR.AA | 0 | ⬜ | |
