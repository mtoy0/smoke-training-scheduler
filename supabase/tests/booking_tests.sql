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
  s_grp  uuid;                        -- group slot, 4 spots
  s_tp   uuid;                        -- private slot the trainer books for a texter
  s_tg   uuid;                        -- group slot for trainer edits
  tb     uuid;                        -- trainer-made booking (no account)
  tg_a   uuid;                        -- client A booking in s_tg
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
    insert into public.sessions (starts_at, ends_at, capacity, is_group, created_by)
      values (now() + interval '4 day', now() + interval '4 day 1 hour', 4, true, t) returning id into s_grp;
    insert into public.sessions (starts_at, ends_at, capacity, created_by)
      values (now() + interval '5 day', now() + interval '5 day 1 hour', 4, t) returning id into s_tp;
    insert into public.sessions (starts_at, ends_at, capacity, is_group, created_by)
      values (now() + interval '6 day', now() + interval '6 day 1 hour', 4, true, t) returning id into s_tg;

    ---------------------------------------------------- as CLIENT A
    perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    select count(*) into n from public.list_open_slots() where id in (s_open, s_soon, s_past, s_can, s_grp);
    res := res || format('%s|Open slots list shows only future, scheduled, unbooked slots|saw %s of 3', n = 3, n);

    ok := false; err := 'no error';
    begin perform public.trainer_book(s_tp, 'Fake Person', 1, '{}');
    exception when others then ok := sqlerrm = 'not_trainer'; err := sqlerrm; end;
    res := res || format('%s|Client cannot use the trainer booking function|%s', ok, err);

    tg_a := public.book_session(s_tg, 1, '{}');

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

    -- Group slot: Client A books 2 seats
    ok := true; err := 'booked';
    begin perform public.book_session(s_grp, 2, array['Jordan R.']);
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Client A books 2 seats in a group slot|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.book_session(s_grp, 1, '{}');
    exception when others then ok := sqlerrm = 'already_booked'; err := sqlerrm; end;
    res := res || format('%s|Client A cannot book the same group slot twice|%s', ok, err);

    select spots_left into n from public.list_open_slots() where id = s_grp;
    res := res || format('%s|Group slot stays listed with 2 spots left|spots %s', n = 2, n);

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

    ok := false; err := 'no error';
    begin perform public.book_session(s_grp, 3, array['X Y.', 'Z W.']);
    exception when others then ok := sqlerrm = 'not_enough_spots'; err := sqlerrm; end;
    res := res || format('%s|Group: party bigger than spots left is rejected|%s', ok, err);

    ok := true; err := 'booked';
    begin perform public.book_session(s_grp, 2, array['Sam K.']);
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Client B joins the group slot with the last 2 spots|%s', ok, err);

    select count(*) into n from public.list_open_slots() where id = s_grp;
    res := res || format('%s|Full group slot disappears from the open list|saw %s', n = 0, n);

    select count(*) into n from public.bookings where session_id = s_grp;
    res := res || format('%s|Client B sees only their own group booking, not Client A''s|saw %s', n = 1, n);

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

    ---------------------------------------------------- as TRAINER (aal1, no 2-step)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := false; err := 'no error';
    begin perform public.trainer_book(s_tp, 'Marcus T.', 2, array['Dee L.']);
    exception when others then ok := sqlerrm = 'not_trainer'; err := sqlerrm; end;
    res := res || format('%s|Trainer without 2-step code cannot book for others|%s', ok, err);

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

    ok := true; err := 'booked';
    begin tb := public.trainer_book(s_tp, '  Marcus T. ', 2, array['Dee L.']);
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Trainer books a slot for someone who texted (no account)|%s', ok, err);

    select count(*) into n from public.bookings where id = tb and client_id is null and booker_name = 'Marcus T.' and party_size = 2;
    res := res || format('%s|Texter booking saved with name, no account|matched %s', n = 1, n);

    ok := false; err := 'no error';
    begin perform public.trainer_book(s_tp, 'Someone Else', 1, '{}');
    exception when others then ok := sqlerrm = 'slot_taken'; err := sqlerrm; end;
    res := res || format('%s|Trainer cannot double-book a private slot|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.trainer_book(s_tp, '   ', 1, '{}');
    exception when others then ok := sqlerrm in ('bad_booker_name', 'slot_taken'); err := sqlerrm; end;
    res := res || format('%s|Blank booker name is rejected|%s', ok, err);

    ok := true; err := 'edited';
    begin perform public.trainer_edit_booking(tb, 'Marcus Thompson', 3, array['Dee L.', 'Ray P.']);
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Trainer edits names and adds a friend|%s', ok, err);

    select count(*) into n from public.bookings where id = tb and booker_name = 'Marcus Thompson' and guest_names = array['Dee L.', 'Ray P.'];
    res := res || format('%s|Edited names saved|matched %s', n = 1, n);

    ok := false; err := 'no error';
    begin perform public.trainer_edit_booking(tb, 'Marcus T.', 5, array['A','B','C','D']);
    exception when others then ok := sqlerrm = 'party_too_large'; err := sqlerrm; end;
    res := res || format('%s|Edit cannot exceed slot capacity|%s', ok, err);

    ok := true; err := 'booked';
    begin perform public.trainer_book(s_tg, 'Kim W.', 2, array['Lee W.']);
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Trainer adds a texter to a group slot (3 of 4 filled)|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.trainer_edit_booking(tg_a, '', 3, array['X Y.', 'Z W.']);
    exception when others then ok := sqlerrm = 'not_enough_spots'; err := sqlerrm; end;
    res := res || format('%s|Group edit cannot push past capacity|%s', ok, err);

    ok := true; err := 'edited';
    begin perform public.trainer_edit_booking(tg_a, '', 2, array['Pat Q.']);
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Group edit that still fits is allowed (4 of 4)|%s', ok, err);

    ---------------------------------------------------- CLIENT A vs texter booking
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    select count(*) into n from public.bookings where id = tb;
    res := res || format('%s|Clients cannot see bookings the trainer made for others|saw %s', n = 0, n);

    ok := false; err := 'no error';
    begin perform public.cancel_booking(tb);
    exception when others then ok := sqlerrm = 'booking_not_found'; err := sqlerrm; end;
    res := res || format('%s|Client cannot cancel a no-account booking (NULL owner check)|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.trainer_edit_booking(tb, 'Hacked', 1, '{}');
    exception when others then ok := sqlerrm = 'not_trainer'; err := sqlerrm; end;
    res := res || format('%s|Client cannot edit bookings|%s', ok, err);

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
