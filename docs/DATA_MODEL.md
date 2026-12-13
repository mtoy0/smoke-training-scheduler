# Data Model

The database schema for v1, why each piece exists, and what is deliberately **not** stored. The source of truth is the SQL in [`supabase/migrations/`](../supabase/migrations/); this page explains it.

## Tables

```
auth.users (Supabase Auth: email, password hash, MFA)
    │ 1:1
    ▼
profiles ──< bookings >── sessions
 (client,      (a seat)    (private or
  trainer,                  group slot)
  operator)
```

### `profiles`
One row per signed-up user, linked 1:1 to `auth.users`.

| Column | Type | Why |
|---|---|---|
| `id` | uuid, FK → `auth.users` | Same ID as the login account. Deleting the account deletes the profile (`on delete cascade`) |
| `full_name` | text, 1–100 chars | So the trainer knows who's booked |
| `phone` | text, optional, format-checked | For future text reminders; optional because it's sensitive contact info |
| `role` | `client` / `trainer` / `operator` | Drives authorization. **Server-side only**; never taken from user-editable signup metadata (control #7) |
| `created_at` | timestamptz | Record keeping |

### `sessions`
A slot on the trainer's calendar.

| Column | Type | Why |
|---|---|---|
| `title` | text, 1–100 chars | e.g. "MMA Fundamentals" |
| `kind` | `private` / `group` | The two session types the trainer runs |
| `starts_at`, `ends_at` | timestamptz | Stored in UTC, displayed in Central time. A check ensures `ends_at > starts_at` |
| `capacity` | 1–50 | Seat limit. A check forces **private = 1 seat** |
| `status` | `scheduled` / `cancelled` | Sessions are cancelled, not deleted, so booking history stays consistent |
| `created_by` | FK → `profiles` | Who created it (accountability) |

### `bookings`
A client's seat in a session.

| Column | Type | Why |
|---|---|---|
| `session_id` | FK → `sessions` | `on delete restrict`: a session with bookings can't be deleted by accident |
| `client_id` | FK → `profiles`, nullable | Whose seat it is; null when the trainer booked for someone without an account (ADR-017) |
| `booker_name` | text, 1–60 chars | Name for no-account bookings, or the trainer's name override on a client booking. A check requires `client_id` or `booker_name` |
| `status` | `booked` / `cancelled` / `attended` / `no_show` | Covers check-in and no-shows |
| `cancelled_at` | timestamptz | Must be set **if and only if** status is `cancelled` (check constraint) |

A **partial unique index** allows only one active (non-cancelled) booking per client per session, so double-booking is blocked by the database itself, not just the UI.

## Security built into the schema

- **Deny by default.** Row Level Security is enabled on all three tables with **no policies yet**, so nothing can be read or written through the API until Phase 3 adds explicit policies (control #8).
- **No API grants yet.** The Data API doesn't auto-expose new tables, and the migration also revokes table access from the `anon` and `authenticated` roles. Two independent layers must both allow access.
- **Constraints as input validation.** Length limits, phone format, time order and seat rules are enforced in the database, so bad data is rejected even if the UI is bypassed (supports control #9).
- **Roles server-side** (control #7): see `profiles.role`.

## Verifying the lock-down
Run in the Supabase SQL Editor (both are read-only):
```sql
-- 1. RLS must be on for every table
select tablename, rowsecurity as rls_enabled
from pg_tables where schemaname = 'public';

-- 2. The public API roles must have no grants until Phase 3
select grantee, table_name, privilege_type
from information_schema.role_table_grants
where table_schema = 'public' and grantee in ('anon', 'authenticated');
```
**Result on 2026-11-30:** query 1 returned `true` for `bookings`, `profiles`, `sessions`; query 2 returned **0 rows**.

## Booking (Phase 4, ADR-015)
- **Sessions** are slots the trainer posts. `capacity` = max people (default 4, 1–20). `is_group`: **false** = private, one booking (the booker brings friends up to capacity); **true** = group, open until the seats are filled by separate bookings (ADR-016).
- **Bookings** add `party_size`, `guest_names` (first name + last initial, exactly `party_size - 1` names, 1–40 chars each) and `payment_status` (unpaid / paid_in_person / paid_online).
- **Seat counting** happens under a row lock inside `book_session` (private: at most one active booking; group: total party sizes ≤ capacity). A unique index stops the same client booking a slot twice.
- **Clients use functions, not direct writes:**
  - `book_session(slot, party_size, guest_names)`: checks sign-in, slot open and in the future, party fits, guest names valid, slot not taken
  - `cancel_booking(booking)`: own booking only, at least 12 hours before start; the same error for "not yours" and "doesn't exist"
  - `list_open_slots()`: future, scheduled slots that still have room, with `is_group`, `spots_left` and `already_in`, without revealing who booked
- The trainer (2-step verified) can cancel anytime and set `payment_status`.
- **Trainer bookings (ADR-017):** `trainer_book(slot, name, party_size, guest_names)` books for someone who texted (no account); `trainer_edit_booking(booking, name, party_size, guest_names)` fixes names or party size on any booking, with the same seat rules. Both require trainer + `aal2`.
- **Proof:** `supabase/tests/booking_tests.sql`, expect 45/45 PASS.

## Audit log and retention (Phase 5, ADR-018)
- **`audit_log`**: `at`, `actor_id` (null = admin/signup/scheduled job), `actor_role`, `action` (e.g. `booking.cancelled`, `profile.role_changed`, `retention.purged`), `record_id`, `details` (what changed, old → new). Written only by triggers; never contains names or phone numbers.
- **Append-only:** no insert/update/delete for API roles; a trigger blocks edits and deletes for everyone, except deleting entries older than 365 days.
- **Who can read it:** operator with a two-step-verified (`aal2`) session only.
- **`bookings.details_purged_at`**: set when the daily job clears `booker_name` and `guest_names`, 7 days after the session ends. Name rules (guest count, booker required) apply only before this.
- **Append-only also covers `TRUNCATE`** (statement-level trigger, migration `20261201065000`).
- **Proof:** `supabase/tests/audit_tests.sql`, expect 26/26 PASS.

## Rate limits (Phase 6, ADR-021)
- Trigger `enforce_booking_limits` on `bookings` (insert, status change): per client 5 new bookings/hour, 8 upcoming active, 5 cancellations/24 h. 2-step-verified trainer and trainer-made (no-account) bookings exempt.
- **Proof:** `supabase/tests/rate_limit_tests.sql`, expect 13/13 PASS.

## Business settings: Cash App link (ADR-025)
- **`business_settings`**: one row (`id` is always `true`). `cashapp_tag` (nullable; `$` + 1–20 letters/digits with at least one letter), `updated_at`.
- **Read:** any signed-in user (clients need it for the "Pay with Cash App" button). Logged out: nothing.
- **Change:** `cashapp_tag` only, by the trainer with a 2-step-verified (`aal2`) session. No insert or delete for any API role.
- **Audited:** every change writes `settings.cashapp_changed` with old and new `$Cashtag` (the business's public handle, not client data).
- Not in the weekly backup (re-enter it after a restore).
- **Proof:** `supabase/tests/settings_tests.sql`, expect 24/24 PASS.
- **Venmo and Apple Pay (ADR-027):** `venmo_username` (nullable; stored without `@`; 5–30 letters, numbers, `-`, `_`) and `applecash_phone` (nullable; 10-digit US number, digits only). Same read/change rules as `cashapp_tag`. Audited as `settings.venmo_changed` and `settings.applecash_changed` (old → new). **Proof:** `supabase/tests/payment_options_tests.sql`, expect 28/28 PASS.

## Gym locations (ADR-026)
- **`locations`**: `id`, `name` (1–60 chars, trimmed, unique ignoring capitals), `address` (optional, up to 200 chars, for a directions link), `active`, `created_at`.
- **`sessions.location_id`** → `locations`, `on delete restrict`. Nullable only for slots posted before gyms existed; the app requires a gym for new slots.
- **Read:** any signed-in user (clients need gym names to pick a slot; inactive gyms stay readable so booking history still shows them). Logged out: nothing.
- **Change:** add, rename, set address, deactivate, by the trainer with a 2-step-verified (`aal2`) session only. No delete for any API role.
- **Rule:** a new slot, or a slot moved to another gym, must use an **active** gym (trigger, `location_inactive`). Slots already at a gym that's later deactivated keep it.
- **`list_open_slots()`** now also returns `location_id`, `location_name`, `location_address`.
- **Audited:** `location.created`, `location.updated` (old → new name, address, active) and `session.updated` with `location_id` old → new.
- **Proof:** `supabase/tests/location_tests.sql`, expect 33/33 PASS.

## Backups (Phase 6, ADR-020)
- Role **`backup_reader`**: SELECT on `profiles`, `locations`, `sessions`, `bookings`, `audit_log` through read-all RLS policies scoped to that role. Nothing else. Password set manually, never in Git.
- Weekly encrypted data-only dump with an automatic restore test; see [RUNBOOK_BACKUP.md](RUNBOOK_BACKUP.md).

## Who can do what (Phase 3, ADR-014)
| | Profiles | Sessions | Bookings |
|---|---|---|---|
| **Client** | Read own; edit own name/phone (never role) | See scheduled | See own only |
| **Trainer, 2-step verified** | See all | Create, edit, cancel | See all; check in / no-show / cancel |
| **Trainer, password only** | Own only | Like a client | Own only |
| **Operator** | Own only | Like a client | Own only |
| **Logged out** | Nothing | Nothing | Nothing |

**Proof:** run `supabase/tests/rls_tests.sql` in the SQL Editor (choose **Run without RLS** at the prompt; the warnings refer to the test's own temp results table, and every change is rolled back). Expect 25 rows, all PASS. Result 2026-11-30: **25/25 PASS**.

## Not stored (data minimization, control #5)

| Data | Why not |
|---|---|
| Health, injuries, medical notes | Sensitive and not needed to book a session. Big breach impact for no business value |
| Payment card or bank details | Stripe holds payments (ADR-007); the app never touches card data |
| Home address, date of birth | Not needed to schedule training |
| Email (in `profiles`) | Already in `auth.users`; not duplicated |

## Later phases
- **Phase 2:** profile auto-created on signup, with role forced to `client`
- ~~**Phase 3:** RLS policies and API grants; cross-account access test~~ (done 2026-11-30)
- **Phase 4:** atomic, row-locked booking function enforcing `capacity` (control #10)
- **Phase 5:** audit log table (control #11)
- **Later:** session packs, reminders, retention cleanup of past bookings (ADR-008)
