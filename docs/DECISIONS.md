# Architecture Decision Records

Format: Context → Decision → Consequences. Add a new ADR for every meaningful choice.

## ADR-001: Build a custom app instead of using Square/Cal.com
- **Context:** Trainer schedules private and group sessions in a notes app. Off-the-shelf tools exist.
- **Decision:** Build a custom app.
- **Consequences:** More work and maintenance, but full control over group seat limits and session packs, and it serves as a security portfolio project.

## ADR-002: Web app (PWA) instead of a native mobile app
- **Context:** Trainer needs the dashboard on his phone; clients need to book from any device.
- **Decision:** Responsive Next.js web app, installable to the home screen as a PWA.
- **Consequences:** One codebase, no App Store review or fees. No native push notifications in v1 (texts later).

## ADR-003: Supabase for database and auth
- **Context:** Need Postgres, auth with MFA, and row-level access control on a free tier.
- **Decision:** Supabase.
- **Consequences:** Authorization lives in RLS policies (testable, enforced server-side). Free projects pause after about a week of inactivity, and the free tier has no point-in-time restore, so weekly backups are required.

## ADR-004: Host on Netlify or Cloudflare Pages, not Vercel Hobby
- **Context:** Vercel's free Hobby plan is for non-commercial use, and this is a paid client project.
- **Decision:** Use a free host that allows commercial use.
- **Consequences:** Small differences in Next.js feature support; verify during Phase 0.

## ADR-005: Separate operator (security) role
- **Context:** The developer monitors security; the trainer runs the business.
- **Decision:** Three roles: client, trainer, operator. The operator reads audit and infrastructure logs; the trainer manages business data.
- **Consequences:** Least privilege and separation of duties, documented in SECURITY.md.

## ADR-006: _(missing — decided in an earlier chat; fill in)_

## ADR-007: Out-of-band receipts through Stripe and email
- **Context:** If the app or database goes down, the trainer still needs a record of who signed up, booked and paid. The Supabase free tier has no point-in-time restore.
- **Decision:** Keep records outside the app as well as inside it.
  - **Payments:** Stripe handles them. Stripe keeps its own payment record and emails receipts automatically.
  - **Signups and bookings:** the app emails a confirmation to the client and a copy to the trainer's separate business Gmail. Subjects follow `[Signup] Jordan R. – 2026-11-30` and `[Booking] 2026-12-01 MMA Fundamentals – Jordan R.`
  - Each receipt carries an ID that matches the database record, so the two can be reconciled.
- **Consequences:** Resilience control (NIST CSF RC.RP). Receipts show who signed up and paid, but not the full schedule or session-pack balances; a one-click CSV export from the dashboard covers those. Emails carry only name, session and date (no phone numbers or anything sensitive). The business Gmail now holds client records, so it requires MFA and must not be the trainer's personal account.

- **Update (2026-11-30):** The trainer mostly takes payment through Cash App, so the payment provider is still open. Options: (a) **Stripe with Cash App Pay enabled**: clients still pay with Cash App, the app can mark sessions paid automatically, and Stripe stays the out-of-band record; or (b) **Cash App for Business only**: no integration, the trainer marks payments in the dashboard, and the Cash App transaction history is the out-of-band record. Either way the app never handles card or bank details. Decide with the trainer before the payments phase.

## ADR-008: Data retention — delete booking data after the session
- **Context:** Booking details aren't needed once a session has happened. Keeping them only adds exposure.
- **Decision:**
  - **Booking receipts:** deleted after the session date. A Gmail filter labels `[Booking]` emails `smoke-bookings`. A daily Apps Script (`purgePastBookingReceipts`, about 2 AM) trashes past-dated ones, and Gmail purges trash after 30 days.
  - **Signup receipts:** kept as the client record.
  - **Payment records:** kept in Stripe for tax and disputes; the accountant sets the retention period.
  - **In the app:** past bookings keep only the date and session type for stats; other details are cleared.
- **Consequences:** Data minimization and retention (NIST CSF PR.DS). Each booking receipt is fully gone about 30 days after its session.

