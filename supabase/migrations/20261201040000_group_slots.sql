-- =====================================================================
-- Migration: group slots (Phase 4, ADR-016)
--
-- Two slot types:
--   private (default) - one booking; the booker may bring friends up to capacity
--   group             - stays open until filled; separate clients book seats,
--                       each party counts toward capacity
--
-- book_session still locks the slot row (FOR UPDATE), so seat counting is
-- safe under simultaneous bookings. Bookings are only created through this
-- function (no INSERT grant), so the lock is the guard; a unique index
-- still stops the same client booking one slot twice.
-- =====================================================================

alter table public.sessions add column is_group boolean not null default false;
comment on column public.sessions.is_group is 'false = private (one booking), true = open group until capacity is filled (ADR-016).';

revoke insert on table public.sessions from authenticated;
grant insert (title, starts_at, ends_at, capacity, is_group, created_by) on table public.sessions to authenticated;

drop index public.bookings_one_active_per_session;
create unique index bookings_one_active_per_client_session
  on public.bookings (session_id, client_id)
  where status <> 'cancelled';

-- ---------- book_session (seat counting) -------------------------------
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
  v_taken int;
  v_count int;
  v_id uuid;
begin
  if v_uid is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;
  if not exists (select 1 from public.profiles where id = v_uid) then
    raise exception 'no_profile' using errcode = '42501';
  end if;

  -- Lock the slot: concurrent bookings for it run one at a time.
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

  select coalesce(sum(party_size), 0), count(*) into v_taken, v_count
    from public.bookings
   where session_id = p_session_id and status <> 'cancelled';

  if not v_session.is_group then
    if v_count > 0 then
      raise exception 'slot_taken' using errcode = 'P0001';
    end if;
  else
    if exists (select 1 from public.bookings
                where session_id = p_session_id and client_id = v_uid and status <> 'cancelled') then
      raise exception 'already_booked' using errcode = 'P0001';
    end if;
    if v_taken >= v_session.capacity then
      raise exception 'slot_taken' using errcode = 'P0001';
    end if;
    if v_taken + p_party_size > v_session.capacity then
      raise exception 'not_enough_spots' using errcode = 'P0001';
    end if;
  end if;

  begin
    insert into public.bookings (session_id, client_id, party_size, guest_names)
    values (p_session_id, v_uid, p_party_size, v_names)
    returning id into v_id;
  exception when unique_violation then
    raise exception 'already_booked' using errcode = 'P0001';
  end;

  return v_id;
end;
$$;

-- ---------- list_open_slots (adds type + spots left) -------------------
drop function public.list_open_slots();

create function public.list_open_slots()
returns table (
  id uuid, title text, starts_at timestamptz, ends_at timestamptz,
  capacity int, is_group boolean, spots_left int, already_in boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select s.id, s.title, s.starts_at, s.ends_at, s.capacity, s.is_group,
         s.capacity - coalesce(t.taken, 0) as spots_left,
         coalesce(t.mine, false) as already_in
    from public.sessions s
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
