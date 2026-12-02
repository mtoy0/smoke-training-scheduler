# The Smoke Training: Scheduler

Live: **https://thesmoketraining.com**

A booking app for an MMA and fitness trainer who used to run his schedule from a phone notes app. He posts open time slots from his phone; clients book a private session (with friends) or a spot in a group session; he can also book for people who text him. Built as a paid client project and a security portfolio piece: every rule is enforced in the database, tested, and documented.

> The repo contains code and docs only. No client data is ever committed.

## What it does
- **Trainer (phone-first):** post a batch of slots in a few taps (days × times, private or group, capacity), see rosters, mark attended / no-show / paid, add or edit bookings for clients who text
- **Clients:** book a slot, bring friends (first name + last initial), cancel up to 12 hours before
- **Operator (security):** append-only audit log of every booking, slot and role change

## Security highlights
| Area | What's in place | Proof |
|---|---|---|
| Access control | Row Level Security + column grants on every table; staff access requires a 2-step-verified (`aal2`) session **in the database** | 25 access tests |
| Business logic | Booking through row-locked functions: no double-booking or overbooking under concurrent clicks; 12-hour cancel rule | 45 booking tests |
| Abuse | Per-client limits: 5 bookings/hour, 8 upcoming, 5 cancellations/day; CAPTCHA enforced server-side | 13 rate-limit tests |
| Accountability | Trigger-written, append-only audit log (blocks update/delete/TRUNCATE, even for the admin); stores no names | 26 audit tests |
| Privacy | Data minimization; guest and booker names auto-cleared 7 days after the session | tested |
| Auth | Email confirmation, 12-char passwords, TOTP required for trainer/operator, no account enumeration | |
| Web | CSP, HSTS, anti-framing, nosniff, Referrer/Permissions policies; OWASP ZAP baseline triaged | [ZAP findings](docs/ZAP_FINDINGS.md) |
| Resilience | Weekly encrypted backups with an automatic restore test; hourly uptime check | [Backup runbook](docs/RUNBOOK_BACKUP.md) |
| Supply chain | Signed commits, gitleaks before every commit, Dependabot, secret scanning + push protection | |
| Email | SPF `-all`, DMARC `p=reject`, null MX until real email is set up | |

All tests are **mutation-tested**: each rule was deliberately broken to prove a test fails. Controls map to OWASP ASVS and NIST CSF 2.0 in [SECURITY.md](SECURITY.md).

## Stack
| Layer | Choice |
|---|---|
| App | Next.js 16 (App Router, TypeScript, Tailwind), installable on a phone home screen |
| Database + auth | Supabase (Postgres, RLS, Auth with TOTP MFA), schema as versioned migrations |
| Hosting | Netlify (production public, previews private); domain + DNS on Cloudflare (DNSSEC) |
| CAPTCHA | Cloudflare Turnstile (invisible, verified by Supabase) |
| Automation | GitHub Actions: weekly encrypted backup + restore test, hourly uptime, monthly ZAP scan |

## Docs
- [Security controls](SECURITY.md) · [Threat model](docs/THREAT_MODEL.md) · [Incident response](docs/INCIDENT_RESPONSE.md)
- [Decisions (ADRs 1–24)](docs/DECISIONS.md) · [Data model](docs/DATA_MODEL.md) · [Authentication](docs/AUTH.md)
- [Build log](docs/BUILD_LOG.md): what was built each session, problems hit, and lessons (including a real secret-exposure incident and its fix)
- [Roadmap](docs/ROADMAP.md) · [Dev setup](docs/DEV_SETUP.md) · [Backup runbook](docs/RUNBOOK_BACKUP.md) · [ZAP findings](docs/ZAP_FINDINGS.md)

## Run locally
1. Node.js LTS, then `npm install`
2. Copy `.env.example` to `.env.local` and fill in your own Supabase project URL, publishable key and Turnstile site key
3. `npx supabase link` then `npx supabase db push --remote` to create the schema
4. `npm run dev` → http://localhost:3000
5. Run the tests: paste each file in `supabase/tests/` into the Supabase SQL Editor (they roll back everything); expect all PASS

Full walkthrough with reasons for each step: [DEV_SETUP.md](docs/DEV_SETUP.md).

## Status
Live and in use. Next: branded email on the trainer's domain (custom SMTP, receipts), nonce-based CSP, payments (Stripe with Cash App Pay, or Cash App only).