## ADR-009: Business accounts are owned by the trainer (proposed — confirm with the trainer)
- **Context:** The business Gmail holds client signup records, and Stripe holds payments, payouts and tax information. Mason runs the app as a paid service.
- **Decision:** The business Gmail and Stripe accounts are created in the trainer's name and owned by him. Mason gets access to the Gmail through **Gmail delegation** (no shared password) and limited access to Stripe as a team member. Infrastructure accounts (GitHub, Supabase, Netlify) are run by Mason as operator.
- **Consequences:** The trainer keeps control of his business data and money if the arrangement ends. No password sharing. Access can be revoked per person. Requires the trainer to be present for setup.
- **Update (2026-12-01):** The domain `thesmoketraining.com` is registered by **Mason** on Cloudflare Registrar and stays in Mason's account (operator-run service). WHOIS redaction on, DNSSEC enabled, auto-renew on; the Cloudflare account must have TOTP 2-step login. Business Gmail and payment accounts stay trainer-owned. To do: a written agreement with the trainer on what happens to the domain if the arrangement ends.

## ADR-010: Database schema as versioned migrations (Supabase CLI)
- **Context:** Schema changes can be made by clicking in the Supabase dashboard, but those changes leave no history and can't be reviewed or reproduced.
- **Decision:** Every schema change is a SQL file in `supabase/migrations/`, committed to Git and applied with `npx supabase db push`. The Supabase CLI is a project dev dependency.
- **Consequences:** The schema is reviewable, reproducible and versioned with the code. Security settings such as RLS live in code, so they show up in diffs. Dashboard edits to the schema should be avoided.

## ADR-011: Deny-by-default database access
- **Context:** Supabase's Data API is public by design; the anon key ships to every browser. A table without RLS is readable by anyone.
- **Decision:** Every table enables RLS in the same migration that creates it, with no policies until access is designed. API roles get no grants by default (auto-expose off, plus an explicit `revoke`). Access is added table by table, with policies and grants together.
- **Consequences:** A forgotten policy fails closed (feature broken) instead of open (data leaked). Slightly more work per table.

## ADR-012: Reliability over visual effects
- **Context:** A rectangle glitch appeared on an AMD laptop in Chrome. Testing was confused because a file-sync problem left the laptop running a mix of old and new code. The clearest signal: the rectangle appeared exactly when the Cloudflare CAPTCHA iframe loaded.
- **Decision:** (1) The CAPTCHA runs on submit and stays invisible unless Cloudflare needs interaction, so no iframe loads with the page. (2) The WebGL smoke stays on desktop but is non-interactive, uses high precision and a sine-free hash, clamps its output, and hides itself on any GPU error or context loss. (3) Phones, small screens and devices without WebGL get a plain-CSS smoke instead. (4) The sign's red light is a CSS layer, not part of the shader. Effects are never allowed to block or break the login.
- **Consequences:** The desktop look is kept, with a reliable fallback everywhere else. Every file sent to the laptop is now verified byte-for-byte after writing.

## ADR-013: Two-step login policy
- **Context:** The trainer and operator can see or manage every client's data. Clients mostly book from phones and shouldn't face extra friction.
- **Decision:** TOTP authenticator codes are **required** for `trainer` and `operator` (forced setup before they can reach anything else, code on every sign-in) and **optional** for clients. Email codes are **not** used as a second factor, because the password can already be reset by email; one compromised inbox would defeat both steps. SMS is not used (weaker, Pro-only). Passkeys (Face ID / fingerprint) are the planned easier option once Supabase support is stable.
- **Consequences:** A stolen staff password alone can't open the dashboard. Clients keep a simple login. The check runs in the app now (`requireUser` in `src/lib/mfa.ts`); Phase 3 RLS policies will also require `aal2` for staff access, so skipping the UI won't help.

## ADR-014: Access rules enforced in the database
- **Context:** The Supabase Data API is public; the publishable key ships to every browser. Anything the app hides but the database allows is reachable by calling the API directly.
- **Decision:** Every rule lives in Postgres as a column-level GRANT plus an RLS policy, written as a migration:
  - **Client:** read/edit own profile (name and phone only; `role` has no update grant), see scheduled sessions, see own bookings. No direct booking inserts; booking goes through a locked function in Phase 4.
  - **Trainer:** all profiles, sessions and bookings, **only when the session is `aal2`** (two-step verified). Password-only trainer sessions get client-level access.
  - **Operator:** own profile only, no client data (least privilege; operator runs security, not the business).
  - **Logged out:** nothing.
  - No DELETE grants anywhere: sessions and bookings are cancelled, not deleted.
  - Helper functions (`current_app_role`, `is_trainer`) live in a non-exposed `private` schema, `security definer` with an empty `search_path`.
