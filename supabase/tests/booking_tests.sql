-- =====================================================================
-- Booking tests (Phase 4, ADR-015, control #10)
--
-- Run in the Supabase SQL Editor (choose "Run without RLS": the warning
-- is about this script's temp results table). Creates throwaway users and
-- slots, books/cancels as each user, then ROLLS EVERYTHING BACK.
-- Expect every row to say PASS.
-- =====================================================================

create temp table if not exists booking_results (n int, result text, test text, detail text);
truncate booking_results;

do $$
declare
  res    text[] := '{}';
  a      uuid := gen_random_uuid();   -- client A
  b      uuid := gen_random_uuid();   -- client B
  t      uuid := gen_random_uuid();   -- trainer
  s_open uuid;                        -- free slot, 2 days out
  s_soon uuid;                        -- free slot, 6 hours out
  s_past uuid;                        -- slot in the past
  s_can  uuid;                        -- cancelled slot
  bk     uuid;
  bk_soon uuid;
  n      int;
  ok     boolean;
  err    text;
begin
  begin
    ---------------------------------------------------------------- setup
    insert into auth.users (id, email, raw_user_meta_data) values
      (a, 'bk-a@test.invalid', '{"full_name":"Client A"}'),
      (b, 'bk-b@test.invalid', '{"full_name":"Client B"}'),
      (t, 'bk-t@test.invalid', '{"full_name":"Trainer T"}');
    update public.profiles set role = 'trainer' where id = t;

    insert into public.sessions (starts_at, ends_at, capacity, created_by)
      values (now() + interval '2 day', now() + interval '2 day 1 hour', 4, t) returning id into s_open;
    insert into public.sessions (starts_at, ends_at, capacity, created_by)
      values (now() + interval '6 hour', now() + interval '7 hour', 4, t) returning id into s_soon;
    insert into public.sessions (starts_at, ends_at, capacity, created_by)
      values (now() - interval '1 day', now() - interval '23 hour', 4, t) returning id into s_past;
    insert into public.sessions (starts_at, ends_at, capacity, status, created_by)
      values (now() + interval '3 day', now() + interval '3 day 1 hour', 4, 'cancelled', t) returning id into s_can;

    ---------------------------------------------------- as CLIENT A
    perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    select count(*) into n from public.list_open_slots() where id in (s_open, s_soon, s_past, s_can);
    res := res || format('%s|Open slots list shows only future, scheduled, unbooked slots|saw %s of 2', n = 2, n);

    ok := false; err := 'no error';
    begin perform public.book_session(s_open, 5, array['G1 A.','G2 B.','G3 C.','G4 D.']);
    exception when others then ok := sqlerrm = 'party_too_large'; err := sqlerrm; end;
    res := res || format('%s|Party bigger than the slot is rejected|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.book_session(s_open, 3, array['Jordan R.']);
    exception when others then ok := sqlerrm = 'guest_count_mismatch'; err := sqlerrm; end;
    res := res || format('%s|Guest names must match party size|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.book_session(s_open, 2, array['   ']);
    exception when others then ok := sqlerrm = 'bad_guest_name'; err := sqlerrm; end;
    res := res || format('%s|Blank guest name is rejected|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.book_session(s_open, 2, array[repeat('x', 41)]);
    exception when others then ok := sqlerrm = 'bad_guest_name'; err := sqlerrm; end;
    res := res || format('%s|Guest name over 40 characters is rejected|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.book_session(s_open, 0, '{}');
    exception when others then ok := sqlerrm = 'party_too_large'; err := sqlerrm; end;
    res := res || format('%s|Party size 0 is rejected|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.book_session(s_past, 1, '{}');
    exception when others then ok := sqlerrm = 'slot_in_past'; err := sqlerrm; end;
    res := res || format('%s|Past slot cannot be booked|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.book_session(s_can, 1, '{}');
    exception when others then ok := sqlerrm = 'slot_unavailable'; err := sqlerrm; end;
    res := res || format('%s|Cancelled slot cannot be booked|%s', ok, err);

    ok := true; err := 'booked';
    begin bk := public.book_session(s_open, 3, array['  Jordan R. ', 'Sam K.']);
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Client A books a slot for 3 (self + 2 guests)|%s', ok, err);

    select count(*) into n from public.bookings where id = bk and party_size = 3 and guest_names = array['Jordan R.', 'Sam K.'];
    res := res || format('%s|Booking saved with party size and trimmed guest names|matched %s', n = 1, n);

    select count(*) into n from public.list_open_slots() where id = s_open;
    res := res || format('%s|Booked slot disappears from the open list|saw %s', n = 0, n);

    ok := true; err := 'booked';
    begin bk_soon := public.book_session(s_soon, 1, '{}');
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Client A books a slot 6 hours out|%s', ok, err);

    update public.bookings set payment_status = 'paid_online' where id = bk;
    get diagnostics n = row_count;
    res := res || format('%s|Client cannot mark their own booking paid|updated %s', n = 0, n);

    ok := false; err := 'no error';
    begin perform public.cancel_booking(bk_soon);
    exception when others then ok := sqlerrm = 'too_late_to_cancel'; err := sqlerrm; end;
    res := res || format('%s|Client cannot cancel within 12 hours|%s', ok, err);

    ---------------------------------------------------- as CLIENT B
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := false; err := 'no error';
    begin perform public.book_session(s_open, 1, '{}');
    exception when others then ok := sqlerrm = 'slot_taken'; err := sqlerrm; end;
    res := res || format('%s|Client B cannot book a slot Client A already has|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.cancel_booking(bk);
    exception when others then ok := sqlerrm = 'booking_not_found'; err := sqlerrm; end;
    res := res || format('%s|Client B cannot cancel Client A''s booking|%s', ok, err);

    ---------------------------------------------------- back to CLIENT A
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := true; err := 'cancelled';
    begin perform public.cancel_booking(bk);
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Client A cancels more than 12 hours ahead|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.cancel_booking(bk);
    exception when others then ok := sqlerrm = 'not_cancellable'; err := sqlerrm; end;
    res := res || format('%s|Cancelling twice is rejected|%s', ok, err);

    ---------------------------------------------------- CLIENT B again
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := true; err := 'booked';
    begin perform public.book_session(s_open, 1, '{}');
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Cancelled slot opens up and Client B can book it|%s', ok, err);

    ---------------------------------------------------- as TRAINER (aal2)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    update public.bookings set payment_status = 'paid_in_person' where session_id = s_open and status = 'booked';
    get diagnostics n = row_count;
    res := res || format('%s|Trainer can mark a booking paid in person|updated %s', n = 1, n);

    update public.bookings set status = 'cancelled', cancelled_at = now() where id = bk_soon;
    get diagnostics n = row_count;
    res := res || format('%s|Trainer can cancel inside 12 hours|updated %s', n = 1, n);

    ---------------------------------------------------- as ANON
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
    perform set_config('role', 'anon', true);

    ok := false; err := 'no error';
    begin perform public.book_session(s_open, 1, '{}');
    exception when insufficient_privilege then ok := true; err := sqlerrm; end;
    res := res || format('%s|Logged-out visitor cannot book|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.list_open_slots();
    exception when insufficient_privilege then ok := true; err := sqlerrm; end;
    res := res || format('%s|Logged-out visitor cannot list slots|%s', ok, err);

    -------------------------------------------------- undo everything
    raise exception 'booking_tests_rollback';
  exception when raise_exception then
    if sqlerrm <> 'booking_tests_rollback' then raise; end if;
  end;

  insert into booking_results
  select i,
         case when split_part(x, '|', 1) in ('t', 'true') then 'PASS' else 'FAIL' end,
         split_part(x, '|', 2),
         split_part(x, '|', 3)
  from unnest(res) with ordinality as u(x, i);
end $$;

select result, test, detail from booking_results order by n;
