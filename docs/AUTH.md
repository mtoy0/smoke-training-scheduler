# Authentication

How sign-up, login and sessions work, and the security decision behind each piece.

## Flow
1. **Sign up** (`/login` → "Create an account"): name, email, password (12+ chars) and a Cloudflare Turnstile CAPTCHA. Supabase checks the CAPTCHA token server-side with the Turnstile **secret** key, which lives only in the Supabase dashboard.
2. **Database trigger** (`handle_new_user`) creates a `profiles` row with `role = 'client'`. The role is never taken from the request (control #7).
3. **Confirm email:** the user clicks the link in their email. It lands on `/auth/confirm`, which verifies the token and logs them in.
4. **Sign in:** email + password + CAPTCHA. A wrong email and a wrong password show the same message ("Invalid email or password") so the form doesn't reveal which emails have accounts.
5. **Session:** stored in cookies by `@supabase/ssr` so server-rendered pages know who's logged in. `src/proxy.ts` refreshes it on every request.
6. **Sign out:** a Server Action ends the session and returns to `/login`.

## Layers of protection on `/account`
| Layer | Where | What it does |
|---|---|---|
| Proxy | `src/proxy.ts` | Redirects logged-out visitors to `/login`. Verifies the session token's signature (`getClaims`) |
| Page | `src/app/account/page.tsx` | Re-checks the user with Supabase Auth (`getUser`) before rendering |
| Database | RLS policy "Users can read their own profile" | Even with a valid login, a user can only read **their own** profile row |

The proxy is only a first gate. Next.js docs warn that matcher changes can silently remove proxy coverage, so pages, Server Actions and the database each check access themselves (defense in depth).

## Other protections in the code
- **Open-redirect protection:** `?next=` is only followed if it's a path on this site (`src/lib/safe-redirect.ts`). `https://evil.com` and `//evil.com` fall back to `/account`.
- **Single-use CAPTCHA tokens:** the widget resets after every attempt.
- **Keys:** the browser only ever gets the publishable key and the Turnstile site key. No secret is in the app code or `.env.local`.

## Dashboard settings (see [DEV_SETUP.md](DEV_SETUP.md) step 20)
Email confirmation on, 12-character minimum with complexity, current password required to change it, 15-minute OTP expiry, TOTP MFA available (max 2 factors), rate limits reviewed.

## Still to do in Phase 2
- Confirmation email template: link to `/auth/confirm?token_hash=...` so it works when opened on a different device than the one used to sign up
- Require MFA for trainer and operator accounts
- Test: a signup that sends `role: trainer` still becomes `client`