- **Consequences:** Skipping the UI gains nothing. Rules are reviewable in Git and proven by `supabase/tests/rls_tests.sql`, which runs as each role inside a rolled-back transaction and must stay 25/25 PASS after every schema change.

## ADR-015: Booking model
- **Context:** The trainer runs one kind of session: a time slot with him. Clients come alone or bring friends; a group takes the same time on his schedule as a solo session. Group classes don't repeat weekly.
- **Decision:**
  - The trainer **posts open slots**; clients book one.
  - **One booking per slot.** The booker enters how many people are coming and each guest's **first name and last initial**. Guests don't need accounts.
  - Each slot has a **max party size** (default 4) set by the trainer.
  - Clients can cancel up to **12 hours** before the start. After that, only the trainer can cancel.
  - **Payment is optional online;** clients can pay in person. Each booking has a payment status (unpaid / paid in person / paid online) that the trainer updates.
- **Consequences:** Guests are minimal data (name and initial only, no contact info) and are cleared after the session under ADR-008. Booking goes through one locked database function, so two clients can't grab the same slot at once (control #10).

## ADR-016: Group slots and phone-first posting
- **Context:** Some clients train alone or with friends (private); others want to join a shared group session that stays open until it fills. The trainer posts from his phone and needs it to be quick.
- **Decision:**
  - Each slot is **private** (one booking; the booker brings friends up to the max) or **group** (stays listed until full; separate clients each book spots, and their friends count toward the max). Amends ADR-015's "one booking per slot".
  - `book_session` counts seats under the existing row lock. A unique index stops one client booking the same slot twice. Clients see "N spots left", never who else booked.
  - The trainer posts in batches: tap days (next 3 weeks) and start times, choose length, type and max people, then post every combination at once. Past times and overlaps are skipped and reported.
  - After sign-in, the trainer lands on the Dashboard and clients land on Book. A web app manifest and icon allow "Add to Home Screen" once the site is live on HTTPS.
- **Consequences:** Removed the one-active-booking-per-slot unique index; double-booking protection for private slots now relies on the row lock (bookings can only be created through `book_session`). Covered by `booking_tests.sql` (30 checks, mutation-tested).

## ADR-017: Trainer books for people who text, and can fix names
- **Context:** Many clients text the trainer instead of using the site. He also needs to fix names on bookings (typos, a different friend coming).
- **Decision:**
  - The 2-step-verified trainer can **add a booking** on any open slot with just a name, party size and friends' names. The person needs no account. Stored as `client_id = null` plus `booker_name`.
  - He can **edit** the name, party size and friends on any booking. On a client's own booking the name is a display override; leaving it blank shows their account name again.
  - Both go through database functions (`trainer_book`, `trainer_edit_booking`) that check the trainer role + `aal2`, lock the slot, and apply the same seat rules as client bookings. Clients can't call them.
  - Only names are stored for these bookings, no phone or email (data minimization). Retention clean-up in Phase 5 clears `booker_name` with `guest_names`.
- **Consequences:** `bookings.client_id` is now nullable, with a check that every booking has an account or a name. This exposed a latent bug: `cancel_booking` compared `client_id <> caller`, which is NULL (not true) for a no-account booking, so a client could have cancelled one. Fixed with `IS DISTINCT FROM`, caught by a new test, and mutation-tested (reverting the fix fails exactly that test). `booking_tests.sql` grows to 45 checks.

## ADR-018: Audit log and automatic name clean-up
- **Context:** Control #11 needs a record of who changed what ("I never cancelled that"). ADR-008 says booking details shouldn't outlive the session. The two pull against each other: a log that copies names would keep them forever.
- **Decision:**
  - **Audit log in the database, written by triggers** on `bookings`, `sessions` and `profiles`. Every change is recorded no matter which path made it (app, function, or admin in SQL). Each entry holds time, who (`actor_id`, role, or `system`), action and what changed (old → new for status, payment, party size, role, slot time).
  - **No names or phone numbers in the log.** It records *that* names changed (`names_changed: true`), not the names.
  - **Append-only:** no API role can insert, edit or delete entries; a trigger blocks edits and deletes even for the database admin. Only entries over 365 days old can be deleted.
  - **Operator only, two-step verified** (`private.is_operator()` requires `aal2`). The trainer can't read it (ADR-005: separation of duties). Operator screen: `/audit`, last 200 entries.
  - **Name clean-up:** a daily job (pg_cron, 2:15 AM Central) clears `booker_name` and `guest_names` on bookings whose session ended **7+ days** ago, and stamps `details_purged_at`. The 7 days give the trainer time to sort out payments and no-shows. Date, party size, status, payment and the client account link stay for stats. The same job deletes audit entries older than a year, and logs one summary entry per run.
