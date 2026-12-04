-- =====================================================================
-- Migration: gym locations (ADR-026)
--
-- The trainer works out of more than one MMA gym. He keeps a list of
-- gyms and picks one for every slot he posts; clients see where each
-- slot is (and can filter by gym) before booking.
--
-- Design:
--   * locations: the trainer's gym list. Name (unique, case-insensitive)
--     and an optional address for a maps link. Gyms are deactivated, not
--     deleted, so past slots and bookings keep showing where they were.
--   * sessions.location_id: which gym a slot is at. Nullable only so
--     slots posted before this migration stay valid; the app requires a
--     gym for every new slot.
--   * A new or moved slot must point at an ACTIVE gym (checked in the
--     database, so it holds even if the app is bypassed). A slot already
--     at a gym that is later deactivated keeps it.
--
-- Access (same pattern as business_settings, ADR-025):
--   * Read: any signed-in user. Gym names and addresses are the
--     business's public info, and clients need them to pick a slot.
--     Logged out: nothing.
--   * Add / rename / deactivate: trainer with a two-step-verified (aal2)
--     session only. No DELETE for any API role.
--   * Every gym change and every slot move is written to the audit log.
--   * backup_reader can read it, so weekly backups include it.
-- =====================================================================

-- ---------- locations ----------------------------------------------------
create table public.locations (
  id          uuid primary key default gen_random_uuid(),
  name        text not null
              check (char_length(name) between 1 and 60 and name = btrim(name)),
  address     text
              check (address is null or (char_length(address) between 1 and 200 and address = btrim(address))),
  active      boolean not null default true,
  created_at  timestamptz not null default now()
);

-- "Elite MMA" and "elite mma " can't both exist.
create unique index locations_name_unique on public.locations (lower(name));

comment on table public.locations is
  'Gyms the trainer works at (ADR-026). Deactivate instead of deleting so past slots keep their gym.';

alter table public.locations enable row level security;
revoke all on table public.locations from anon, authenticated;

grant select (id, name, address, active, created_at) on table public.locations to authenticated;
grant insert (name, address) on table public.locations to authenticated;
grant update (name, address, active) on table public.locations to authenticated;

create policy "Signed-in users can read gym locations"
  on public.locations for select to authenticated
  using (true);

create policy "Trainer (two-step verified) can add gym locations"
  on public.locations for insert to authenticated
  with check ((select private.is_trainer()));

create policy "Trainer (two-step verified) can change gym locations"
  on public.locations for update to authenticated
  using ((select private.is_trainer()))
  with check ((select private.is_trainer()));

-- Weekly backups (ADR-020): read-only, this role only.
grant select on table public.locations to backup_reader;
create policy "Backup reader can read all locations"
  on public.locations for select to backup_reader using (true);

-- ---------- sessions.location_id ----------------------------------------
alter table public.sessions
  add column location_id uuid references public.locations (id) on delete restrict;
create index sessions_location_id_idx on public.sessions (location_id);

comment on column public.sessions.location_id is
  'Gym the slot is at (ADR-026). Null only for slots posted before locations existed.';

-- Column grants add to the existing ones from earlier migrations.
grant insert (location_id) on table public.sessions to authenticated;
grant update (location_id) on table public.sessions to authenticated;

-- A new slot, or a slot moved to another gym, must use an active gym.
create or replace function private.check_session_location()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.location_id is not null
     and (tg_op = 'INSERT' or new.location_id is distinct from old.location_id)
     and not exists (select 1 from public.locations where id = new.location_id and active) then
    raise exception 'location_inactive' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
revoke all on function private.check_session_location() from public;

create trigger check_session_location
  before insert or update of location_id on public.sessions
  for each row execute function private.check_session_location();

-- ---------- audit: sessions (adds location) -------------------------------
create or replace function private.audit_sessions()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  d jsonb := '{}'::jsonb;
begin
  if tg_op = 'INSERT' then
    perform private.audit('session.created', new.id, jsonb_build_object(
      'starts_at', new.starts_at, 'capacity', new.capacity, 'is_group', new.is_group,
      'location_id', new.location_id));
    return null;
  end if;

  if new.status is distinct from old.status then
    d := d || jsonb_build_object('status', jsonb_build_array(old.status, new.status));
  end if;
  if new.starts_at is distinct from old.starts_at or new.ends_at is distinct from old.ends_at then
    d := d || jsonb_build_object('time', jsonb_build_array(old.starts_at, new.starts_at));
  end if;
  if new.capacity is distinct from old.capacity then
    d := d || jsonb_build_object('capacity', jsonb_build_array(old.capacity, new.capacity));
  end if;
  if new.is_group is distinct from old.is_group then
    d := d || jsonb_build_object('is_group', jsonb_build_array(old.is_group, new.is_group));
  end if;
  if new.location_id is distinct from old.location_id then
    d := d || jsonb_build_object('location_id', jsonb_build_array(old.location_id, new.location_id));
  end if;

  if d <> '{}'::jsonb then
    perform private.audit(
      case when new.status = 'cancelled' and old.status <> 'cancelled' then 'session.cancelled' else 'session.updated' end,
      new.id, d);
  end if;
  return null;
end;
$$;

-- ---------- audit: locations ---------------------------------------------
-- Gym names and addresses are business info, not client data, so the
-- old and new values are recorded.
create or replace function private.audit_locations()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  d jsonb := '{}'::jsonb;
begin
  if tg_op = 'INSERT' then
    perform private.audit('location.created', new.id, jsonb_build_object(
      'name', new.name, 'address', new.address));
    return null;
  end if;

  if new.name is distinct from old.name then
    d := d || jsonb_build_object('name', jsonb_build_array(old.name, new.name));
  end if;
  if new.address is distinct from old.address then
    d := d || jsonb_build_object('address', jsonb_build_array(old.address, new.address));
  end if;
  if new.active is distinct from old.active then
    d := d || jsonb_build_object('active', jsonb_build_array(old.active, new.active));
  end if;

  if d <> '{}'::jsonb then
    perform private.audit('location.updated', new.id, d);
  end if;
  return null;
end;
$$;
revoke all on function private.audit_locations() from public;

create trigger audit_locations
  after insert or update on public.locations
  for each row execute function private.audit_locations();

-- ---------- list_open_slots (adds the gym) -------------------------------
drop function public.list_open_slots();

create function public.list_open_slots()
returns table (
  id uuid, title text, starts_at timestamptz, ends_at timestamptz,
  capacity int, is_group boolean, spots_left int, already_in boolean,
  location_id uuid, location_name text, location_address text
)
language sql
stable
security definer
set search_path = ''
as $$
  select s.id, s.title, s.starts_at, s.ends_at, s.capacity, s.is_group,
         s.capacity - coalesce(t.taken, 0) as spots_left,
         coalesce(t.mine, false) as already_in,
         s.location_id, l.name, l.address
    from public.sessions s
    left join public.locations l on l.id = s.location_id
    left join lateral (
      select sum(b.party_size)::int as taken,
             count(*)::int as n,
             bool_or(b.client_id = (select auth.uid())) as mine
        from public.bookings b
       where b.session_id = s.id and b.status <> 'cancelled'
    ) t on true
   where (select auth.uid()) is not null
     and s.status = 'scheduled'
     and s.starts_at > now()
     and (
       (not s.is_group and coalesce(t.n, 0) = 0)
       or (s.is_group and s.capacity - coalesce(t.taken, 0) > 0)
     )
   order by s.starts_at;
$$;

revoke all on function public.list_open_slots() from public, anon;
grant execute on function public.list_open_slots() to authenticated;
