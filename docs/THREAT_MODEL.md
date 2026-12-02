# Threat Model (STRIDE)

## Assets
- Client contact info (name, phone, email)
- Schedule and booking data
- Trainer and operator accounts
- API keys and database credentials
- Trainer's business Gmail (holds signup receipts) and Stripe account

## Trust boundaries
Browser ⇄ Next.js app ⇄ Supabase (Auth + Postgres) · Developer laptop ⇄ GitHub ⇄ Host

## Threats and mitigations
| STRIDE | Threat | Mitigation | Control # |
|---|---|---|---|
| Spoofing | Credential stuffing on login | CAPTCHA (server-enforced), rate limits, required TOTP for staff | 6, 13 |
| Spoofing | Stolen trainer/operator password | Required TOTP second step; email not used as second factor (inbox already resets the password) | 6 |
| Tampering | Client edits their role in user metadata | Roles stored server-side only | 7 |
| Tampering | Booking past seat limit via concurrent requests | Locked Postgres function | 10 |
| Repudiation | "I never cancelled that" | Trigger-written audit log of every booking, slot and role change, with who and when (ADR-018) | 11 |
| Tampering | Someone with database access edits or deletes audit entries to hide a change | Append-only trigger blocks edits/deletes even for the admin; no API write grants; tested | 11 |
| Info disclosure | Audit log or old bookings keep client and guest names forever | Log stores "names changed", never names; names cleared 7 days after the session; log entries deleted after a year | 5, 19 |
| Info disclosure | Trainer or a stolen staff password reads the audit trail | Audit log readable only by the operator with a two-step-verified session | 6, 11 |
| Info disclosure | Client A reads Client B's data through the API | RLS on every table, cross-account test | 8 |
| Info disclosure | Leaked service_role key | Never in browser or repo; push protection | 2 |
| Denial of service | Bot or stolen client session books every slot, or books and cancels repeatedly | Database trigger: 5 bookings/hour, 8 upcoming, 5 cancellations/day per client (ADR-021); CAPTCHA on sign-in | 13 |
| Elevation of privilege | Client reaches /admin or calls the API directly for other clients' data | RLS + column grants in the database (ADR-014); 25/25 automated tests | 7, 8 |
| Elevation of privilege | Stolen trainer password used against the API | Trainer policies require an `aal2` session in the database, not only in the app | 6, 8 |
| Tampering | Client edits their own role, marks themselves attended, or deletes bookings | No update grant on `role`; trainer-only booking updates; no DELETE grants | 7, 8 |
| Elevation of privilege | Signup request sends `role: trainer` in metadata | Signup trigger hard-codes `role = 'client'` | 7 |
| Spoofing | Phishing via open redirect: `/login?next=https://evil.com` | `next` only accepts same-site paths | 9 |
| Info disclosure | Login or forgot-password form reveals which emails have accounts | Same error for wrong email or password; forgot-password always says "if an account exists" | 6 |
| Spoofing | Crafted password-reset link redirects the session to an attacker's site | Supabase redirect allowlist; `next` limited to same-site paths; 15-minute link expiry | 6, 9 |
| Spoofing | Phishing email "from" @thesmoketraining.com (e.g. fake payment request) | SPF `-all`, DMARC `p=reject` (strict alignment), null MX until real email is set up | 20 |
| Info disclosure | Business Gmail compromised, exposing client receipts | Separate account, MFA, minimum data in receipts, booking receipts purged | 19, 20 |
| Elevation of privilege | Client calls `trainer_book` / `trainer_edit_booking` directly to book or rename for others | Functions require trainer role + `aal2`; tested as client and as trainer without 2-step | 7, 8 |
| Tampering | Client cancels a booking the trainer made for someone else (owner is NULL) | `cancel_booking` uses NULL-safe `IS DISTINCT FROM`; dedicated test, mutation-tested | 8, 10 |
| Denial of service | App or database outage loses the record of who paid or booked | Stripe + email receipts kept outside the app | 18 |
| Denial of service | Bad migration, mistaken SQL or account loss wipes bookings | Weekly backup with automatic restore test; restore runbook (ADR-020) | 15 |
| Info disclosure | Backups leak client and guest names (e.g. once the repo is public) | Encrypted with age to an offline key; read-only backup role; PASS/FAIL-only logs; 35-day expiry | 15, 19 |
| Tampering | Admin wipes the audit log with a single TRUNCATE | Statement-level BEFORE TRUNCATE block; tested | 11 |

_Review after every phase; add new threats as features are added._
