# Build Log

One entry per work session: what was done, problems hit, what was learned. This is the raw material for the README, interviews and resume.

---

## 2026-11-30 — Planning
**Done**
- Chose to build a custom app over Square/Cal.com (ADR-001)
- Picked stack: Next.js PWA + Supabase + Netlify/Cloudflare (ADR-002 to 004)
- Defined roles: client, trainer, operator (ADR-005)
- Wrote the phased build plan with a security gate per phase
- Mocked up dashboard, booking and roster screens; client approved name "The Smoke Training"

**Learned**
- Vercel Hobby is non-commercial only, so it doesn't fit a paid client project
- Supabase's biggest risk is a table without RLS, since the anon key is public by design

- Decided on out-of-band receipts via Stripe + business Gmail (ADR-007)
- Decided on data retention: booking receipts deleted after the session (ADR-008)

**Next**
- Phase 0: MFA everywhere (including business Gmail), create repo, gitleaks, Dependabot

---

## 2026-11-30 — Phase 0: Dev environment (in progress)
**Done**
- Installed Git, GitHub CLI and gitleaks; set Git identity to the GitHub noreply email with email privacy and push blocking on
- Set up SSH commit signing with a dedicated ed25519 key (Windows ssh-agent), and uploaded it to GitHub as a signing key
- gitleaks scan clean; first commit `f0dc2fa` signed and **Verified** by GitHub
- Created private repo `mtoy0/smoke-training-scheduler` and pushed it
- Turned on Dependency graph, Dependabot alerts, security updates and malware alerts
- Confirmed GitHub 2FA is on with an authenticator app (no SMS)
- Installed Node.js LTS (v26.13.1); set PowerShell execution policy to RemoteSigned for the current user
- Created Supabase (org The Smoke Training, project `smoke-training-scheduler`) and Netlify accounts through GitHub SSO; verified the Data API doesn't auto-expose new tables
- Scaffolded the Next.js 16 app (TypeScript, ESLint, Tailwind); `npm audit` found 0 vulnerabilities; telemetry disabled
- Full commands and reasoning in [DEV_SETUP.md](DEV_SETUP.md)

**Problems / fixes**
- `ssh-keygen` couldn't save the key because `~\.ssh` didn't exist; created the folder and re-ran it
- Placeholder text was saved as the Git email; caught it with `git config --global --list` and fixed it before committing
- `npm` blocked by the PowerShell execution policy; fixed with `RemoteSigned` for the current user only
- `create-next-app` won't run in a non-empty folder; moved the docs aside, scaffolded, then restored them
- gitleaks flagged 4 "secrets" after scaffolding. All were throwaway dev keys in the ignored `.next/` build cache. Triaged as false positives and switched to scanning staged changes only (`gitleaks git --staged`), which came back clean

**Learned**
- Scan what will actually be committed, and triage every scanner finding instead of trusting or dismissing it blindly
- Git author name/email is just a public label, not proof; commit signing provides the proof
- Use a GitHub noreply email so a personal email isn't exposed in public commit history
- Secret scanning and push protection are free only on public repos; gitleaks covers the gap while the repo is private

**Security check result**
- Control #1 🟨 (GitHub done; other accounts next), control #2 🟨 (push protection waits for public launch), control #3 🟨 (`npm audit` waits for the app)

**Next**
- With the trainer: business Gmail (his account, delegated access) and Stripe (his account). Log ADR-009 (account ownership)
- Phase 1: Supabase schema, RLS policies, and connecting the app with environment variables

---

## 2026-11-30 — Phase 1: Data model
**Done**
- Designed the v1 schema: `profiles`, `sessions`, `bookings` ([DATA_MODEL.md](DATA_MODEL.md))
- Wrote the first migration with RLS enabled on every table and no API grants (deny by default, ADR-011)
- Decided to manage the schema as versioned migrations with the Supabase CLI (ADR-010)
- Drafted ADR-009: the trainer owns the business Gmail and Stripe accounts
- Installed the Supabase CLI as a dev dependency, linked the project, dry-ran then pushed the first migration
- Noted the trainer mostly uses Cash App; recorded payment options under ADR-007
- Committed and pushed as `867c066` (signed; gitleaks staged scan clean)
- Wrote [ROADMAP.md](ROADMAP.md) with all 8 phases

