# Authentication

How sign-up, login and sessions work, and the security decision behind each piece.

## Flow
1. **Sign up** (`/login` → "Create an account"): name, email, password (12+ chars). When the form is submitted, a Cloudflare Turnstile CAPTCHA runs in the background (`execution: execute`, `appearance: interaction-only`); the box only appears if Cloudflare needs the person to click it. Supabase checks the CAPTCHA token server-side with the Turnstile **secret** key, which lives only in the Supabase dashboard.
2. **Database trigger** (`handle_new_user`) creates a `profiles` row with `role = 'client'`. The role is never taken from the request (control #7).
3. **Confirm email:** the user clicks the link in their email. It lands on `/auth/confirm`, which verifies the token and logs them in.
4. **Sign in:** email + password + CAPTCHA. A wrong email and a wrong password show the same message ("Invalid email or password") so the form doesn't reveal which emails have accounts.
5. **Session:** stored in cookies by `@supabase/ssr` so server-rendered pages know who's logged in. `src/proxy.ts` refreshes it on every request.
6. **Sign out:** a Server Action ends the session and returns to `/login`.
7. **Forgot password:** `/forgot-password` takes an email + CAPTCHA and always answers "If an account exists, we sent a link" (no account enumeration). The email link goes through `/auth/confirm?next=/reset-password`, which signs the user in for the reset. `/reset-password` (protected by the proxy) sets the new password and redirects to My account. The link expires in 15 minutes.

## Two-step login (MFA)
- **Who:** required for `trainer` and `operator`, optional for clients (ADR-013).
- **Setup:** `/account/security` creates a TOTP factor and shows a QR code (or a setup key to paste on a phone), then verifies the first code. Half-finished setups are removed first, so the 2-factor limit isn't hit.
- **Sign-in:** after the password, if the account has a factor, the user goes to `/mfa` for the 6-digit code. A password reset doesn't skip it.
- **Enforcement:** `requireUser()` in `src/lib/mfa.ts` runs on protected pages:
  - not signed in → `/login`
  - has a factor but no code yet (session `aal1`) → `/mfa`
  - staff role with no factor → forced setup at `/account/security`
  - Factors are read with `listFactors()` (fresh from the server). The AAL "nextLevel" from the session cookie can be stale right after setup and caused a redirect loop.
- **Roles** are only changed by an admin in SQL, e.g. `update public.profiles set role = 'operator' where id = (select id from auth.users where email = '...');`

## Layers of protection on `/account`
| Layer | Where | What it does |
|---|---|---|
| Proxy | `src/proxy.ts` | Redirects logged-out visitors to `/login`. Verifies the session token's signature (`getClaims`) |
| Page | `src/app/account/page.tsx` | Re-checks the user with Supabase Auth (`getUser`) before rendering |
| Database | RLS policy "Users can read their own profile" | Even with a valid login, a user can only read **their own** profile row |

The proxy is only a first gate. Next.js docs warn that matcher changes can silently remove proxy coverage, so pages, Server Actions and the database each check access themselves (defense in depth).

## Other protections in the code
- **Open-redirect protection:** `?next=` is only followed if it's a path on this site (`src/lib/safe-redirect.ts`). `https://evil.com` and `//evil.com` fall back to `/account`.
- **CAPTCHA on submit:** a fresh single-use token is requested on every sign-in / sign-up attempt. If Cloudflare can't be reached, the form shows "Security check failed" and the request is never sent.
- **Keys:** the browser only ever gets the publishable key and the Turnstile site key. No secret is in the app code or `.env.local`.

## Verifying the CAPTCHA is enforced
The CAPTCHA only protects anything if **Supabase** requires it. A bot can skip the web page and call the Auth API directly. Test from PowerShell in the project folder:
```powershell
$key = (Select-String '^NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=' .env.local).Line.Split('=',2)[1]
try { Invoke-RestMethod -Method Post -Uri "https://<project-ref>.supabase.co/auth/v1/token?grant_type=password" -Headers @{apikey=$key} -ContentType "application/json" -Body '{"email":"bot-test@example.com","password":"NotARealPass123!"}' } catch { (New-Object IO.StreamReader($_.Exception.Response.GetResponseStream())).ReadToEnd() }
```
- **Pass:** `captcha_failed` / "request disallowed (no captcha_token found)"
- **Fail:** `invalid_credentials` means Supabase checked the password without asking for a CAPTCHA, so CAPTCHA protection is off

**Result 2026-11-30:** first run returned `invalid_credentials` (CAPTCHA was only on the page, not enforced). After enabling CAPTCHA protection with the Turnstile secret in Supabase → Attack Protection, it returned `400 captcha_failed`.

## Dashboard settings (see [DEV_SETUP.md](DEV_SETUP.md) step 20)
Email confirmation on, 12-character minimum with complexity, current password required to change it, 15-minute OTP expiry, TOTP MFA available (max 2 factors), rate limits reviewed.

## Redirect allowlist
Supabase only sends email links back to URLs on its allowlist (Authentication → URL Configuration → Redirect URLs). Development: `http://localhost:3000/**`. This stops a crafted reset link from sending a user's session to another site. Add the production domain at launch; Site URL stays a single address with no wildcards.

## Still to do in Phase 2
- Cross-device email links: **blocked until custom SMTP** (Supabase locks template editing on the built-in sender). Moved to Phase 6. Templates to use then:
  - Confirm signup: `{{ .SiteURL }}/auth/confirm?token_hash={{ .TokenHash }}&type=email&next=/account`
  - Reset password: `{{ .SiteURL }}/auth/confirm?token_hash={{ .TokenHash }}&type=recovery&next=/reset-password`
  - Until then, links work only in the browser that started the signup/reset (PKCE)
- ~~Require MFA for trainer and operator accounts~~ (done 2026-11-30)
- Test: a signup that sends `role: trainer` still becomes `client`
- ~~Forgot password~~ (done 2026-11-30)
