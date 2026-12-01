-- =====================================================================
-- Migration: audit log + data retention (Phase 5, ADR-018, controls #11, #19)
--
-- AUDIT LOG
--   * Database triggers record every booking, session and profile change
--     (who, what, when). The app can't skip it: the triggers run on the
--     row itself, whichever path made the change.
--   * Append-only: no API role can insert, edit or delete entries, and a
--     trigger blocks edits/deletes even from the database admin. The only
--     deletes allowed are entries older than 365 days (retention).
--   * No names in entries: it records that names changed, not the names,
--     so clearing names after a session really removes them.
--   * Readable only by the operator with a two-step-verified session.
--
-- RETENTION (ADR-008)
--   * 7 days after a session ends, booker names and guest names on its
--     bookings are cleared. Date, party size, status and payment stay
--     for stats and bookkeeping.
--   * Runs daily at 2:15 AM Central via pg_cron.
-- =====================================================================

-- ---------- operator check (two-step verified) ------------------------
create or replace function private.is_operator()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select private.current_app_role()) = 'operator'
      and (select auth.jwt() ->> 'aal') = 'aal2',
    false
  );
$$;
revoke all on function private.is_operator() from public;
grant execute on function private.is_operator() to authenticated;

-- ---------- audit_log table --------------------------------------------
create table public.audit_log (
  id         bigint generated always as identity primary key,
  at         timestamptz not null default now(),
  actor_id   uuid,            -- null = database admin, signup or scheduled job
  actor_role text,
  action     text not null,
  record_id  uuid,
  details    jsonb not null default '{}'::jsonb
);
create index audit_log_at_idx on public.audit_log (at desc);

comment on table public.audit_log is
  'Append-only record of booking, session and profile changes (control #11). Never contains names or phone numbers.';

alter table public.audit_log enable row level security;
revoke all on table public.audit_log from anon, authenticated;
grant select on table public.audit_log to authenticated;

create policy "Operator (two-step verified) can read the audit log"
  on public.audit_log for select to authenticated
  using ((select private.is_operator()));

-- Block edits and deletes for everyone, including the admin. Only entries
-- older than 365 days may be deleted (retention).
create or replace function private.audit_log_protect()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' and old.at < now() - interval '365 days' then
    return old;
  end if;
  raise exception 'audit_log_is_append_only' using errcode = '42501';
end;
$$;

create trigger audit_log_protect
  before update or delete on public.audit_log
  for each row execute function private.audit_log_protect();

-- ---------- writer ------------------------------------------------------
create or replace function private.audit(p_action text, p_record uuid, p_details jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  insert into public.audit_log (actor_id, actor_role, action, record_id, details)
  values (
    v_uid,
    coalesce((select role::text from public.profiles where id = v_uid), case when v_uid is null then 'system' end),
    p_action,
    p_record,
    coalesce(p_details, '{}'::jsonb)
  );
end;
$$;
revoke all on function private.audit(text, uuid, jsonb) from public;

-- ---------- retention column + relaxed checks -------------------------
alter table public.bookings add column details_purged_at timestamptz;
comment on column public.bookings.details_purged_at is
  'When names were cleared after the session (ADR-008). Name rules no longer apply after this.';

alter table public.bookings drop constraint bookings_guest_count_check;
alter table public.bookings add constraint bookings_guest_count_check
  check (details_purged_at is not null or coalesce(array_length(guest_names, 1), 0) = party_size - 1);

alter table public.bookings drop constraint bookings_has_booker;
alter table public.bookings add constraint bookings_has_booker
  check (client_id is not null or booker_name is not null or details_purged_at is not null);

-- ---------- triggers: bookings -----------------------------------------
create or replace function private.audit_bookings()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  d jsonb := '{}'::jsonb;
  v_action text := 'booking.updated';
begin
  if tg_op = 'INSERT' then
    perform private.audit('booking.created', new.id, jsonb_build_object(
      'session_id', new.session_id,
      'party_size', new.party_size,
      'no_account', new.client_id is null));
    return null;
  end if;

  -- The retention job's own changes are logged once, as a summary.
  if new.details_purged_at is not null and old.details_purged_at is null then
    return null;
  end if;

  if new.status is distinct from old.status then
    d := d || jsonb_build_object('status', jsonb_build_array(old.status, new.status));
    if new.status = 'cancelled' then v_action := 'booking.cancelled'; end if;
  end if;
  if new.payment_status is distinct from old.payment_status then
    d := d || jsonb_build_object('payment_status', jsonb_build_array(old.payment_status, new.payment_status));
  end if;
  if new.party_size is distinct from old.party_size then
    d := d || jsonb_build_object('party_size', jsonb_build_array(old.party_size, new.party_size));
  end if;
  if new.booker_name is distinct from old.booker_name or new.guest_names is distinct from old.guest_names then
    d := d || jsonb_build_object('names_changed', true);
  end if;

  if d <> '{}'::jsonb then
    perform private.audit(v_action, new.id, d || jsonb_build_object('session_id', new.session_id));
  end if;
  return null;
end;
$$;

create trigger audit_bookings
  after insert or update on public.bookings
  for each row execute function private.audit_bookings();

-- ---------- triggers: sessions -----------------------------------------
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
      'starts_at', new.starts_at, 'capacity', new.capacity, 'is_group', new.is_group));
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

  if d <> '{}'::jsonb then
    perform private.audit(
      case when new.status = 'cancelled' and old.status <> 'cancelled' then 'session.cancelled' else 'session.updated' end,
      new.id, d);
  end if;
  return null;
end;
$$;

create trigger audit_sessions
  after insert or update on public.sessions
  for each row execute function private.audit_sessions();

-- ---------- triggers: profiles -----------------------------------------
create or replace function private.audit_profiles()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    perform private.audit('profile.created', new.id, jsonb_build_object('role', new.role));
  elsif new.role is distinct from old.role then
    perform private.audit('profile.role_changed', new.id, jsonb_build_object('role', jsonb_build_array(old.role, new.role)));
  elsif new.full_name is distinct from old.full_name or new.phone is distinct from old.phone then
    perform private.audit('profile.updated', new.id, jsonb_build_object(
      'name_changed', new.full_name is distinct from old.full_name,
      'phone_changed', new.phone is distinct from old.phone));
  end if;
  return null;
end;
$$;

create trigger audit_profiles
  after insert or update on public.profiles
  for each row execute function private.audit_profiles();

-- ---------- retention job ----------------------------------------------
create or replace function private.purge_booking_details()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_bookings int;
  v_audit int;
begin
  update public.bookings b
     set booker_name = null, guest_names = '{}', details_purged_at = now()
    from public.sessions s
   where s.id = b.session_id
     and s.ends_at < now() - interval '7 days'
     and b.details_purged_at is null;
  get diagnostics v_bookings = row_count;

  delete from public.audit_log where at < now() - interval '365 days';
  get diagnostics v_audit = row_count;

  if v_bookings > 0 or v_audit > 0 then
    perform private.audit('retention.purged', null, jsonb_build_object(
      'bookings_cleared', v_bookings, 'audit_entries_deleted', v_audit));
  end if;
  return v_bookings;
end;
$$;
revoke all on function private.purge_booking_details() from public;

-- Schedule daily at 08:15 UTC (2:15 AM Central, 1:15 AM in summer).
-- Skipped where pg_cron isn't available (local test databases).
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron with schema pg_catalog;
    perform cron.schedule('purge-booking-details', '15 8 * * *', 'select private.purge_booking_details()');
  end if;
end;
$$;