- **Consequences:** Name checks on `bookings` are relaxed only for cleared rows. The trainer dashboard only lists upcoming slots, so cleared names never show there. Proven by `supabase/tests/audit_tests.sql` (25 checks), mutation-tested with 7 deliberate breaks (no tamper trigger, open policy, operator without `aal2`, names in the log, too-early clean-up, per-row clean-up logging, missing cancel action); each failed the matching tests.

## ADR-019: Security headers and the launch domain
- **Context:** Control #12. Browsers enforce protections only when the site asks for them. The app is about to go public on Netlify.
- **Decision:**
  - **Headers on every response** (`next.config.ts`): Content-Security-Policy, `X-Frame-Options: DENY` + `frame-ancestors 'none'` (no clickjacking), `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`, a Permissions-Policy that turns off camera, mic, location and payment APIs, `Cross-Origin-Opener-Policy: same-origin`, HSTS (1 year, production only), and no `X-Powered-By`.
  - **CSP allowlist:** scripts only from the site itself and Cloudflare Turnstile; frames only Turnstile; API calls only to the site and the Supabase project; no plugins (`object-src 'none'`); forms post only to the site; `<base>` locked.
  - **Known gap:** `script-src` allows `'unsafe-inline'` because Next.js inlines its bootstrap scripts. A nonce-based CSP would close it but forces every page to render per request; revisit after launch. `'unsafe-eval'` is allowed **only in `next dev`**, detected from the Next.js phase (not `NODE_ENV`, which differed on the dev laptop and broke page loading).
  - **Domain:** `thesmoketraining.com` (Cloudflare Registrar, DNSSEC, WHOIS redaction). Netlify hosts the site; Cloudflare runs DNS. Launches on the domain directly.
- **Consequences:** Verified locally: headers present, login/forgot-password load with no CSP violations in a headless browser; signed-in pages, booking, cancel and the audit log work in Chrome. Re-check on the live site with securityheaders.com and the ZAP scan.

## ADR-020: Weekly encrypted backups with an automatic restore test
- **Context:** Control #15. The Supabase free tier has no backups or point-in-time restore; one bad migration, mistaken SQL or account problem could lose every booking. A backup that has never been restored isn't proof of anything.
- **Decision:**
  - **GitHub Actions, weekly** (Sundays 08:45 UTC, after the nightly name clean-up) and on demand. Data-only dump of `profiles`, `sessions`, `bookings`, `audit_log`; the schema comes from `supabase/migrations`.
  - **Least-privilege login:** a dedicated `backup_reader` role (migration `20261201070000`): SELECT on the four tables via read-all RLS policies scoped to that role only. No writes, no `auth` schema, no `private` functions. Password set by hand in Supabase and stored only as a GitHub secret, never in Git.
  - **Restore test every run:** the dump is loaded into a throwaway Postgres rebuilt from the migrations; the run fails unless every table's row count matches. Logs show only PASS/FAIL (logs become public with the repo).
  - **Encryption:** `age` to the operator's public key; the private key stays in the operator's password manager. GitHub stores backups it cannot read.
  - **Retention:** artifacts kept 35 days (5 weekly copies). Recovery point: up to 7 days.
  - **Found while designing restore:** `TRUNCATE` bypassed the audit log's row-level append-only trigger. Added a statement-level `BEFORE TRUNCATE` block (migration `20261201065000`) and a test; mutation-tested.
- **Key type:** classic X25519 age key (`age-keygen -pq=false`), not the newer post-quantum hybrid. The CI runner's packaged `age` may not support PQ keys, and each backup expires after 35 days, so "harvest now, decrypt later" risk is low. Revisit when PQ age is standard on Ubuntu runners.
- **Guard:** `dump.sh` validates the connection string's shape (must be `backup_reader`, alphanumeric password) before any tool sees it and never echoes it. Added after a malformed secret made `pg_dump` print the password into a log (see BUILD_LOG).
- **Consequences:** `auth.users` isn't backed up (Supabase-managed; on total project loss clients re-register). Encrypted backups can contain names for up to ~6 weeks, which extends ADR-008's in-app 7-day window; acceptable because they're encrypted and auto-expire. Restore steps in [RUNBOOK_BACKUP.md](RUNBOOK_BACKUP.md).

