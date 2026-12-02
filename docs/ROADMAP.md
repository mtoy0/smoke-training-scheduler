# Roadmap

Eight phases (0–7). Each phase ends with a security check before moving on. Control numbers refer to [SECURITY.md](../SECURITY.md).

| Phase | What gets built | Controls | Status |
|---|---|---|---|
| **0** | Setup: tools, repo, accounts, MFA, signed commits, Dependabot | #1, #2, #3, #20 | ✅ Done 2026-11-30 (business Gmail and Stripe wait for the trainer) |
| **1** | Data model: `profiles`, `sessions`, `bookings`; RLS deny-by-default; schema as migrations | #4, #5, #8 (partial) | ✅ Done 2026-11-30 (commit `867c066`) |
| **2** | Sign-up and login, CAPTCHA, trainer/operator MFA, profile auto-created with role forced to `client`, forgot password, app connected via `.env.local` | #6, #7 | ✅ Done 2026-11-30 (cross-device email links moved to Phase 6) |
| **3** | Access rules: RLS policies and API grants per table; staff policies require MFA (`aal2`); test proving Client A can't read Client B | #8 | ✅ Done 2026-11-30 (25/25 RLS tests pass) |
| **4** | Booking: client booking screen, trainer dashboard, server-side validation, atomic seat-limit booking (no overbooking under simultaneous clicks) | #9, #10 | ✅ Done 2026-12-01 (commit `ad9c70f`; group slots, phone-first posting, trainer books for texters) |
| **5** | Audit log, out-of-band email receipts, data retention cleanup | #11, #18, #19 | 🟨 In progress: audit log + name clean-up built (ADR-018); receipts wait for the business Gmail and Phase 6 email sending |
| **6** | Launch hardening: security headers, rate limiting, error monitoring and uptime alerts, backups with a tested restore, OWASP ZAP scan, **custom SMTP on the trainer's domain for auth and receipt emails** (built-in sender is capped at 2/hour, and email templates can't be edited without it), then switch confirm/reset templates to `token_hash` links so they work on any device; **go live on Netlify** | #12–#16 | ✅ Done 2026-12-01 except email: headers (#12), rate limits (#13), uptime (#14, error tracking deferred), backups (#15), ZAP (#16); live and public on thesmoketraining.com. Custom SMTP/branded email waits for the trainer's Gmail |
| **7** | Incident response one-pager, final review, make the repo public (turn on push protection) | #17, #2 | ✅ Done 2026-12-01: incident-response plan; repo public with secret scanning, push protection, private vulnerability reporting, CodeQL |

**Milestones**
- After **Phase 4**, the trainer can start using the app.
- After **Phase 7**, it's production-grade and ready to show on the resume.

**After launch**
- Payments, step 1 (with the trainer's setup): Cash App button with his $Cashtag and prices; trainer still marks bookings paid. Step 2, only if he wants it later: Stripe checkout (cards + Cash App Pay), which adds the app's first server-side secret and a webhook (see ADR-007)
- Trainer push notifications: alerts on the trainer's home-screen app for new bookings and cancellations (service worker + Web Push; needs VAPID keys, opt-in on his phone; messages carry time and slot type only). No client reminders for now: the trainer texts clients himself
- Session packs
- Client email reminders or text reminders: not planned (decided 2026-12-01); revisit only if no-shows become a problem