**Problems / fixes**
- `db push --dry-run` tried to reach a local Docker database (`ECONNREFUSED 127.0.0.1:54322`); this CLI version defaults to local, so added `--remote`

**Security check result**
- SQL Editor: RLS **true** on `bookings`, `profiles`, `sessions`; **0 grants** to `anon`/`authenticated`. Deny-by-default confirmed (controls #5 and #8 🟨)

**Learned**
- Schema-as-code makes the security posture reviewable: RLS and grants are visible in the migration diff
- Verify security settings with a query rather than trusting the dashboard UI

**Next**
- Phase 2: sign-up/login, profile auto-created on signup with role forced to `client`, trainer MFA

---

## 2026-11-30 — Phase 2: Sign-up and login
**Done**
- Signup trigger forces `role = 'client'`; verified a real signup created `Mason Toy | client`
- Auth settings hardened (email confirmation, 12-char passwords, 15-min OTP/link expiry, TOTP MFA available, max 2 factors)
- Cloudflare Turnstile CAPTCHA on sign-up and sign-in
- Login, email confirmation, protected `/account` page and sign-out built; first RLS policy (read own profile)
- **End-to-end tests passed (2026-11-30):** `/account` redirects logged-out users to `/login?next=/account`; sign-in with the on-submit CAPTCHA lands on My account showing name, email and role `client`; Sign out returns to `/login`, and `/account` then redirects to login again; direct API sign-in without a CAPTCHA token returns `400 captcha_failed`

- Forgot-password flow: `/forgot-password` (CAPTCHA, generic response) → email link → `/reset-password` (protected) → My account. Added `http://localhost:3000/**` to Supabase Redirect URLs. Tested end to end with a real reset email
- Two-step login (TOTP): required for trainer/operator, optional for clients (ADR-013). Promoted my account to `operator` in SQL; forced setup appeared, QR scanned, code required on next sign-in. Tested end to end

- Phase 2 complete except cross-device email links: Supabase only allows editing email templates with custom SMTP, so that moved to Phase 6

**Problems / fixes**
- After MFA setup, My account kept redirecting to setup: the AAL `nextLevel` came from the user cached in the session cookie (stale). Switched to `listFactors()`
- Next.js 16 error `Date.now() while prerendering` on auth pages: added `await connection()` so they always render per request
- Typed the wildcard redirect into **Site URL** (which can't contain wildcards) instead of **Redirect URLs**; moved it
- `next build` failed: `/login` read `searchParams` outside `<Suspense>` (Next.js 16 Cache Components). Fixed before handover
- CAPTCHA box didn't appear: `.env.local` still had the placeholder text in front of the site key. Found by inspecting the file; the remote tools refuse to write `.env` files, so the line was fixed by hand
- Turnstile errors were swallowed silently; changed the widget to log error codes
- Confirmation link expired (15-minute setting working as designed). Auth logs showed `403: Email link is invalid or has expired`. Test account confirmed manually in SQL
- Sign-in failed: Auth logs showed `invalid_credentials`. Test password reset in SQL with bcrypt (`extensions.crypt`). (I first assumed this meant the CAPTCHA had passed; that was wrong, see below)
- **Security test found a gap:** a direct API sign-in with no CAPTCHA token got `invalid_credentials`, so Supabase wasn't enforcing the CAPTCHA, only the web page was. Enabled CAPTCHA protection with the Turnstile secret in Supabase; retest returned `400 captcha_failed`
- Built-in email sender limits (2/hour, team addresses only) slowed testing; custom SMTP is a Phase 6 launch blocker

**Design: branded login (same session)**
- Red neon "Smoke Training" sign in a neon-script font (Neonderthaw); each word flickers on separately, "Training" buzzes now and then
- Real-time WebGL smoke background (domain-warped noise) lit red by the sign; smoke parts and swirls away from the cursor/finger and drifts back
- Background is `pointer-events: none` and sits behind everything; verified clicks and typing still reach the form
- Respects "reduce motion" (still frame, sign already lit); pauses when the tab is hidden; renders at half resolution to save battery
- A recognizable, consistent look also helps clients spot phishing copies of the login page

**Design problems / fixes**
- Solid red rectangle behind the sign on the AMD laptop. Two causes fixed: (1) the smoke shader's `sin()`-based hash broke at 16-bit GPU precision, so switched to a sine-free hash, `highp` where supported, and clamped output; (2) Chrome on AMD rendered the huge neon `text-shadow` as a rectangle, so the glow was rebuilt as stacked, CSS-blurred copies of the text with only opacity animated
- The rectangle kept returning. Console test (hiding the WebGL canvas) proved the WebGL layer was the trigger; its size matched the CAPTCHA iframe. Replaced WebGL with a CSS-only background (ADR-012). The rectangle still appeared exactly when the CAPTCHA iframe loaded, so the CAPTCHA now runs on submit and stays invisible unless Cloudflare needs interaction
- **Root cause of the confusing tests:** the file-sync tool had delivered cached older versions of several files, so the laptop ran mixed old/new code. Fixed by sending files under unique paths and verifying every file byte-for-byte. WebGL smoke restored (non-interactive) on desktop, with a CSS fallback for phones
- Lesson: test visual effects on the real target hardware; the sandbox GPU rendered every version correctly. When an effect threatens a core feature, cut the effect

**Learned**
- Test security controls from the attacker's side (call the API directly), not just through the UI
- Read the server-side logs before guessing: the Auth log gave the exact reason (expired link, bad password) that the UI deliberately hides
- Generic login errors are good security but make debugging harder; logs are where the detail belongs
- Building before handover catches framework-version surprises

---

## 2026-11-30 — Phase 3: Access rules
**Done**
- Migration `20261201020000_access_rules.sql`: column-level grants + RLS policies for profiles, sessions, bookings (ADR-014)
- Trainer access requires `aal2` (two-step verified) in the database; operator gets no client data; no DELETE anywhere; no direct booking inserts
- Test script `supabase/tests/rls_tests.sql`: creates 4 throwaway users, acts as each role, scores 25 checks, rolls everything back
- Verified before pushing: ran all migrations + tests on a local Postgres (25/25), then **mutation-tested** by deliberately breaking two rules; 6 tests failed as expected, and nothing was left behind
- Pushed to Supabase and ran the tests on the live database: **25/25 PASS**

**Problems / fixes**
- First local run showed 0/25: every check was correct, but the scorer compared against `'true'` while Postgres formats booleans as `'t'`. Fixed the scorer
- `Set-Clipboard` didn't copy the script; used Notepad (Ctrl+A, Ctrl+C) instead
- SQL Editor warned "destructive operations" and "table without RLS": both refer to the test's own temp table and rolled-back test data; chose **Run without RLS**

**Security check result**
- Control #8 ✅ (25/25 on live database)

**Learned**
- A security test is only trustworthy if you've seen it fail: mutation testing proves the tests can catch a broken rule
- Enforce rules where the data lives; the UI is just convenience

**Next**
- Phase 4: booking flow with an atomic, seat-limited booking function (control #10), client booking screen, trainer dashboard

---

## 2026-11-30 — Phase 4: Booking (in progress)
**Done**
- Booking model agreed with the trainer's workflow (ADR-015): trainer posts slots, one booking per slot, booker adds party size + guest names, 12-hour client cancel window, optional online payment
- Migration `20261201030000_booking.sql`: dropped the private/group split, added party size / guests / payment status, one-active-booking-per-slot index, and `book_session` / `cancel_booking` / `list_open_slots` functions with a row lock
- New `supabase/tests/booking_tests.sql` (23 checks); updated `rls_tests.sql` for the new model
- Local run: 25/25 + 23/23. Mutation test (removed the double-booking check, unique index, 12-hour rule and ownership check): 5 booking tests failed as expected

- Pushed to Supabase 2026-12-01; live results: `rls_tests.sql` **25/25 PASS**, `booking_tests.sql` **23/23 PASS**

- Screens: **Book** (open slots, Just me / Me + friends with names), **My bookings** (cancel button, hidden inside 12 h), **Dashboard** (trainer: post slots, roster with names/phones/guests, attended/no-show/paid, cancel slot), nav bar. Times shown in America/Chicago; DST conversion tested
- Trainer feedback: easier posting, group slots that stay open until full, phone-first. Added private/group slots (ADR-016, migration `20261201040000_group_slots.sql`), batch posting with day/time chips, role-based landing after sign-in, home-screen manifest + icon
- Local: 25/25 access + 30/30 booking tests; mutation test on seat counting failed 4 checks as expected. Posting form checked at phone width (390 px)

- Pushed group-slot migration 2026-12-01; live results: `rls_tests.sql` **25/25**, `booking_tests.sql` **30/30**

- Trainer request: book for people who text him and fix names. Added ADR-017, migration `20261201050000_trainer_bookings.sql` (`booker_name`, nullable `client_id`, `trainer_book`, `trainer_edit_booking`), Dashboard "+ Add booking" and "Edit names / party"
- Found and fixed a latent bug before it could matter: `cancel_booking` used `<>`, which returns NULL for a no-owner booking, so a client could have cancelled the trainer's booking. Now `IS DISTINCT FROM`. Local: 25/25 + 45/45; reverting the fix fails exactly the new test; removing the trainer check fails 8

- Pushed and tried as trainer; committed and pushed all Phase 4 work as `ad9c70f` (signed, Verified)

**Learned**
- Making a column nullable can silently change security checks: `NULL <> x` is NULL, not true. Search for every comparison on the column
- Re-check the access tests every time the model changes; the test caught what code review missed

---

## 2026-12-01 — Phase 5: Audit log and retention (in progress)
**Done**
- ADR-018. Migration `20261201060000_audit_and_retention.sql`: `audit_log` table, triggers on bookings/sessions/profiles, append-only protection, operator-only (`aal2`) read policy, `details_purged_at` on bookings, daily pg_cron job that clears names 7 days after the session and deletes audit entries older than a year
- Operator **Audit log** screen (`/audit`), nav link for operator
- New `supabase/tests/audit_tests.sql` (25 checks). Local: 25/25 + 45/45 + 25/25
- Mutation test: 7 deliberate breaks, each failed the matching tests

**Learned**
- An audit log and a retention policy conflict unless the log is designed to hold no personal data
- Put the log in triggers, not app code: it can't be skipped by calling the API directly or by editing in SQL

- Pushed 2026-12-01. `cron.job` shows `purge-booking-details | 15 8 * * *`. Live results: `audit_tests.sql` **25/25**, `booking_tests.sql` **45/45**, `rls_tests.sql` **25/25**

**Security check result**
- Control #10 ✅, #11 ✅, #19 🟨 (app side done; Gmail receipt purge waits for the business Gmail)

**Next**
- Receipts (#18) once the business Gmail exists and Phase 6 email sending is set up

---

## 2026-12-01 — Phase 6: Launch hardening (in progress)
**Done**
- Bought `thesmoketraining.com` on Cloudflare Registrar (at-cost, same renewal price); WHOIS redaction on, DNSSEC enabled, auto-renew on. Mason keeps the domain (ADR-009 update)
- Security headers + CSP in `next.config.ts` (ADR-019). Headless-browser check: no CSP violations on public pages. Manual check in Chrome: sign-in, Book, My bookings, Account, Audit log all work; a cancel showed up in the audit log immediately, with no names

**Problems / fixes**
- Pages hung on "Rendering": the CSP blocked `eval`, which Next.js dev mode needs. The config picked dev vs production from `NODE_ENV`, which came out as production on the laptop. Switched to the Next.js phase (`PHASE_DEVELOPMENT_SERVER`); reproduced with `NODE_ENV=production next dev` to confirm the fix
- First load of each page in dev is slow (on-demand compile); not a bug

**Learned**
- Read the browser's **Issues** tab: it named the exact CSP directive that blocked the page
- Don't key security settings off an environment variable you don't control; use the framework's own signal

- **Deployed to Netlify** from GitHub (least-privilege GitHub app access: this repo only). Every push to `main` auto-deploys; Netlify's Next.js runtime handles Next 16, Cache Components and `proxy.ts`
- Netlify env vars: only the three `NEXT_PUBLIC_` values (Supabase URL, publishable key, Turnstile site key). No server secrets in Netlify
- Turnstile hostnames: `localhost`, `smoke-training-scheduler.netlify.app`, `thesmoketraining.com`, `www.thesmoketraining.com`
- Supabase Auth: Site URL `https://thesmoketraining.com`; redirect allowlist `https://thesmoketraining.com/**` + `http://localhost:3000/**`
- Cloudflare DNS (DNS only, not proxied, so Netlify manages TLS): apex flattened CNAME → `apex-loadbalancer.netlify.com`; `www` CNAME → `smoke-training-scheduler.netlify.app`
- HTTPS: Let's Encrypt certificate auto-issued and auto-renewing; "Always use a secure connection" on (HTTP → HTTPS redirect). App also sends HSTS
- **Verified live 2026-12-01:** `https://thesmoketraining.com` shows a secure connection; sign-in with CAPTCHA, Book, My bookings, Account and Audit log all work; `http://` and `www` redirect to `https://thesmoketraining.com`
- Site kept **private** in Netlify (only the team can view) until launch

**Problems / fixes (deploy)**
- First Netlify build failed (`exit code 2`) while the same build passed locally. The three public keys had been added with "Contains secret values" checked. Netlify won't un-mark a secret, so they were deleted and re-added as non-secret; the next build succeeded. Likely cause: Netlify's secret scanning finding the "secret" values inlined into the page bundle (unconfirmed until the failed log is reviewed)
- A Supabase key was first pasted into the URL slot; caught by checking the last 4 characters Netlify displays (a URL must end in `.supabase.co`)
- Netlify's new UI hides "Trigger deploy"; a push to `main` triggers a build instead

**Learned**
- `NEXT_PUBLIC_` values are public by design; marking them secret in a host doesn't protect them and can break the build. Real protection is RLS + CAPTCHA
- Verify pasted config by a known shape (prefix/suffix) without exposing the whole value

- **Live headers confirmed** in DevTools on `https://thesmoketraining.com/login`: HSTS (1 year), `X-Frame-Options: DENY`, `nosniff`, production CSP without `unsafe-eval`, Referrer-Policy, no `X-Powered-By`; auth pages served `private, no-store`. Control #12 ✅
- Console noise reviewed: `manifest.webmanifest 401` is Netlify's private-site protection (browsers fetch manifests without credentials); `solana.js` / `phantom.js` / `evmAsk.js` errors come from a crypto-wallet browser extension, not the app

- **Backups (#15, ADR-020):** read-only `backup_reader` role; `scripts/backup/dump.sh` + `restore-check.sh`; `.github/workflows/backup.yml` (weekly + on demand: dump → restore test → age-encrypt → 35-day artifact); `.gitattributes` keeps scripts LF from Windows; [RUNBOOK_BACKUP.md](RUNBOOK_BACKUP.md)
- Verified locally on real Postgres 16: dump → restore (4/4 tables, ID counter preserved) → age round trip; restore test fails on a wrong count and a truncated dump; backup role refused for every write, `auth.users`, `private` functions and booking. Both restore methods (test and Supabase-style `session_replication_role=replica`) give identical counts
- **Found and fixed:** `TRUNCATE` bypassed the audit log's append-only row trigger. Added a statement-level block + test; mutation test confirms (25/26 without it). Suites now 25 + 45 + 26

- **Live backup setup:** pushed both migrations (live tests 25 + 45 + 26), `backup_reader` password from Windows' CSPRNG, age key pair (classic X25519; private key in the password manager and a user-only file outside the repo), GitHub secret `BACKUP_DB_URL` + variables `BACKUP_AGE_RECIPIENT`, `PG_MAJOR=17`. Committed as `848911f`
- **Run #2 green**; decrypt drill produced a valid `PGDMP` file (then deleted). Control #15 ✅

**Problems / fixes (backup setup)**
- First `age-keygen` made a post-quantum key (2,000-char public key, too long for the password-manager note, possibly unsupported by the runner's `age`) and the secret key appeared in a screenshot. Deleted it before any use and made a classic key with `-pq=false`
- The password manager saved the whole `alter role ...` SQL line as the "password", so run #1's connection string was malformed. `pg_dump` echoed it in its error, and GitHub's masking didn't catch it (it only masks exact secret values), exposing the password in the log. **Response:** deleted the run (and its log), rotated the password, added a shape check in `dump.sh` that fails without echoing (also rejects any non-`backup_reader` login)
- During rotation the password was exposed twice more in screenshots of the SQL Editor (once after a chat command overwrote the clipboard). Rotated each time; final rotation done with no screenshots until the editor was cleared. Documented a rotation procedure in the runbook
- Remote tools can't write to `.github/workflows/`; the workflow file was downloaded and placed by hand, verified by SHA-256 hash

**Learned**
- Secret masking in CI logs is best-effort: it hides exact matches, not fragments of a malformed value. Validate secrets' shape before tools can echo them
- Screenshots are a leak path: clear any screen showing a secret before capturing it; rotate when in doubt (cheap with a scripted procedure)
- Treat the clipboard as shared state: copying a new command silently replaces what was there

- **Booking rate limits (#13, ADR-021):** trigger on `bookings`; app messages for `rate_limited` / `too_many_upcoming`. New `rate_limit_tests.sql` (13 checks). Local: 25 + 45 + 26 + 13 all pass
- Mutation test found a gap in the first draft of the tests: exempting the trainer *without* 2-step login wasn't caught. Added "trainer without 2-step code is rate-limited like a client"; all 6 deliberate breaks now fail tests

- Pushed 2026-12-01 (commit `2866685`); live: `rate_limit_tests.sql` **13/13**, `booking_tests.sql` **45/45**. Control #13 ✅

- **Email anti-spoofing DNS** (Cloudflare): `v=spf1 -all` (no server may send as the domain), `_dmarc` `v=DMARC1; p=reject; sp=reject; adkim=s; aspf=s` (receivers reject failures), null MX `0 .` (domain receives no mail). Loosen to the sending provider's SPF/DKIM when real email is set up

- **Uptime monitoring (#14, ADR-022):** UptimeRobot's free plan is non-commercial only, so built an hourly GitHub Actions check instead (site, redirect, headers, TLS expiry, database). The database read also stops the free Supabase project from pausing. Tested locally against a fake HTTPS site and real Postgres: healthy, 503, missing headers, wrong password, malformed secret (not echoed)

- **Site made public:** Netlify visibility set to production **Public**, deploy previews **Private** (unfinished builds still need a team login). Confirmed in a private window
- First uptime run (before going public) correctly **failed**: login page 401 and headers missing, because Netlify's private-site screen was answering, not the app. After going public, run #3 green: login 200, HTTP→HTTPS, HSTS + CSP, TLS 89 days, database PASS
- **ZAP baseline workflow (#16, ADR-023):** passive scan on demand + monthly, report as artifact, no public issues; `.zap/rules.tsv` for triaged overrides

- **ZAP scan 1:** 0 High, 2 Medium, 4 Low, 10 Info. Triaged every finding in [ZAP_FINDINGS.md](ZAP_FINDINGS.md). Real issue found: Netlify's CDN serves `/_next/static/*` directly, so the headers from `next.config.ts` never reached those files. Fixed with a `netlify.toml` header rule; added `Cross-Origin-Resource-Policy: same-origin`. CSP `unsafe-inline` and missing COEP accepted with reasons; false positives ignored in `.zap/rules.tsv` with reasons

**Learned**
- A header set in the app isn't necessarily on every response: CDN-served static files take a different path. Verify with an outside scanner, not only DevTools on the main page

- **ZAP scan 2** after deploying the fixes and turning off the Netlify badge: the 3 fixed Lows and the toolbar-script finding are gone; only the accepted CSP Mediums and COEP Low remain. Control #16 ✅

---

## 2026-12-01 — Phase 7: Go public (in progress)
**Done**
- [INCIDENT_RESPONSE.md](INCIDENT_RESPONSE.md) (#17): severity, playbooks, client communication, incident log (first entry: the backup-password exposure)
- README rewritten for reviewers: what it does, security table with proof, stack, run locally
- SECURITY.md reporting now points to GitHub private vulnerability reporting
- ADR-024: pre-public checklist (full-history gitleaks, never-committed files, logs/artifacts review), then public + secret scanning + push protection

- Pre-public checks: full-history gitleaks scan, `.env.local` / `RESUME_NOTES.md` / key files never in history, the one log that exposed a secret already deleted
- **Repo made public.** Turned on private vulnerability reporting, secret scanning, push protection, Dependabot security updates, CodeQL default setup; fork PRs from outside contributors need approval before workflows run. Controls #2 and #17 ✅

**Security check result**
- Phases 0–7 complete except trainer-dependent items. Controls: **14 of 20 ✅**, 4 partial (#1 MFA pending Stripe/Gmail, #3 `npm audit` in CI, #14 app error tracking deferred, #19 Gmail receipt purge), 2 waiting on the trainer (#18 receipts, #20 business Gmail)

**Next**
- Email (custom SMTP on thesmoketraining.com, branded templates, receipts): needs the trainer's business Gmail
- Follow-up: nonce-based CSP (removes `unsafe-inline`) uptime/error alerts (#14), booking rate limit (#13), OWASP ZAP scan (#16)
- Email: SPF/DKIM/DMARC + sending provider for confirmations, resets and receipts

---

## 2026-12-01 (late) — Post-launch wrap-up and trainer prep
**Done**
- Full project report written (Docs artifact) and saved as [PROJECT_REPORT.md](PROJECT_REPORT.md)
- Account page: clients now see only "Welcome, [name]" + Sign out (no role, no two-step row). Trainer/operator still see email, role and two-step status because they must use it. Pushed live
- Confirmed the home-screen app already works (manifest + icon; opens to Dashboard for the trainer, Book for clients)
- Decisions: payments start as a **Cash App button** ($Cashtag + prices, trainer still marks paid); Stripe only if the trainer wants it later. Alerts: **trainer push notifications** for new bookings/cancellations; no automatic client reminders (trainer texts clients himself). Roadmap updated
- Wrote [TRAINER_ONBOARDING.md](TRAINER_ONBOARDING.md): on-site signup → check query → promote-to-trainer SQL (only promotes a confirmed client account) → forced authenticator setup → home screen. Undo query included

**Next (meeting with the trainer, Friday)**
- Bring: laptop signed in to Supabase + your authenticator. Get from him: authenticator app on his phone, business Gmail (he creates it, 2-step on), his $Cashtag (personal or business account), prices (private / group per person or flat / by length), pay-before or pay-after
- Agree: lost-phone reset process (verify in person/call), short written domain + service agreement
- Before Friday: run the onboarding check query on your own email to confirm it works
- After Friday: Cash App button, trainer push alerts, business email (SMTP, receipts #18/#20)

---

## 2026-12-02 — Cash App pay button (ADR-025)
**Done**
- Migration `20261202090000_cashapp_setting.sql`: one-row `business_settings` with `cashapp_tag`; readable by signed-in users, changeable only by the 2-step-verified trainer, format-checked, every change audited (old → new)
- My bookings: "Pay with Cash App" button on unpaid upcoming bookings (opens `cash.app/<$Cashtag>`, asks for name in the note; paying in person still works). Dashboard: Payments section to change or turn off the $Cashtag. Audit page label added
- The real $Cashtag is set in SQL after deploy, not in the public repo
- New `supabase/tests/settings_tests.sql` (24 checks). Local: 25 + 45 + 26 + 13 + 24 all pass. Mutation test: 7 deliberate breaks; the first run missed "insert permission granted" (the single-row rule hid it), so a direct privilege check was added and now catches it
- Pushed and set live; `settings_tests.sql` **24/24 PASS** on the live database. Tested the button on a phone

**Learned**
- A setting that decides where money goes is a high-value target: treat it like a role change (2-step only, audited, validated in the database)
- A test can pass for the wrong reason: the insert test passed because of the one-row constraint, not because inserts were blocked. Check the permission itself

---

## 2026-12-13 — Venmo and Apple Pay (ADR-027); one gym
**Done**
- Trainer decided to train at the south side gym only. No code change: the other gyms are hidden on the Dashboard ("Stop using this gym"), the south side gym has its address, and with one active gym the post form picks it automatically and the client gym filter disappears
- Migration `20261213100000_venmo_applecash.sql`: `venmo_username` and `applecash_phone` on `business_settings`; trainer (`aal2`) only, format-checked, audited
- My bookings: "How to pay" on unpaid bookings with Venmo, Cash App and Apple Pay buttons (whichever are on) plus "Cash at the session". Dashboard: one Payments form for all three. Audit page labels added. `cashapp-form.tsx` replaced by `payments-form.tsx`
- New `supabase/tests/payment_options_tests.sql` (28 checks). Local Postgres 16: 25 + 45 + 26 + 13 + 24 + 33 + 28 all pass. Mutation test: 7 deliberate breaks, all caught. Helper checks (link building, phone and username cleanup) 14/14. `tsc`, `eslint`, `next build` clean

**Learned**
- Every place money goes gets the same treatment: 2-step to change, checked format, audit trail
- Apple Pay between people is really Apple Cash in Messages, so the site can only open Messages to the number, not start a payment

---

## 2026-12-04 — Gym locations (ADR-026)
**Done**
- Migration `20261204100000_gym_locations.sql`: `locations` table (trainer-managed, deactivate instead of delete), `sessions.location_id`, active-gym check, audit for gym changes and slot moves, gym fields in `list_open_slots()`, read access for `backup_reader`
- Dashboard: **Gyms** section (add, rename, address, stop using), gym step first in "Post open slots" (auto-picked if there's only one), gym shown on each slot with **Move to** another gym, filter Upcoming by gym. Audit page labels added
- Book page: gym on every slot, **All gyms / Gym A / Gym B** filter, directions link when an address is set. My bookings: gym + Directions on upcoming, gym on past
- Backup: `dump.sh` now dumps `locations` too (without it, a restore would leave slots pointing at missing gyms, since the restore loads with triggers and FK checks off)
- New `supabase/tests/location_tests.sql` (33 checks). Local Postgres 16: 25 + 45 + 26 + 13 + 24 + 33 all pass. Mutation test: 8 deliberate breaks (no active check, open insert, open update, no move audit, case-sensitive names, delete granted, logged-out read, no backup grant), all caught
- `tsc`, `eslint` and `next build` clean. Local dump → restore test 5/5 PASS

**Problems / fixes**
- First test run had one FAIL ("admin can't delete a gym that has slots"): the test had already moved that gym's only slot to the other gym, so the delete was correctly allowed. Fixed the test to target the gym that still had slots
- A dump during testing failed with `permission denied for table locations`: the database was still the one from the "no backup grant" mutation. Rebuilt from the real migrations and it passed; also showed the backup really depends on that grant

**Learned**
- A new table that other rows point to must be added to the backup the same day, or restores silently lose it (FK checks are off during restore)
- Check a failing test's own setup before changing the code under test

**Next**
- `npx supabase db push --remote`, run `location_tests.sql` live, push code, add both gyms on the Dashboard, set a gym on any slots already posted

---

## YYYY-MM-DD — Phase N: title
**Done**
-
**Problems / fixes**
-
**Security check result**
-
**Learned**
-
**Next**
-
