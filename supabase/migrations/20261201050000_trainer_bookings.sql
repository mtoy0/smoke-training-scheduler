-- =====================================================================
-- Migration: trainer-made bookings + editing names (Phase 4, ADR-017)
--
-- People often text the trainer to book. He can now:
--   * add a booking for someone with no account (name only)
--   * edit the booker name, party size and guest names on any booking
-- Both go through functions that require a two-step-verified trainer
-- session and reuse the same seat counting under a row lock.
--
-- Also fixes cancel_booking: with client_id now nullable, the ownership
-- check must use IS DISTINCT FROM (NULL <> uid is NULL, not true).
-- =====================================================================

alter table public.bookings alter column client_id drop not null;
alter table public.bookings
  add column booker_name text
    constraint bookings_booker_name_check check (booker_name is null or char_length(booker_name) between 1 and 60),
  add constraint bookings_has_booker check (client_id is not null or booker_name is not null);

comment on column public.bookings.booker_name is
  'Name entered by the trainer (booking made for someone without an account, or a display-name correction). Cleared after the session (ADR-008).';

-- ---------- shared helpers (not exposed through the API) ----------------
create or replace function private.clean_guest_names(p_names text[], p_party_size int)
returns text[]
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_out text[] := '{}';
  v_name text;
begin
  foreach v_name in array coalesce(p_names, '{}') loop
    v_name := btrim(v_name);
    if v_name = '' or char_length(v_name) > 40 then
      raise exception 'bad_guest_name' using errcode = 'P0001';
    end if;
    v_out := v_out || v_name;
  end loop;
  if coalesce(array_length(v_out, 1), 0) <> p_party_size - 1 then
    raise exception 'guest_count_mismatch' using errcode = 'P0001';
  end if;
  return v_out;
end;
$$;

-- Seats already taken in a slot, optionally ignoring one booking (for edits).
create or replace function private.seats_taken(p_session_id uuid, p_exclude uuid default null, out taken int, out n int)
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(sum(party_size), 0)::int, count(*)::int
    from public.bookings
   where session_id = p_session_id
     and status <> 'cancelled'
     and (p_exclude is null or id <> p_exclude);
$$;

revoke all on function private.clean_guest_names(text[], int) from public;
revoke all on function private.seats_taken(uuid, uuid) from public;

-- ---------- trainer_book -----------------------------------------------
create or replace function public.trainer_book(
  p_session_id uuid,
  p_booker_name text,
  p_party_size int default 1,
  p_guest_names text[] default '{}'
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_session public.sessions%rowtype;
  v_name text := btrim(coalesce(p_booker_name, ''));
  v_names text[];
  v_taken int;
  v_n int;
  v_id uuid;
begin
  if not (select private.is_trainer()) then
    raise exception 'not_trainer' using errcode = '42501';
  end if;
  if v_name = '' or char_length(v_name) > 60 then
    raise exception 'bad_booker_name' using errcode = 'P0001';
  end if;

  select * into v_session from public.sessions where id = p_session_id for update;
  if not found or v_session.status <> 'scheduled' then
    raise exception 'slot_unavailable' using errcode = 'P0001';
  end if;
  if v_session.starts_at <= now() then
    raise exception 'slot_in_past' using errcode = 'P0001';
  end if;
  if p_party_size is null or p_party_size < 1 or p_party_size > v_session.capacity then
    raise exception 'party_too_large' using errcode = 'P0001';
  end if;
  v_names := private.clean_guest_names(p_guest_names, p_party_size);

  select taken, n into v_taken, v_n from private.seats_taken(p_session_id);
  if not v_session.is_group and v_n > 0 then
    raise exception 'slot_taken' using errcode = 'P0001';
  end if;
  if v_session.is_group and v_taken + p_party_size > v_session.capacity then
    raise exception 'not_enough_spots' using errcode = 'P0001';
  end if;

  insert into public.bookings (session_id, client_id, booker_name, party_size, guest_names)
  values (p_session_id, null, v_name, p_party_size, v_names)
  returning id into v_id;
  return v_id;
end;
$$;

-- ---------- trainer_edit_booking ----------------------------------------
-- p_booker_name: '' clears an override on a client's booking (their
-- profile name shows again); required for bookings without an account.
create or replace function public.trainer_edit_booking(
  p_booking_id uuid,
  p_booker_name text,
  p_party_size int,
  p_guest_names text[]
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_booking public.bookings%rowtype;
  v_session public.sessions%rowtype;
  v_name text := nullif(btrim(coalesce(p_booker_name, '')), '');
  v_names text[];
  v_taken int;
  v_n int;
begin
  if not (select private.is_trainer()) then
    raise exception 'not_trainer' using errcode = '42501';
  end if;

  select * into v_booking from public.bookings where id = p_booking_id;
  if not found or v_booking.status = 'cancelled' then
    raise exception 'booking_not_found' using errcode = 'P0001';
  end if;
  -- Lock the slot so seat counts stay consistent with concurrent bookings.
  select * into v_session from public.sessions where id = v_booking.session_id for update;

  if v_name is not null and char_length(v_name) > 60 then
    raise exception 'bad_booker_name' using errcode = 'P0001';
  end if;
  if v_name is null and v_booking.client_id is null then
    raise exception 'bad_booker_name' using errcode = 'P0001';
  end if;
  if p_party_size is null or p_party_size < 1 or p_party_size > v_session.capacity then
    raise exception 'party_too_large' using errcode = 'P0001';
  end if;
  v_names := private.clean_guest_names(p_guest_names, p_party_size);

  if v_session.is_group then
    select taken, n into v_taken, v_n from private.seats_taken(v_session.id, p_booking_id);
    if v_taken + p_party_size > v_session.capacity then
      raise exception 'not_enough_spots' using errcode = 'P0001';
    end if;
  end if;

  update public.bookings
     set booker_name = v_name, party_size = p_party_size, guest_names = v_names
   where id = p_booking_id;
end;
$$;

-- ---------- cancel_booking: NULL-safe ownership check ------------------
create or replace function public.cancel_booking(p_booking_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_booking public.bookings%rowtype;
  v_starts timestamptz;
begin
  if v_uid is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;

  select * into v_booking from public.bookings where id = p_booking_id for update;
  if not found or v_booking.client_id is distinct from v_uid then
    raise exception 'booking_not_found' using errcode = 'P0001';
  end if;
  if v_booking.status <> 'booked' then
    raise exception 'not_cancellable' using errcode = 'P0001';
  end if;

  select starts_at into v_starts from public.sessions where id = v_booking.session_id;
  if v_starts - now() < interval '12 hours' then
    raise exception 'too_late_to_cancel' using errcode = 'P0001';
  end if;

  update public.bookings
     set status = 'cancelled', cancelled_at = now()
   where id = p_booking_id;
end;
$$;

revoke all on function public.trainer_book(uuid, text, int, text[]) from public, anon;
revoke all on function public.trainer_edit_booking(uuid, text, int, text[]) from public, anon;
revoke all on function public.cancel_booking(uuid) from public, anon;
grant execute on function public.trainer_book(uuid, text, int, text[]) to authenticated;
grant execute on function public.trainer_edit_booking(uuid, text, int, text[]) to authenticated;
grant execute on function public.cancel_booking(uuid) to authenticated;
