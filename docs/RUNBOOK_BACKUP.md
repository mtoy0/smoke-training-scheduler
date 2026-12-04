# Runbook: Backups and Restore

Control #15 · ADR-020. The Supabase free tier has no backups or point-in-time restore, so the app makes its own.

## How it works
| Step | Where | What |
|---|---|---|
| 1. Dump | GitHub Actions, Sundays 08:45 UTC (2:45 AM CST) + on demand | `scripts/backup/dump.sh` copies the data in `profiles`, `sessions`, `bookings`, `audit_log` as the read-only `backup_reader` role |
| 2. Restore test | Same run, throwaway Postgres container | `scripts/backup/restore-check.sh` rebuilds the schema from `supabase/migrations`, loads the dump, and checks every table's row count matches. The run **fails** if not |
| 3. Encrypt | Same run | `age` encrypts to the operator's **public** key. The plaintext dump is shredded |
| 4. Keep | GitHub artifact | `smoke-backup-YYYY-MM-DD`, kept **35 days** (5 weekly copies) |

**What's backed up:** app data only. The schema is already versioned in `supabase/migrations`. **Not backed up:** `auth.users` (logins, password hashes). If the whole Supabase project were lost, clients would sign up again with the same email; their old bookings stay in the backup.

**Why it's safe to keep on GitHub:** only the public key is in GitHub. The private key never leaves the operator, so GitHub (or anyone, once the repo is public) can't read a backup. Logs print only PASS/FAIL, never data or row counts.

**Least privilege:** `backup_reader` can SELECT five tables (`profiles`, `locations`, `sessions`, `bookings`, `audit_log`) and nothing else: no writes, no `auth` schema, no `private` functions, no booking. Its password lives only in Supabase and in one GitHub Actions secret.

## One-time setup
1. **Postgres version:** in the Supabase SQL Editor, run `select version();` and note the major number (e.g. 17).
2. **Backup password:** generate a long random password in the password manager, then in the SQL Editor:
   `alter role backup_reader with login password '<generated>';`
3. **Connection string:** Supabase → **Connect** → **Session pooler**. Replace the user with `backup_reader.<project-ref>` and the password with the generated one. Add `?sslmode=require`.
4. **Key pair:** on the laptop, `winget install FiloSottile.age`, then `age-keygen -o $HOME\smoke-backup-key.txt` (outside the repo). Save the whole file in the password manager. The line starting `age1...` is the **public** key.
5. **GitHub** (repo → Settings → Secrets and variables → Actions):
   - Secret `BACKUP_DB_URL` = the connection string from step 3
   - Variable `BACKUP_AGE_RECIPIENT` = the `age1...` public key
   - Variable `PG_MAJOR` = the number from step 1
6. **First run:** Actions → *Weekly encrypted backup* → **Run workflow**. It must finish green with five `PASS` lines (four before gym locations were added, 2026-12-04).
7. **Decrypt drill:** download the artifact, unzip it, then
   `age -d -i $HOME\smoke-backup-key.txt -o test.dump smoke-backup-YYYY-MM-DD.dump.age`
   It should produce `test.dump` without errors. Delete `test.dump` afterward (it holds client names).

## Restore (real incident)
1. **Stop the bleeding first:** if a bad change caused the loss, fix or roll it back before restoring.
2. **Pick the backup** from before the incident (Actions → run → Artifacts). Decrypt as in step 7.
3. **Rehearse** into a second (free) Supabase project if time allows: push the migrations there, then do step 4 against it.
4. **Restore into Supabase** as `postgres` (Session pooler connection). Empty only the four tables being restored, in one statement: `truncate public.bookings, public.sessions, public.locations, public.profiles;` (never `audit_log`, which can't be truncated by design). Then:
   ```
   pg_restore --data-only --no-owner --table=profiles --table=locations --table=sessions --table=bookings -f restore.sql backup.dump
   ```
   Then, with `PGOPTIONS='-c session_replication_role=replica'` set, run `restore.sql` with `psql`. Replica mode skips triggers and foreign-key checks during the load, so restored rows aren't re-audited or rejected for missing `auth.users`.
5. **Verify:** row counts, a few known bookings, run `rls_tests.sql`, `booking_tests.sql`, `audit_tests.sql`.
6. **Record it:** incident notes (what, when, which backup, data lost between backup and incident).

**Recovery point:** up to 7 days of changes can be lost (weekly backups). **Retention:** encrypted backups can hold client and guest names up to ~6 weeks (7-day name clean-up + 35-day artifact life); see ADR-008/020.

## Verified
- 2026-12-01, locally on Postgres 16: dump as `backup_reader` → restore test (4/4 tables match, audit-log ID counter carried over) → `age` round trip byte-identical, no readable names in the encrypted file. Both restore methods (`--disable-triggers` and `session_replication_role=replica`) restored identical counts.
- Negative tests: `backup_reader` refused for insert, update, delete, create table, `auth.users`, `private` functions and `book_session`. Restore test correctly **failed** on a wrong row count and on a truncated dump.
- 2026-12-04, locally on Postgres 16 after adding `locations` (ADR-026): dump as `backup_reader` → restore test **5/5 PASS**; a restored slot still points at its gym.
- **Live, 2026-12-01:** GitHub Actions run #2 green (dump, 4/4 restore PASS, encrypt, 35-day artifact). Decrypt drill on the laptop: artifact unzipped, `age -d` with the offline key produced a file starting `PGDMP` (valid pg_dump); decrypted copy deleted.

## Rotating the backup password
Do it in one PowerShell session so the password never has to be retyped or re-copied, and **don't screenshot the SQL Editor until it's cleared**:
1. Generate 40 random letters+digits into `$p` and put `alter role backup_reader with login password '$p';` on the clipboard. Run it in the SQL Editor, then clear the editor immediately.
2. Put `postgresql://backup_reader.<ref>:$p@<pooler-host>:5432/postgres?sslmode=require` on the clipboard → update the GitHub secret `BACKUP_DB_URL`.
3. Put `$p` alone on the clipboard → update the password manager entry.
4. `$p=$null; Set-Clipboard -Value ' '; Clear-Host`.
5. Run the workflow by hand to confirm.
Rule: commands from documentation go into PowerShell; only what PowerShell copies goes into Supabase, GitHub or the password manager (copying a command replaces the clipboard).
