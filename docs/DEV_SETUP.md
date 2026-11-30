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

## Step 2 — GitHub two-factor authentication ⬜
At github.com/settings/security, 2FA is turned on with an authenticator app.
- **Why:** the GitHub account controls the code. With 2FA, a phished or reused password isn't enough to log in.
- **Control #1** (MFA on all admin/dev accounts) · ASVS V2 · NIST CSF PR.AA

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

---

## Problems and fixes
| Problem | Cause | Fix |
|---|---|---|
| `ssh-keygen` failed: `Saving key ... failed: No such file or directory` | `C:\Users\toyma\.ssh` didn't exist yet, and ssh-keygen doesn't create it | Created it first with `New-Item -ItemType Directory -Force "$env:USERPROFILE\.ssh"`, then re-ran ssh-keygen |
| `git config --global --list` showed `user.email=PASTE_NOREPLY_EMAIL_HERE` | The placeholder was pasted without being replaced | Re-ran `git config --global user.email` with the real noreply address from github.com/settings/emails. Lesson: always verify config with `--list` |

## Recovery
- **Laptop lost or stolen:** delete the signing key at github.com/settings/keys. Old commits stay valid, and no new commits can be signed as me. Then generate a new key on the new machine (step 3b) and upload it (step 4).
- **Forgot the passphrase:** nothing's lost. Generate a new key and upload it, then delete the old one from GitHub.
- **New machine:** repeat steps 1, 3, 3b and 4, then `gh repo clone mtoy0/smoke-training-scheduler`.
