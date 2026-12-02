-- =====================================================================
-- Booking rate-limit tests (Phase 6, ADR-021, control #13)
--
-- Run in the Supabase SQL Editor (choose "Run without RLS": the warning
-- is about this script's temp results table). Creates throwaway users and
-- slots, then ROLLS EVERYTHING BACK. Expect every row to say PASS.
-- =====================================================================

create temp table if not exists rate_results (n int, result text, test text, detail text);
truncate rate_results;

do $$
declare
  res   text[] := '{}';
  a     uuid := gen_random_uuid();   -- client A (hits the limits)
  b     uuid := gen_random_uuid();   -- client B (unaffected)
  t     uuid := gen_random_uuid();   -- trainer
  s     uuid[] := '{}';              -- 20 future private slots
  sid   uuid;
  bk    uuid[] := '{}';
  i     int;
  n     int;
  ok    boolean;
  err   text;
begin
  begin
    ------------------------------------------------------------ setup (admin)
    insert into auth.users (id, email, raw_user_meta_data) values
      (a, 'rl-a@test.invalid', '{"full_name":"Client A"}'),
      (b, 'rl-b@test.invalid', '{"full_name":"Client B"}'),
      (t, 'rl-t@test.invalid', '{"full_name":"Trainer T"}');
    update public.profiles set role = 'trainer' where id = t;
    for i in 1..20 loop
      insert into public.sessions (starts_at, ends_at, capacity, created_by)
        values (now() + make_interval(days => 2 + i), now() + make_interval(days => 2 + i, hours => 1), 4, t)
        returning id into sid;
      s := s || sid;
    end loop;

    ---------------------------------------------------- as CLIENT A
    perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := true; err := 'all booked';
    begin
      for i in 1..5 loop bk := bk || public.book_session(s[i], 1, '{}'); end loop;
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Client can make 5 bookings in an hour|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.book_session(s[6], 1, '{}');
    exception when others then ok := sqlerrm = 'rate_limited'; err := sqlerrm; end;
    res := res || format('%s|6th booking within the hour is blocked|%s', ok, err);

    select count(*) into n from public.bookings where client_id = a;
    res := res || format('%s|Blocked attempt created no booking|%s bookings', n = 5, n);

    ---------------------------------------------------- CLIENT B unaffected
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := true; err := 'booked';
    begin perform public.book_session(s[14], 1, '{}');
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Another client is not affected by A''s limit|%s', ok, err);

    ---------------------------------------------------- upcoming cap
    -- Age A's bookings past the 1-hour window (as admin), then fill to 8.
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', '', true);
    update public.bookings set created_at = now() - interval '2 hours' where client_id = a;

    perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := true; err := '8 upcoming';
    begin
      for i in 6..8 loop bk := bk || public.book_session(s[i], 1, '{}'); end loop;
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Client can hold up to 8 upcoming bookings|%s', ok, err);

    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', '', true);
    update public.bookings set created_at = now() - interval '2 hours' where client_id = a;
    perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := false; err := 'no error';
    begin perform public.book_session(s[9], 1, '{}');
    exception when others then ok := sqlerrm = 'too_many_upcoming'; err := sqlerrm; end;
    res := res || format('%s|9th upcoming booking is blocked|%s', ok, err);

    ---------------------------------------------------- cancellation limit
    ok := true; err := '5 cancelled';
    begin
      for i in 1..5 loop perform public.cancel_booking(bk[i]); end loop;
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Client can cancel 5 bookings in a day|%s', ok, err);

    ok := false; err := 'no error';
    begin perform public.cancel_booking(bk[6]);
    exception when others then ok := sqlerrm = 'rate_limited'; err := sqlerrm; end;
    res := res || format('%s|6th cancellation in 24 hours is blocked|%s', ok, err);

    select status into err from public.bookings where id = bk[6];
    res := res || format('%s|Blocked cancellation left the booking active|%s', err = 'booked', err);

    ---------------------------------------------------- TRAINER, password only (aal1): NOT exempt
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := false; err := 'no error';
    begin
      for i in 15..20 loop perform public.book_session(s[i], 1, '{}'); end loop;
    exception when others then ok := sqlerrm = 'rate_limited'; err := sqlerrm; end;
    res := res || format('%s|Trainer without 2-step code is rate-limited like a client|%s', ok, err);

    ---------------------------------------------------- TRAINER (aal2) exempt
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := true; err := 'cancelled';
    begin update public.bookings set status = 'cancelled', cancelled_at = now() where id = bk[6];
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Trainer can still cancel A''s booking|%s', ok, err);

    ok := true; err := '6 added';
    begin
      for i in 9..13 loop perform public.trainer_book(s[i], 'Texter ' || i, 1, '{}'); end loop;
      perform public.trainer_book(s[1], 'Texter one', 1, '{}');
    exception when others then ok := false; err := sqlerrm; end;
    res := res || format('%s|Trainer booking for texters is not rate-limited|%s', ok, err);

    ---------------------------------------------------- limits leave an audit trail
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', '', true);
    select count(*) into n from public.audit_log where actor_id = a and action = 'booking.created';
    res := res || format('%s|Only successful bookings appear in the audit log|%s entries', n = 8, n);

    -------------------------------------------------- undo everything
    raise exception 'rate_tests_rollback';
  exception when raise_exception then
    if sqlerrm <> 'rate_tests_rollback' then raise; end if;
  end;

  insert into rate_results
  select u.ord,
         case when split_part(u.x, '|', 1) in ('t', 'true') then 'PASS' else 'FAIL' end,
         split_part(u.x, '|', 2),
         split_part(u.x, '|', 3)
  from unnest(res) with ordinality as u(x, ord);
end $$;

select result, test, detail from rate_results order by n;
