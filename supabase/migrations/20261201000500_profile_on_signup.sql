-- =====================================================================
-- Migration: auto-create a profile on signup (Phase 2 — auth)
--
-- When a user signs up, Supabase inserts a row into auth.users. This
-- trigger creates the matching public.profiles row.
--
-- Security:
--   * role is ALWAYS 'client'. It is never read from
--     raw_user_meta_data, which the user controls at signup (control #7).
--     Promoting someone to trainer/operator is a manual, audited admin
--     action, not something a signup request can do.
--   * full_name is the only value taken from signup metadata. It is
--     trimmed and cut to 100 chars so it satisfies the table check.
--   * security definer + empty search_path: the function runs with the
--     owner's rights but can't be hijacked by objects in other schemas.
--   * execute is revoked from the API roles so it can't be called as an
--     RPC endpoint; only the trigger uses it.
-- =====================================================================

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, role)
  values (
    new.id,
    left(
      coalesce(nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''), 'New client'),
      100
    ),
    'client'
  );
  return new;
end;
$$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
