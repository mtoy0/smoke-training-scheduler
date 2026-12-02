-- =====================================================================
-- Migration: booking rate limits (Phase 6, ADR-021, control #13)
--
-- Enforced by triggers on public.bookings, so every path that creates or
-- cancels a client booking is covered (book_session, cancel_booking, or
-- anything added later). Per signed-in client:
--   * at most 5 new bookings per rolling hour        -> 'rate_limited'
--   * at most 8 upcoming active bookings at once     -> 'too_many_upcoming'
--   * at most 5 cancellations per rolling 24 hours   -> 'rate_limited'
-- The 2-step-verified trainer is exempt (he books for people who text).
-- Bookings with no account (client_id null) are trainer-made: exempt.
--
-- Concurrency: the client's profile row is locked first, so two parallel
-- requests from the same client are counted one after the other.
-- Backups restore with triggers disabled, so restores aren't limited.
-- =====================================================================

create or replace function private.enforce_booking_limits()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_recent int;
  v_upcoming int;
  v_cancels int;
begin
  -- Trainer-made bookings, trainer actions and admin/system changes skip.
  if new.client_id is null
     or (select private.is_trainer())
     or (select auth.uid()) is null then
    return new;
  end if;

  -- Serialize this client's booking changes.
  perform 1 from public.profiles where id = new.client_id for update;

  if tg_op = 'INSERT' then
    select count(*) into v_recent
      from public.bookings
     where client_id = new.client_id
       and created_at > now() - interval '1 hour';
    if v_recent >= 5 then
      raise exception 'rate_limited' using errcode = 'P0001';
    end if;

    select count(*) into v_upcoming
      from public.bookings b
      join public.sessions s on s.id = b.session_id
     where b.client_id = new.client_id
       and b.status = 'booked'
       and s.starts_at > now();
    if v_upcoming >= 8 then
      raise exception 'too_many_upcoming' using errcode = 'P0001';
    end if;

  elsif tg_op = 'UPDATE'
        and new.status = 'cancelled'
        and old.status is distinct from 'cancelled' then
    select count(*) into v_cancels
      from public.bookings
     where client_id = new.client_id
       and status = 'cancelled'
       and cancelled_at > now() - interval '24 hours';
    if v_cancels >= 5 then
      raise exception 'rate_limited' using errcode = 'P0001';
    end if;
  end if;

  return new;
end;
$$;
revoke all on function private.enforce_booking_limits() from public;

create trigger enforce_booking_limits
  before insert or update of status on public.bookings
  for each row execute function private.enforce_booking_limits();
