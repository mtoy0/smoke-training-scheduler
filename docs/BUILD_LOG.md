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
- Generated an ed25519 SSH key for commit signing (details in [DEV_SETUP.md](DEV_SETUP.md))

**Problems / fixes**
- `ssh-keygen` couldn't save the key because `~\.ssh` didn't exist; created the folder and re-ran it

**Learned**
- Git author name/email is just a public label, not proof; commit signing provides the proof
- Use a GitHub noreply email so a personal email isn't exposed in public commit history
- Secret scanning and push protection are free only on public repos; gitleaks covers the gap while the repo is private

**Next**
- Finish signing setup, `gh` login, first commit, private repo, Dependabot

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
