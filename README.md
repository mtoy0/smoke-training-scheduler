# The Smoke Training — Scheduler

A secure scheduling and client-management web app for an MMA / fitness trainer, built to replace scheduling in a phone notes app.

> Portfolio note: the repo uses **fake seed data only**. No real client data is stored here.

## What it does
- Trainer dashboard: today's sessions, rosters, client list (works on phone, installable to home screen)
- Client self-booking for **private** and **group** sessions with seat limits
- Check-in, cancellations, and (later) session packs, text reminders, payments

## Stack
| Layer | Choice |
|---|---|
| Frontend | Next.js (App Router, TypeScript), installable PWA |
| Database + auth | Supabase (Postgres, Row Level Security, Auth with MFA) |
| Hosting | Netlify or Cloudflare Pages (free tier allows commercial use) |
| Monitoring | Supabase logs, in-app audit log, Sentry, UptimeRobot |

## Security highlights
- Row Level Security on every table; authorization enforced in the database, not just the UI
- Role separation: client / trainer / operator (security)
- Seat limits enforced by a locked Postgres function (no race-condition overbooking)
- Secrets never committed; gitleaks + GitHub push protection
- Mapped to OWASP ASVS and NIST CSF 2.0 — see [SECURITY.md](SECURITY.md)

## Docs
- [Roadmap (phases 0–7)](docs/ROADMAP.md)
- [Build log](docs/BUILD_LOG.md)
- [Dev environment setup](docs/DEV_SETUP.md)
- [Data model](docs/DATA_MODEL.md)
- [Authentication](docs/AUTH.md)
- [Decisions (ADRs)](docs/DECISIONS.md)
- [Threat model](docs/THREAT_MODEL.md)
- [Security controls](SECURITY.md)

## Run locally
_To be added in Phase 0._
