# Trainer onboarding (on site, ~10 minutes)

Run on the day the trainer gives you his business email. Needs: your laptop signed in to Supabase (with your authenticator), his phone with an authenticator app installed.

## 1. He signs up (his phone)
1. Open https://thesmoketraining.com, tap **Sign up**, use his **business email**, his own password (12+ characters, saved in his password manager).
2. Open the confirmation email and tap the link.

## 2. You promote him (Supabase → SQL Editor)
Replace `TRAINER_EMAIL_HERE` with his email in **both** queries.

**Check** (expect exactly 1 row, `email_confirmed_at` filled in, role `client`):
```sql
select u.id, u.email, u.email_confirmed_at, p.full_name, p.role
from auth.users u
join public.profiles p on p.id = u.id
where u.email = lower(trim('TRAINER_EMAIL_HERE'));
```

**Promote** (expect 1 row back with role `trainer`; 0 rows = email wrong or not confirmed yet):
```sql
update public.profiles p
set role = 'trainer'
from auth.users u
where u.id = p.id
  and u.email = lower(trim('TRAINER_EMAIL_HERE'))
  and u.email_confirmed_at is not null
  and p.role = 'client'
returning p.id, p.full_name, p.role;
```

The audit log records this as `profile.role_changed` by `system`.

## 3. He sets up two-step login (his phone)
1. Open https://thesmoketraining.com/start (or refresh). The app sends him straight to two-step setup; he can't reach the dashboard without it.
2. He scans the QR code with his authenticator app and enters the 6-digit code.
3. He lands on the **Dashboard**. Have him post one real slot to confirm it works.

## 4. Add it to his home screen
- **iPhone (Safari):** Share → Add to Home Screen → Add.
- **Android (Chrome):** ⋮ → Add to Home screen / Install app.

## 5. After
- Agree: if he loses his phone, you reset his two-step login only after confirming it's him in person or on a call (Supabase → Authentication → Users → his user → remove the MFA factor; he re-enrolls on next sign-in).
- Log it in `docs/BUILD_LOG.md`.

## Undo (wrong account promoted)
```sql
update public.profiles p
set role = 'client'
from auth.users u
where u.id = p.id
  and u.email = lower(trim('WRONG_EMAIL_HERE'))
  and p.role = 'trainer'
returning p.id, p.full_name, p.role;
```