## ADR-021: Booking rate limits in the database
- **Context:** Control #13. Supabase already rate-limits sign-up, sign-in and code checks per IP, but nothing stopped a signed-in client (or a script using a stolen client session) from booking every open slot, or booking and cancelling over and over.
- **Decision:** A `BEFORE INSERT OR UPDATE OF status` trigger on `bookings` (migration `20261201080000`), so it covers every path that creates or cancels a client booking, now and later. Per client:
  - **5 new bookings per rolling hour** → `rate_limited`
  - **8 upcoming active bookings at once** → `too_many_upcoming` (stops slot hoarding)
  - **5 cancellations per rolling 24 hours** → `rate_limited` (stops book/cancel churn)
  - **Exempt:** the trainer with a 2-step-verified (`aal2`) session, and trainer-made bookings with no account. A trainer signed in with a password only (`aal1`) is limited like a client.
  - The client's profile row is locked first, so parallel requests from one client are counted in order.
  - Friendly app messages tell the client to wait or text the trainer.
- **Consequences:** Limits are per account, not per IP, which fits a small gym where every booker is signed in. Numbers are a starting point; change them in one migration if the trainer's clients need more. Proven by `supabase/tests/rate_limit_tests.sql` (13 checks), mutation-tested with 6 deliberate breaks; the first run missed "exempt the trainer without `aal2`", so a test was added and now catches it.

## ADR-022: Uptime monitoring with GitHub Actions
- **Context:** Control #14. The common free monitor (UptimeRobot) restricts its free plan to non-commercial use, which doesn't fit a paid client site (same reasoning as ADR-004). Separately, Supabase free projects pause after about a week without activity.
- **Decision:** An hourly GitHub Actions workflow (`.github/workflows/uptime.yml` → `scripts/uptime/check.sh`) checks: login page returns 200 with the site name; `http://` redirects to `https://`; HSTS and CSP headers present; TLS certificate valid for 14+ days; the database answers a trivial read as the read-only `backup_reader` role (same secret as backups, same shape guard, never echoed). Any failure fails the run, and GitHub emails the owner.
  - The database read doubles as a keep-alive so the free project doesn't pause.
  - Logs print PASS/FAIL only.
