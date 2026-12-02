# Incident Response (one page)

Control #17 · NIST CSF RS.MA. What to do when something goes wrong. **Operator** = Mason (runs security). **Trainer** = business owner (decides what clients are told).

## 1. Triage (first 15 minutes)
| Severity | Examples | Response |
|---|---|---|
| **SEV-1** | Client data exposed; staff account taken over; secret key leaked publicly; database wiped | Operator acts **now**; tell the trainer the same day |
| **SEV-2** | Site down > 1 hour; backup or uptime check failing; spoofed email to clients | Fix within a day |
| **SEV-3** | ZAP or Dependabot finding; single odd login | Fix in the next work session |

Write down **what, when, how found** before changing anything: screenshot it, and note the time (Central).

## 2. Contain (playbooks)
| Situation | Do this |
|---|---|
| **Secret leaked** (DB password, Supabase secret key, Turnstile secret, age key) | Rotate it first, then clean up: `backup_reader` → [RUNBOOK_BACKUP](RUNBOOK_BACKUP.md#rotating-the-backup-password); Supabase keys → Project Settings → API keys (roll), update Netlify env if the publishable key changed; Turnstile → Cloudflare → rotate secret, update Supabase Attack Protection. Delete any log or run that shows it. Check audit log and Supabase Auth logs for use |
| **Staff account takeover** | Demote first (SQL Editor: `update public.profiles set role='client' where id='<user id>'`; audited). End sessions: `delete from auth.sessions where user_id='<user id>'` (current access tokens expire within the hour). Reset the password and remove/re-enroll the authenticator (Authentication → Users). Restore the role once secure |
| **Suspicious data change** | Audit log (`/audit`, operator + 2-step) shows who/what/when. Revert by hand, or restore from backup ([RUNBOOK_BACKUP](RUNBOOK_BACKUP.md#restore-real-incident)) |
| **Bad migration / data loss** | Stop pushing changes. Restore the last good backup per the runbook; re-run all four test suites |
| **Site down** | Check [Netlify status](https://www.netlifystatus.com), [Supabase status](https://status.supabase.com), the uptime run log. Roll back in Netlify → Versions → previous deploy → Publish |
| **Abuse / bot booking** | Rate limits cap it (ADR-021). Cancel the bookings as trainer; disable the account in Supabase Auth |
| **Spoofed email** | DMARC `p=reject` should block it; collect the headers and warn clients by text |
| **Lost laptop** | Revoke its SSH signing key on GitHub; sign out of Supabase/Netlify/Cloudflare/GitHub sessions; the age backup key is also in the password manager |

## 3. Recover and tell people
- Confirm the fix: uptime check green, all four test suites pass, audit log looks normal.
- **Clients:** the trainer decides wording; tell affected clients plainly what happened, what data, and what to do. The app holds names, phone numbers (optional), emails and bookings only. No card, SSN or health data, which most US breach laws (including Oklahoma's) focus on; check current law if data was exposed.
- **Accounts:** if passwords might be exposed, force resets.

## 4. Learn (within a week)
Add a BUILD_LOG entry: timeline, root cause, what worked, what changes. Add a test or check that would have caught it.

## Incident log
| Date | Sev | What | Response | Follow-up |
|---|---|---|---|---|
| 2026-12-01 | SEV-2 | `backup_reader` password printed in a GitHub Actions log (malformed secret echoed by `pg_dump`) and later shown in screenshots | Run + log deleted; password rotated 3× until no exposure; private repo, read-only role | `dump.sh` validates the secret's shape without echoing it; rotation procedure in the runbook |
