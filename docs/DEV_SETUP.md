# Developer Environment Setup

How the development machine and GitHub repo were set up, why each step exists, and how it maps to the security controls in [SECURITY.md](../SECURITY.md). Written so the setup can be repeated on a new machine and explained in an interview.

**Machine:** ThinkPad T16 Gen 4, Windows 11, PowerShell 5.1
**Repo:** `github.com/mtoy0/smoke-training-scheduler` (private until launch)
**Local folder:** `C:\dev\smoke-training-scheduler` (outside OneDrive, since cloud sync and Git can corrupt each other's files)

Status: ✅ done · ⬜ not yet

---

## Overview

| Step | What | Why | Control |
|---|---|---|---|
| 1 | Install Git, GitHub CLI, gitleaks | Version control, repo management from the terminal, secret scanning | #2 |
| 2 | GitHub 2FA | A stolen password alone can't take over the account or the code | #1 |
| 3 | Git identity + private email | Commits show who made them without exposing a personal email | Privacy |
| 3b | SSH commit signing | Proves commits really came from this machine (Verified badge) | #2 |
| 4 | `gh` login + upload signing key | Lets GitHub verify the signatures | #2 |
| 5 | Project folder + docs | Planning docs become the first commit | — |
| 6 | gitleaks scan + first commit | Check for secrets *before* anything leaves the laptop | #2 |
| 7 | Create private repo + push | Code is off the laptop and versioned | — |
| 8 | Dependabot alerts + security fixes | Automatic warnings and PRs for vulnerable dependencies | #3 |
| 9 | Verify on GitHub | Confirm the push, Verified badge and settings | — |
| 10 | Install Node.js LTS, set execution policy | Runtime for Next.js; let npm run while still blocking unsigned downloaded scripts | — |
| 11 | Supabase account via GitHub login | Database + auth provider; inherits GitHub 2FA | #1 |
| 12 | Supabase project | The app's Postgres database, auth and API | #8 |
| 13 | Supabase MFA | A second factor on the account that controls the database | #1 |
| 14 | Netlify account via GitHub login | Hosting; inherits GitHub 2FA | #1 |
| 15 | Scaffold Next.js app | The app itself: TypeScript, ESLint, Tailwind, App Router | #3 |
| 16 | Supabase CLI, link, push first migration | Schema as versioned code (ADR-010) | #5, #8 |
| 17 | Supabase client libraries | App ↔ database and login sessions | — |
| 18 | `.env.local` from `.env.example` | Keys kept out of Git | #2 |
| 19 | Profile-on-signup trigger | Every signup becomes `client`; role can't be chosen | #7 |
| 20 | Supabase Auth settings | Email confirmation, 12-char passwords, short OTP expiry | #6 |
| 21 | Turnstile CAPTCHA | Blocks bots and credential stuffing | #6, #13 |
| 22 | Login code + read-own-profile rule | Sign up, confirm, sign in, sign out | #6, #7, #8 |

---

## Step 1 — Install tools ✅
```powershell
winget install --id Git.Git -e
winget install --id GitHub.cli -e
winget install --id Gitleaks.Gitleaks -e
```
- **Git:** tracks every change to the code, so any version can be restored.
- **GitHub CLI (`gh`):** creates repos and changes settings from the terminal, so setup is scripted and repeatable rather than done by clicking through the site.
- **gitleaks:** scans files and Git history for API keys, passwords and tokens.
- `winget` is Windows' built-in package manager; `-e` means exact ID match, so a look-alike package can't be installed by mistake.
- PowerShell must be reopened after installing so it picks up the new commands.

## Step 2 — GitHub two-factor authentication ✅
At github.com/settings/security, 2FA is turned on with an authenticator app.
- **Why:** the GitHub account controls the code. With 2FA, a phished or reused password isn't enough to log in.
- **Control #1** (MFA on all admin/dev accounts) · ASVS V2 · NIST CSF PR.AA
- **Result:** Settings → Password and authentication shows the authenticator app **Configured** as the preferred 2FA method. SMS is not used, because GitHub marks it less secure (SIM swapping, interception). Recovery codes are kept in a password manager.
- **Note:** `gh api user --jq .two_factor_authentication` prints nothing, because the CLI token doesn't have the `user` scope. Check in the browser instead of granting extra scope.

## Step 3 — Git identity and email privacy ✅
At github.com/settings/emails:
- ✅ Keep my email addresses private
- ✅ Block command line pushes that expose my email

```powershell
git config --global user.name "Mason Toy"
git config --global user.email "<id>+mtoy0@users.noreply.github.com"
git config --global init.defaultBranch main
```
- **What it does:** every commit permanently records an author name and email. It's a label showing who made each change.
- **Why noreply:** once the repo is public, anyone can run `git log` and read those emails. Bots scrape GitHub for them (spam, phishing, OSINT). The noreply address still links commits to the GitHub account and contribution graph, but hides the real email.
- **Block command line pushes:** a safety net. If a different machine is ever set up with the real email, GitHub rejects the push instead of publishing it.
- **`init.defaultBranch main`:** matches GitHub's default, so local and remote branch names agree.
- **Limitation:** the name and email are just text. Anyone can set `user.name "Mason Toy"` on their own computer. That's why step 3b exists.

## Step 3b — SSH commit signing ✅

**A. Enable the Windows SSH agent (Administrator PowerShell)** ✅
```powershell
Get-Service ssh-agent | Set-Service -StartupType Automatic
Start-Service ssh-agent
```
The ssh-agent holds the unlocked key in memory, so the passphrase is typed once rather than on every commit. It is disabled by default on Windows, and enabling it needs admin rights.

**B. Generate the signing key** ✅
```powershell
New-Item -ItemType Directory -Force "$env:USERPROFILE\.ssh"
ssh-keygen -t ed25519 -C "mtoy0 commit signing" -f "$env:USERPROFILE\.ssh\id_ed25519_signing"
```
- **ed25519:** a modern elliptic-curve key type. It's small, fast and the current recommended default.
- **Separate signing key:** this key is used only for signing commits, not for logging in. If it's compromised, only commit signing is affected.
- **Passphrase:** encrypts the private key on disk. A stolen key file is useless without it. It's stored in a password manager, not in notes or the repo.
- **Files created:**
  - `id_ed25519_signing`: the **private** key. It never leaves this laptop and is never backed up, emailed or committed.
  - `id_ed25519_signing.pub`: the **public** key. It's safe to share and gets uploaded to GitHub.

**C. Load the key and turn on signing** ✅
```powershell
ssh-add "$env:USERPROFILE\.ssh\id_ed25519_signing"
git config --global gpg.format ssh
git config --global user.signingkey "$env:USERPROFILE\.ssh\id_ed25519_signing.pub"
git config --global commit.gpgsign true
git config --global gpg.ssh.program "C:/Windows/System32/OpenSSH/ssh-keygen.exe"
```
- `gpg.format ssh`: sign with SSH keys instead of GPG, which is simpler to manage.
- `commit.gpgsign true`: every commit is signed automatically.
- `gpg.ssh.program`: points Git at Windows' own OpenSSH so it can use the Windows ssh-agent. Git for Windows ships its own ssh-keygen, which can't see that agent and would ask for the passphrase on every commit.

**D. Verify** ✅
```powershell
git config --global --list
```
Expected: `user.name`, noreply `user.email`, `gpg.format=ssh`, `user.signingkey=...`, `commit.gpgsign=true`, `init.defaultbranch=main`.

**Why signing matters:** it proves each commit came from the holder of this key, not just someone who typed the same name. This is software supply chain integrity: commits show a green **Verified** badge on GitHub.

## Step 4 — GitHub CLI login and upload the signing key ✅
```powershell
gh auth login
gh auth refresh -h github.com -s admin:ssh_signing_key
gh ssh-key add "$env:USERPROFILE\.ssh\id_ed25519_signing.pub" --type signing --title "ThinkPad signing key"
```
- `gh auth login`: GitHub.com → HTTPS → Yes → Login with a web browser. It authenticates through the browser, so the password and 2FA happen on github.com, not in the terminal.
- `auth refresh -s admin:ssh_signing_key`: adds only the extra permission needed to upload a signing key (least privilege).
- Only the **public** key is uploaded.

## Step 5 — Project folder ✅
```powershell
New-Item -ItemType Directory -Force C:\dev\smoke-training-scheduler
Expand-Archive "$env:USERPROFILE\Downloads\smoke-training-docs.zip" -DestinationPath C:\dev\smoke-training-scheduler
cd C:\dev\smoke-training-scheduler
dir -Force
```
Expected files: `README.md`, `SECURITY.md`, `.gitignore`, `docs\`.

`.gitignore` keeps these out of Git:
- `node_modules/` and `.next/`: build output, which is regenerated.
- `.env*` (except `.env.example`): where API keys will live. This is the main defense against committing secrets.
- `docs/RESUME_NOTES.md`: private notes.

## Step 6 — Secret scan and first commit ✅
```powershell
git init
gitleaks dir . -v
git add .
git status
git commit -m "Planning docs: ADRs 001-008, threat model, security controls"
```
- **gitleaks before commit:** once a secret is in Git history it's effectively public after a push, even if deleted later. The only real fix then is rotating the key. Scanning first is cheaper.
- **`git status` check:** confirm `docs/RESUME_NOTES.md` is **not** listed, which proves `.gitignore` works.
- **Result:** gitleaks scanned ~22 KB, no leaks found. 7 files committed as root commit `f0dc2fa`. Author is the noreply address.
- **Verify the signature locally:** `git cat-file commit HEAD` shows a `gpgsig -----BEGIN SSH SIGNATURE-----` block, which proves the commit was signed.
- **LF/CRLF warnings on `git add`:** harmless. Windows and Linux use different line endings, and Git converts them automatically.

## Step 7 — Create the private repo and push ✅
```powershell
gh repo create smoke-training-scheduler --private --source . --push
```
Private until the app is solid and the docs are cleaned up, so unfinished work and mistakes aren't public.

**Result:** created `github.com/mtoy0/smoke-training-scheduler`, added the `origin` remote, pushed `main` (10 objects), and set `main` to track `origin/main`.

## Step 8 — Dependabot ✅
```powershell
gh api -X PUT repos/mtoy0/smoke-training-scheduler/vulnerability-alerts
gh api -X PUT repos/mtoy0/smoke-training-scheduler/automated-security-fixes
```
- **Alerts:** GitHub flags dependencies with known CVEs.
- **Security fixes:** Dependabot opens pull requests that upgrade vulnerable packages.
- **Malware alerts** (turned on in Settings → Advanced Security): warns if a dependency is a known malicious package, such as a typosquatted npm package.
- **Result:** Settings → Advanced Security shows Dependency graph **On** and Dependabot alerts **On**.
- **Control #3** · OWASP Top 10: Vulnerable and Outdated Components · NIST CSF ID.RA

**Known gap:** GitHub secret scanning and push protection are free on **public** repos only. On a private personal repo they need a paid add-on. While private, local gitleaks scans cover control #2; push protection gets turned on the day the repo goes public.

## Step 9 — Verify ✅
```powershell
gh repo view --web
```
Check that the commit has a green **Verified** badge and that Settings → Advanced Security shows Dependabot on.

Verify the signature from the terminal:
```powershell
gh api repos/mtoy0/smoke-training-scheduler/commits/main --jq .commit.verification
```
**Result:** `"verified": true`, `"reason": "valid"`. GitHub confirmed commit `f0dc2fa` was signed by the uploaded ThinkPad signing key.

## Step 10 — Node.js ✅
```powershell
winget install --id OpenJS.NodeJS.LTS -e
```
Reopen PowerShell, then:
```powershell
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
node --version
npm --version
```
- **Node.js:** the runtime Next.js runs on. **LTS** (long-term support) gets security patches for the longest, so it's the right choice for a production client app. Installed Node v26.13.1, npm 11.20.0.
- **npm:** Node's package manager. It installs Next.js, the Supabase client and other libraries.
- **Execution policy:** Windows blocks PowerShell scripts by default, and `npm` runs as `npm.ps1`. `RemoteSigned` lets local scripts run but still blocks unsigned scripts downloaded from the internet. `-Scope CurrentUser` limits the change to this account and needs no admin rights. `Unrestricted` and `Bypass` were deliberately not used, since they turn the protection off.

## Step 11 — Supabase account ✅
- Signed up with **Continue with GitHub**, so the Supabase login is protected by GitHub's 2FA: one hardened identity and no extra password.
- Organization: **The Smoke Training**, Free plan. Optional "help improve Supabase" survey questions skipped (data minimization).

## Step 12 — Supabase project ✅
- **Project name:** `smoke-training-scheduler`
- **GitHub integration:** skipped. It would give Supabase's GitHub app access to the repo; schema changes will be managed from the terminal instead (least privilege).
- **Database password:** generated by Supabase and stored only in the password manager. It's the `postgres` superuser password, which bypasses Row Level Security, so it never goes in chats, notes, screenshots or the repo.
- **Region:** _(fill in)_. Closest US region to Oklahoma, for lower latency.
- **Data API:** enabled. The app uses Supabase's client library, which goes through this API. The API is public by design, so Row Level Security policies are the real access control (control #8).
- **Data API settings (Integrations → Data API → Settings), verified:**
  - **Automatically expose new tables: Off.** Supabase recommends this too. New tables stay hidden from the API until access is granted explicitly in a migration, so the API is an allowlist rather than open by default.
  - **Exposed schemas:** 2 of 2 (Supabase defaults). No tables or functions exposed yet.
  - **Max rows: 1000.** Caps each response, which limits damage from an accidental or malicious bulk read.
- **Defense in depth:** a table must be explicitly granted to the API *and* have RLS policies allowing the row. Either layer alone blocks access.

## Step 13 — Supabase MFA ✅ (through GitHub SSO)
- The Supabase account signs in with GitHub, so the second factor is GitHub's authenticator-app 2FA (step 2). Supabase's own MFA option is for email/password accounts and doesn't appear for GitHub logins.
- **Trade-off:** GitHub is now the single key to both the code and the database account. Mitigations: GitHub 2FA with an authenticator app, no SMS, recovery codes stored in a password manager.

## Step 14 — Netlify account ✅
- Signed up with **Sign up with GitHub**, so the Netlify login is also protected by GitHub 2FA (SSO).
- Team: `mtoy0's team`, **Free** plan. Netlify's free tier allows commercial use (ADR-004).
- No repository connected yet. When deploying, grant Netlify access to **only** `smoke-training-scheduler`, not all repos (least privilege).

## Step 15 — Scaffold the Next.js app ✅
`create-next-app` refuses to run in a folder with existing files such as `README.md`, so the docs were moved aside and restored afterward:
```powershell
New-Item -ItemType Directory -Force C:\dev\_hold
Move-Item README.md, SECURITY.md, .gitignore C:\dev\_hold
npx create-next-app@latest . --typescript --eslint --tailwind --app --src-dir --import-alias "@/*" --use-npm
Move-Item C:\dev\_hold\README.md, C:\dev\_hold\SECURITY.md . -Force
Add-Content .gitignore "`n# project`n.env*`n!.env.example`ndocs/RESUME_NOTES.md"
Remove-Item C:\dev\_hold -Recurse
npx next telemetry disable
npm run dev
```
- **Options:** TypeScript (type checking catches bugs early), ESLint (code-quality and security lint rules), Tailwind (styling), App Router, `src/` folder, `@/*` import alias, npm.
- **Result:** Next.js 16.4.6 (Turbopack); 358 packages installed; **`npm audit`: found 0 vulnerabilities** (first evidence for control #3). App served at `http://localhost:3000` (`GET / 200`).
- **`.gitignore`:** Next.js generated its own (ignores `node_modules/`, `.next/`, etc.); the project rules were appended: `.env*`, `!.env.example`, `docs/RESUME_NOTES.md`.
- **Telemetry disabled:** Next.js collects anonymous usage data by default. `npx next telemetry disable` turns it off (data minimization, applied to the tooling too).
- **Dev server exposure:** `npm run dev` also listens on the local network (`Network: http://192.168.56.1:3000`). That's acceptable on a trusted home network with fake seed data; avoid running it on public Wi-Fi.
- **Known warning:** `eslint@9.39.5` is deprecated, but it's pinned by `eslint-config-next`. Dependabot will flag the upgrade when Next.js ships one.
- **Commit:** `gitleaks git --staged -v` reported **no leaks found** on the staged files (~252 KB). Committed and pushed as `fd0758f` (19 files), signed.
- **`AGENTS.md`:** added by `create-next-app`. It holds instructions for AI coding tools working in the repo. Kept.
- **Skipped:** the "new major version of npm" notice. Upgrading the package manager mid-setup adds risk for no benefit right now.

## Step 16 — Supabase CLI and first migration ✅
```powershell
npm install supabase --save-dev
npx supabase init
npx supabase telemetry disable
npx supabase login
npx supabase link --project-ref <project-ref>
npx supabase db push --remote --dry-run
npx supabase db push --remote
```
- **Installed as a project dev dependency** (not globally), so the CLI version is pinned in `package-lock.json` and is the same on any machine. `npm audit`: 0 vulnerabilities.
- **`supabase init`** created `supabase/config.jsonc` and `supabase/.gitignore`, which already ignores `.temp`, `.branches` and local env/key files.
- **Telemetry disabled**, same reasoning as Next.js.
- **`supabase login`** uses a browser approval plus a one-time verification code and stores a personal access token on this machine. That token has full access to the Supabase account, so it's treated like a password: revoke it at Account → Access Tokens if the laptop is lost.
- **`supabase link`** connects this folder to the remote project using the project ref (the ID in the dashboard URL, not a secret). This CLI version linked using the login token and didn't ask for the database password.
- **`--remote`:** this CLI version targets a *local* Docker database by default. `--remote` makes `db push` target the linked cloud project.
- **`--dry-run` first** lists exactly which migrations will run before anything changes. Then `db push` applies them.
- **Migration:** `supabase/migrations/20261130224500_initial_schema.sql`. Explained in [DATA_MODEL.md](DATA_MODEL.md).
- **Result:** dry run listed exactly the one expected migration; `db push --remote` applied it. Table Editor shows `bookings`, `profiles`, `sessions`.
- **Verified in the SQL Editor** (read-only queries):
  - `select tablename, rowsecurity from pg_tables where schemaname = 'public';` → **RLS true** on all three tables
  - `select grantee, table_name, privilege_type from information_schema.role_table_grants where table_schema = 'public' and grantee in ('anon','authenticated');` → **0 rows**: the public API roles have no table access

## Step 17 — Supabase client libraries ✅
```powershell
npm install @supabase/supabase-js @supabase/ssr
```
`supabase-js` talks to the database and Auth; `@supabase/ssr` stores the login session in secure cookies so server-rendered pages know who's logged in. `npm audit`: 0 vulnerabilities.

## Step 18 — Environment variables ✅
```powershell
Copy-Item .env.example .env.local
notepad .env.local
git check-ignore .env.local
```
- `.env.example` (committed) documents which settings the app needs, with placeholder values only.
- `.env.local` (git-ignored, confirmed with `git check-ignore`) holds the real project URL and the **publishable** key from Project Settings → API Keys.
- The publishable key is designed to be public: it ships to every browser, and RLS decides what it can do. The **secret** key and the database password never go in this file, because anything prefixed `NEXT_PUBLIC_` is bundled into browser code.
- Format is `NAME=value`: no spaces, colons or quotes.

## Step 19 — Profile-on-signup migration ✅
```powershell
npx supabase db push --remote --dry-run
npx supabase db push --remote
```
- `supabase/migrations/20261201000500_profile_on_signup.sql` adds a trigger on `auth.users` that creates a `profiles` row for each new signup.
- **Role is hard-coded to `client`** and never read from signup metadata, which the user controls (control #7). Only `full_name` is taken from metadata, trimmed and capped at 100 characters.
- The function is `security definer` with an empty `search_path` (it can't be hijacked through other schemas), and `execute` is revoked from the API roles so it can't be called as an RPC endpoint.
- **Verified:** `select tgname, tgenabled from pg_trigger where tgname = 'on_auth_user_created';` → 1 row, `tgenabled = O` (enabled).

## Step 20 — Supabase Auth settings 🟨
Dashboard → Authentication.

**Sign In / Providers**
- Allow new users to sign up: **On** (clients self-register)
- Manual linking: **Off**. Anonymous sign-ins: **Off** (every account has a verified email)
- Confirm email: **On**, so nobody can register with someone else's address

**Email provider**
| Setting | Value | Why |
|---|---|---|
| Require current password when updating | **On** | A stolen, logged-in phone can't be used to change the password and lock out the owner |
| Prevent use of leaked passwords | Off | **Known gap:** Pro plan only. NIST 800-63B recommends checking new passwords against breach lists; revisit if the plan is upgraded |
| Minimum password length | **12** | Length is the biggest factor in password strength (NIST 800-63B) |
| Password requirements | Lowercase, uppercase, digits and symbols | Strictest option offered |
| Magic links and email OTP | On | Easier phone login for clients |
| Email OTP expiration | **900 s** (was 3600) | A stolen link or code is useful for 15 minutes instead of an hour |
| Email OTP length | 8 digits | Default |

**Multi-Factor**
- TOTP (authenticator app): **Enabled**. Phone/SMS: **Disabled** (weaker; Pro-only anyway)
- Max MFA factors per user: lowered to **2** (phone + one backup), so a hijacked session can't quietly enroll many attacker factors
- Requiring MFA for trainer/operator is enforced in app code (Phase 2)

**URL Configuration**
- Site URL: `http://localhost:3000` for development; change to the production domain at launch

**Rate Limits (reviewed, defaults kept)**
| Limit | Default | Note |
|---|---|---|
| Emails sent | **2 / hour** | Supabase's built-in email service is for testing only. **Launch blocker:** set up custom SMTP (e.g. Resend) on the trainer's domain with SPF/DKIM before real clients sign up, or confirmation emails will be throttled |
| Token refreshes | 150 / 5 min per IP | OK |
| Token / magic link verifications | 30 / 5 min per IP | Slows OTP brute force |
| Sign-ups and sign-ins | 30 / 5 min per IP | Slows credential stuffing (control #13) |

## Step 21 — CAPTCHA (Cloudflare Turnstile) ✅
- Cloudflare account created with 2FA. Turnstile widget `Smoke Training`, hostname `localhost` (add the production domain at launch), mode Managed, no pre-clearance.
- **Site key** (public) → `.env.local` as `NEXT_PUBLIC_TURNSTILE_SITE_KEY`.
- **Secret key** → only Supabase: Authentication → Attack Protection → CAPTCHA → Turnstile. Never in `.env.local`, the repo or chat.
- With CAPTCHA on, sign-ups and logins only succeed from the app's own form, which sends a CAPTCHA token.

## Step 22 — Login code ✅
Written and verified before handing over: `tsc` clean, `eslint` clean, `next build` passes (fonts stubbed in the sandbox only). Details in [AUTH.md](AUTH.md).
- `src/lib/supabase/client.ts` / `server.ts`: browser and server Supabase clients (publishable key only)
- `src/proxy.ts`: session refresh + redirect logged-out users away from `/account` (Next.js 16 renamed `middleware` to `proxy`)
- `src/app/login/`: sign-in / sign-up form with Turnstile
- `src/app/auth/confirm/route.ts`: email confirmation link handler
- `src/app/account/`: protected page + sign-out Server Action
- `supabase/migrations/20261201010000_profiles_read_own.sql`: first access rule (read own profile only)

---

## Problems and fixes
| Problem | Cause | Fix |
|---|---|---|
| `ssh-keygen` failed: `Saving key ... failed: No such file or directory` | `C:\Users\toyma\.ssh` didn't exist yet, and ssh-keygen doesn't create it | Created it first with `New-Item -ItemType Directory -Force "$env:USERPROFILE\.ssh"`, then re-ran ssh-keygen |
| `gitleaks dir . -v` reported **4 leaks** after scaffolding | All 4 were in `.next/`, the Next.js dev build cache: auto-generated, local-only encryption and preview-mode keys. `.next/` is in `.gitignore`, so they're never committed | Triaged as false positives for the repo. Switched to scanning only what Git will commit: `gitleaks git --staged -v` after `git add`. Lesson: scan the commit, not the whole working folder, and triage each finding before dismissing it |
| `npx supabase db push --dry-run` failed: `connect ECONNREFUSED 127.0.0.1:54322`, "Make sure Docker is running" | This CLI version defaults to a local Docker database, and there's no local stack (Docker isn't used in this project) | Added `--remote` to target the linked cloud project |
| `.env.local` edited with `NAME: value` and a missing `=` | Typo while editing in Notepad | Fixed to `NAME=value` format before saving |
| `next build`: `Route "/login": ... runtime data ... outside of <Suspense>` | Cache Components (on by default in Next.js 16) won't prerender a page that reads `searchParams` at the top level | Moved the `searchParams` read into a component inside `<Suspense>`. Caught by building before handing the code over |
| `git config --global --list` showed `user.email=PASTE_NOREPLY_EMAIL_HERE` | The placeholder was pasted without being replaced | Re-ran `git config --global user.email` with the real noreply address from github.com/settings/emails. Lesson: always verify config with `--list` |

## Recovery
- **Laptop lost or stolen:** delete the signing key at github.com/settings/keys. Old commits stay valid, and no new commits can be signed as me. Then generate a new key on the new machine (step 3b) and upload it (step 4).
- **Forgot the passphrase:** nothing's lost. Generate a new key and upload it, then delete the old one from GitHub.
- **New machine:** repeat steps 1, 3, 3b and 4, then `gh repo clone mtoy0/smoke-training-scheduler`.