- **Consequences:** Detection within about an hour (GitHub's scheduler can run late; acceptable for a small gym). Uses about 720 Actions minutes a month while the repo is private (free allowance 2,000); free once public. GitHub disables scheduled workflows after 60 days without repo activity; re-enable from the Actions tab if that happens. Error monitoring for app exceptions (e.g. Sentry) is deferred until after launch.

## ADR-023: OWASP ZAP baseline scan in GitHub Actions
- **Context:** Control #16 calls for an outside-in scan of the live site.
- **Decision:** `zaproxy/action-baseline` (pinned `v0.15.0`) runs on demand and monthly against `https://thesmoketraining.com/`. Baseline mode spiders and runs **passive** checks only (no form submissions or attack payloads), so it's safe on production. The report is a 30-day artifact; **GitHub issue creation is off**, because issues (and their findings) become public with the repo. Rule overrides live in `.zap/rules.tsv`, each with a triage reason in `docs/ZAP_FINDINGS.md`.
- **Consequences:** Doesn't log in, so signed-in pages are only covered by the database tests and manual review. An authenticated or active scan against a staging copy is a possible later step.

## ADR-024: Make the repository public
- **Context:** Phase 7. The repo is a portfolio piece; public repos also get GitHub secret scanning and push protection for free (control #2).
- **Decision:** Before flipping visibility: full-history gitleaks scan, confirm `.env.local`, `RESUME_NOTES.md` and the age key were never committed, confirm no workflow log or artifact exposes a secret (backups are age-encrypted; ZAP reports hold only triaged public-page findings). Then make it public and turn on secret scanning, push protection, and private vulnerability reporting.
- **Consequences:** Anyone can read the code, migrations, tests and docs. Security doesn't rely on secrecy of the code: secrets live only in Supabase, GitHub Actions secrets, Netlify env (public keys only) and the password manager. Workflow logs and artifacts become visible to signed-in GitHub users; scripts print PASS/FAIL only.

## ADR-025: Cash App payment link (no online checkout yet)
- **Context:** The trainer is paid mostly through Cash App. Clients could only "pay at the session". Stripe checkout was considered and deferred: it adds the app's first server-side secret, a webhook and fees, and the trainer doesn't need automatic payment tracking yet.
- **Decision:** A "Pay with Cash App" button on unpaid upcoming bookings (My bookings) that opens `https://cash.app/<$Cashtag>` in a new tab; clients are asked to put their name in the Cash App note. Paying in person still works, and the trainer still marks bookings paid. The `$Cashtag` lives in a one-row `business_settings` table (migration `20261202090000`), editable from the Dashboard's Payments section.
  - **Threat:** whoever changes this value redirects clients' money. So only a 2-step-verified trainer can change it (RLS + column grant), every change is audited with old and new values, and the format is checked in the database and again in the app before a link is built.
  - The real `$Cashtag` isn't in the migration (public repo); it's set after deploy.
  - No amount is filled in until the trainer sets prices.
- **Consequences:** The site can't confirm a Cash App payment; marking paid stays manual. Proven by `supabase/tests/settings_tests.sql` (24 checks), mutation-tested with 7 deliberate breaks (role check without `aal2`, open policy, no format check, no audit, logged-out read, no single-row rule, insert granted), all caught. Stripe remains an option (ROADMAP).

## ADR-026: Gym locations on slots
- **Context:** The trainer works out of two MMA gyms. Slots had no location, so clients couldn't tell where a session was.
- **Decision:** A `locations` table the trainer manages from the Dashboard (name, optional address), and `sessions.location_id` (migration `20261204100000`).
  - **The trainer picks the gym per slot** when posting (one gym = picked automatically) and can move a slot to another gym. Clients see the gym on every open slot, can filter by gym, and get a Google Maps directions link when an address is set. My bookings shows the gym too.
  - **The gym list is editable, not hard-coded,** so a third gym needs no code change. Gyms are **deactivated, never deleted**, so past slots and bookings keep showing where they were.
  - **Database rules:** a new or moved slot must point at an active gym (`location_inactive`); names are unique ignoring capitals and trimmed; only a 2-step-verified trainer can add or change gyms; no delete for any API role; every gym change and slot move is audited with old and new values (gym names are business info, not client data).
  - **Overlap check stays across all gyms:** he can't be at two gyms at once.
  - Directions links are built only from the stored address, URL-encoded, always to `google.com/maps`.
- **Consequences:** `location_id` is nullable so slots posted before this stay valid ("No gym set"; the trainer can set one). The weekly backup now dumps five tables, including `locations`. Moving a slot doesn't notify booked clients yet (no email/SMS); the app reminds the trainer to text them. Proven by `supabase/tests/location_tests.sql` (33 checks), mutation-tested with 8 deliberate breaks, all caught.

## ADR-027: Venmo and Apple Pay payment options
- **Context:** The trainer also takes Venmo and Apple Pay (Apple Cash), and clients can still pay cash at the session. ADR-025 only offered Cash App.
- **Decision:** Two more settings on `business_settings` (migration `20261213100000`): `venmo_username` and `applecash_phone`. Unpaid upcoming bookings on My bookings show every option that is turned on, plus "Cash at the session" (always shown):
  - **Venmo:** button to `https://venmo.com/u/<username>` (Venmo's profile link; opens the app on a phone).
  - **Apple Pay:** shows the number and an `sms:` link that opens Messages to it; on an iPhone the client taps +, then Apple Cash. Apple Cash only works between iMessage users, so Android clients use another option.
  - **Cash App:** unchanged.
  - The trainer edits all three in one Payments form on the Dashboard; a blank box turns that option off. He still marks bookings paid.
  - **Same protections as the $Cashtag (ADR-025):** only a 2-step-verified trainer can change them, formats are checked in the database and again in the app, every change is audited with old and new values, logged-out visitors can't read them. Links are built only from validated values and only to each service's own domain.
  - The real handle and number are entered on the Dashboard after deploy, not in the public repo.
- **Consequences:** The Apple Pay number is visible to every signed-in client; it's the business number clients already text, and the trainer agreed to show it. Payments still aren't confirmed automatically. Proven by `supabase/tests/payment_options_tests.sql` (28 checks), mutation-tested with 7 deliberate breaks (no Venmo format check, loose phone check, no Venmo audit, no Apple Pay audit, logged-out read, update policy without `aal2`, update grant removed), all caught.
