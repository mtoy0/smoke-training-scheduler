-- =====================================================================
-- Migration: access rules (Phase 3, control #8)
--
-- Two layers for every table, both required:
--   1. GRANT  - which API role may attempt which action (and on which columns)
--   2. POLICY - which rows that role may touch (Row Level Security)
--
-- Roles:
--   client   - own profile, own bookings, the published schedule
--   trainer  - runs the business: all clients, sessions, bookings.
--              Only with a two-step-verified session (aal2, ADR-013).
--   operator - security role (ADR-005): own profile only, no client data
--   anon     - nothing
--
-- Not here on purpose:
--   * No INSERT on bookings for anyone. Booking goes through a locked
--     function in Phase 4 that enforces seat limits (control #10).
--   * No DELETE anywhere. Sessions and bookings are cancelled, not deleted.
--   * No UPDATE on profiles.role. Roles change only via admin SQL.
-- =====================================================================

-- Helpers live in a schema the Data API does not expose.
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

-- Role of the signed-in user. SECURITY DEFINER so it can read profiles
-- without recursing into the profiles RLS policies.
create or replace function private.current_app_role()
returns public.app_role
language sql
stable
security definer
set search_path = ''
as $$
  select role from public.profiles where id = (select auth.uid());
$$;

-- True only for a trainer whose session passed two-step login (aal2).
-- A stolen trainer password alone (aal1) gets client-level access.
create or replace function private.is_trainer()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select private.current_app_role()) = 'trainer'
      and (select auth.jwt() ->> 'aal') = 'aal2',
    false
  );
$$;

revoke all on function private.current_app_role() from public;
revoke all on function private.is_trainer() from public;
grant execute on function private.current_app_role() to authenticated;
grant execute on function private.is_trainer() to authenticated;

-- ---------- profiles -------------------------------------------------
-- (select-own policy and grant already exist from the Phase 2 migration)

create policy "Trainer can read all profiles"
  on public.profiles for select to authenticated
  using ((select private.is_trainer()));

-- Users may edit their own name and phone. Column-level grant: role and
-- id are not in the list, so they can't be changed through the API.
grant update (full_name, phone) on table public.profiles to authenticated;

create policy "Users can update their own profile"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- ---------- sessions -------------------------------------------------
grant select on table public.sessions to authenticated;
grant insert (title, kind, starts_at, ends_at, capacity, created_by)
  on table public.sessions to authenticated;
grant update (title, kind, starts_at, ends_at, capacity, status)
  on table public.sessions to authenticated;

create policy "Signed-in users can see scheduled sessions"
  on public.sessions for select to authenticated
  using (status = 'scheduled' or (select private.is_trainer()));

create policy "Trainer can create sessions"
  on public.sessions for insert to authenticated
  with check ((select private.is_trainer()) and created_by = (select auth.uid()));

create policy "Trainer can update sessions"
  on public.sessions for update to authenticated
  using ((select private.is_trainer()))
  with check ((select private.is_trainer()));

-- ---------- bookings -------------------------------------------------
grant select on table public.bookings to authenticated;
grant update (status, cancelled_at) on table public.bookings to authenticated;

create policy "Clients see their own bookings; trainer sees all"
  on public.bookings for select to authenticated
  using (client_id = (select auth.uid()) or (select private.is_trainer()));

-- Check-in / no-show / cancel by the trainer. Clients cancel their own
-- bookings through the Phase 4 booking function, not a direct update.
create policy "Trainer can update bookings"
  on public.bookings for update to authenticated
  using ((select private.is_trainer()))
  with check ((select private.is_trainer()));
