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
