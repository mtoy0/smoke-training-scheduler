-- =====================================================================
-- Migration: let a signed-in user read their own profile (Phase 2)
--
-- First access rule in the app. Two layers, both required:
--   1. GRANT: the "authenticated" API role may SELECT from profiles
--      (anon still gets nothing).
--   2. RLS POLICY: of those rows, a user only sees the one whose id
--      matches their own login (auth.uid()).
--
-- Deliberately NOT granted: insert, update, delete. Profiles are created
-- by the signup trigger, and users can't change their own role (control #7).
-- Name/phone editing gets its own narrow rule later.
-- =====================================================================

grant select on table public.profiles to authenticated;

create policy "Users can read their own profile"
  on public.profiles
  for select
  to authenticated
  using (id = (select auth.uid()));
