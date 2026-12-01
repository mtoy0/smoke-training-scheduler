-- =====================================================================
-- Migration: booking model (Phase 4, ADR-015, control #10)
--
-- One kind of session: a slot with the trainer. One booking per slot.
-- The booker brings a party (themselves + named guests, max = capacity).
-- Clients cancel up to 12 hours before; later, only the trainer can.
--
-- Clients never insert or update bookings directly. They call:
--   book_session(session, party_size, guest_names)
--   cancel_booking(booking)
--   list_open_slots()
-- These run with elevated rights but check everything themselves and
-- lock the slot row, so two people can't book the same slot at once.
-- =====================================================================

-- ---------- sessions: drop private/group split ------------------------
alter table public.sessions drop constraint sessions_private_capacity;
alter table public.sessions drop column kind;
drop type public.session_kind;

alter table public.sessions alter column title set default 'Training session';
alter table public.sessions alter column capacity set default 4;
alter table public.sessions drop constraint sessions_capacity_check;
alter table public.sessions add constraint sessions_capacity_check check (capacity between 1 and 20);

comment on column public.sessions.capacity is 'Max people in the slot, including the booker (ADR-015).';

-- Trainer insert grant (the old one included the dropped column).
revoke insert on table public.sessions from authenticated;
grant insert (title, starts_at, ends_at, capacity, created_by) on table public.sessions to authenticated;

-- ---------- bookings: party, guests, payment ---------------------------
create type public.payment_status as enum ('unpaid', 'paid_in_person', 'paid_online');

alter table public.bookings
  add column party_size int not null default 1
    constraint bookings_party_size_check check (party_size between 1 and 20),
  add column guest_names text[] not null default '{}'
    constraint bookings_guest_count_check check (coalesce(array_length(guest_names, 1), 0) = party_size - 1),
  add column payment_status public.payment_status not null default 'unpaid';

comment on column public.bookings.guest_names is 'First name + last initial only, no contact info. Cleared after the session (ADR-008).';

-- One active booking per slot (backstop to the row lock in book_session).
drop index public.bookings_one_active_per_client;
create unique index bookings_one_active_per_session
  on public.bookings (session_id)
  where status <> 'cancelled';

-- Trainer can record payment (row access already limited to the trainer).
grant update (payment_status) on table public.bookings to authenticated;

-- ---------- book_session -------------------------------------------------
create or replace function public.book_session(
  p_session_id uuid,
  p_party_size int default 1,
  p_guest_names text[] default '{}'
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_session public.sessions%rowtype;
  v_names text[] := '{}';
  v_name text;
  v_id uuid;
begin
  if v_uid is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;
  if not exists (select 1 from public.profiles where id = v_uid) then
    raise exception 'no_profile' using errcode = '42501';
  end if;

  -- Lock the slot so concurrent bookings for it run one at a time.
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

  -- Guests: exactly party_size - 1 names, trimmed, 1-40 characters each.
  foreach v_name in array coalesce(p_guest_names, '{}') loop
    v_name := btrim(v_name);
    if v_name = '' or char_length(v_name) > 40 then
      raise exception 'bad_guest_name' using errcode = 'P0001';
    end if;
    v_names := v_names || v_name;
  end loop;
  if coalesce(array_length(v_names, 1), 0) <> p_party_size - 1 then
    raise exception 'guest_count_mismatch' using errcode = 'P0001';
  end if;

  if exists (select 1 from public.bookings where session_id = p_session_id and status <> 'cancelled') then
    raise exception 'slot_taken' using errcode = 'P0001';
  end if;

  begin
    insert into public.bookings (session_id, client_id, party_size, guest_names)
    values (p_session_id, v_uid, p_party_size, v_names)
    returning id into v_id;
  exception when unique_violation then
    raise exception 'slot_taken' using errcode = 'P0001';
  end;

  return v_id;
end;
$$;

-- ---------- cancel_booking ----------------------------------------------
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
  -- Same error whether it doesn't exist or isn't yours (no probing).
  if not found or v_booking.client_id <> v_uid then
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

-- ---------- list_open_slots ----------------------------------------------
-- Clients can't see other people's bookings (RLS), so this tells them
-- which future slots are still free without revealing who booked the rest.
create or replace function public.list_open_slots()
returns table (id uuid, title text, starts_at timestamptz, ends_at timestamptz, capacity int)
language sql
stable
security definer
set search_path = ''
as $$
  select s.id, s.title, s.starts_at, s.ends_at, s.capacity
    from public.sessions s
   where (select auth.uid()) is not null
     and s.status = 'scheduled'
     and s.starts_at > now()
     and not exists (
       select 1 from public.bookings b
        where b.session_id = s.id and b.status <> 'cancelled'
     )
   order by s.starts_at;
$$;

revoke all on function public.book_session(uuid, int, text[]) from public, anon;
revoke all on function public.cancel_booking(uuid) from public, anon;
revoke all on function public.list_open_slots() from public, anon;
grant execute on function public.book_session(uuid, int, text[]) to authenticated;
grant execute on function public.cancel_booking(uuid) to authenticated;
grant execute on function public.list_open_slots() to authenticated;
