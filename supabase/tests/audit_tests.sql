-- =====================================================================
-- Audit log + retention tests (Phase 5, ADR-018, controls #11, #19)
--
-- Run in the Supabase SQL Editor (choose "Run without RLS": the warning
-- is about this script's temp results table). Creates throwaway users,
-- slots and bookings, then ROLLS EVERYTHING BACK.
-- Expect every row to say PASS.
-- =====================================================================

create temp table if not exists audit_results (n int, result text, test text, detail text);
truncate audit_results;

do $$
declare
  res    text[] := '{}';
  a      uuid := gen_random_uuid();   -- client
  t      uuid := gen_random_uuid();   -- trainer
  o      uuid := gen_random_uuid();   -- operator
  s_fut  uuid;                        -- future group slot
  s_old  uuid;                        -- ended 10 days ago
  s_new  uuid;                        -- ended 2 days ago
  bk     uuid;
  tb     uuid;
  old_b1 uuid;
  old_b2 uuid;
  new_b  uuid;
  n      int;
  v      text;
  ok     boolean;
  err    text;
begin
  begin
    ---------------------------------------------------------------- setup (admin)
    insert into auth.users (id, email, raw_user_meta_data) values
      (a, 'au-a@test.invalid', '{"full_name":"Client A"}'),
      (t, 'au-t@test.invalid', '{"full_name":"Trainer T"}'),
      (o, 'au-o@test.invalid', '{"full_name":"Operator O"}');
    update public.profiles set role = 'trainer' where id = t;
    update public.profiles set role = 'operator' where id = o;

    select count(*) into n from public.audit_log
     where action = 'profile.role_changed' and record_id = t and details->'role' = '["client","trainer"]';
    res := res || format('%s|Role change is logged with old and new role|found %s', n = 1, n);

    insert into public.sessions (starts_at, ends_at, capacity, is_group, created_by)
      values (now() + interval '2 day', now() + interval '2 day 1 hour', 6, true, t) returning id into s_fut;
    insert into public.sessions (starts_at, ends_at, capacity, created_by)
      values (now() - interval '10 day 1 hour', now() - interval '10 day', 4, t) returning id into s_old;
    insert into public.sessions (starts_at, ends_at, capacity, created_by)
      values (now() - interval '2 day 1 hour', now() - interval '2 day', 4, t) returning id into s_new;

    -- Past bookings (inserted directly; booking functions refuse past slots)
    insert into public.bookings (session_id, client_id, party_size, guest_names, payment_status)
      values (s_old, a, 2, array['Jordan R.'], 'paid_in_person') returning id into old_b1;
    insert into public.bookings (session_id, client_id, booker_name, party_size, guest_names)
      values (s_old, null, 'Texter Tee', 1, '{}') returning id into old_b2;
    insert into public.bookings (session_id, client_id, party_size, guest_names)
      values (s_new, a, 2, array['Casey M.']) returning id into new_b;

    -- Very old audit entry (should be removed by retention)
    insert into public.audit_log (at, action, details) values (now() - interval '400 days', 'test.ancient', '{}');

    ---------------------------------------------------- as CLIENT
    perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    bk := public.book_session(s_fut, 2, array['Secretname Q.']);

    select count(*) into n from public.audit_log;
    res := res || format('%s|Client cannot read the audit log|saw %s rows', n = 0, n);

    ok := false; err := 'no error';
    begin insert into public.audit_log (action) values ('forged');
    exception when insufficient_privilege then ok := true; err := sqlerrm; end;
    res := res || format('%s|Client cannot write fake audit entries|%s', ok, err);

    ok := false; err := 'no error';
    begin perform private.purge_booking_details();
    exception when insufficient_privilege or invalid_schema_name or undefined_function then ok := true; err := sqlerrm; end;
    res := res || format('%s|Client cannot run the retention job|%s', ok, err);

    perform public.cancel_booking(bk);

    ---------------------------------------------------- as TRAINER (aal2)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    select count(*) into n from public.audit_log;
    res := res || format('%s|Trainer cannot read the audit log (operator only)|saw %s rows', n = 0, n);

    tb := public.trainer_book(s_fut, 'Hiddenname Z.', 2, array['Othername Y.']);
    perform public.trainer_edit_booking(tb, 'Newname X.', 1, '{}');
    update public.bookings set payment_status = 'paid_in_person' where id = tb;

    ---------------------------------------------------- as OPERATOR (aal1 = password only)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', o, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    select count(*) into n from public.audit_log;
    res := res || format('%s|Operator without 2-step code cannot read the audit log|saw %s rows', n = 0, n);

    ---------------------------------------------------- as OPERATOR (aal2)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', o, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    select count(*) into n from public.audit_log;
    res := res || format('%s|Operator (2-step verified) can read the audit log|saw %s rows', n > 0, n);

    select count(*) into n from public.audit_log
     where action = 'booking.created' and record_id = bk and actor_id = a and actor_role = 'client';
    res := res || format('%s|Client booking is logged with who did it|found %s', n = 1, n);

    select count(*) into n from public.audit_log
     where action = 'booking.cancelled' and record_id = bk and actor_id = a;
    res := res || format('%s|Client cancel is logged|found %s', n = 1, n);

    select count(*) into n from public.audit_log
     where action = 'booking.created' and record_id = tb and actor_id = t and (details->>'no_account')::boolean;
    res := res || format('%s|Trainer booking for a texter is logged as no-account|found %s', n = 1, n);

    select count(*) into n from public.audit_log
     where action = 'booking.updated' and record_id = tb and actor_id = t
       and (details->>'names_changed')::boolean and details->'party_size' = '[2,1]';
    res := res || format('%s|Trainer name/party edit is logged|found %s', n = 1, n);

    select count(*) into n from public.audit_log
     where record_id = tb and details->'payment_status' = '["unpaid","paid_in_person"]';
    res := res || format('%s|Payment change is logged|found %s', n = 1, n);

    select count(*) into n from public.audit_log
     where details::text ~ '(Secretname|Hiddenname|Othername|Newname|Jordan|Casey|Texter)';
    res := res || format('%s|Audit entries never contain names|found %s with names', n = 0, n);

    ok := false; err := 'no error';
    begin delete from public.audit_log;
    exception when insufficient_privilege then ok := true; err := sqlerrm; end;
    res := res || format('%s|Operator cannot delete audit entries|%s', ok, err);

    ok := false; err := 'no error';
    begin update public.audit_log set action = 'x';
    exception when insufficient_privilege then ok := true; err := sqlerrm; end;
    res := res || format('%s|Operator cannot edit audit entries|%s', ok, err);

    ---------------------------------------------------- as ADMIN (database owner)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', '', true);

    ok := false; err := 'no error';
    begin update public.audit_log set action = 'tampered' where record_id = bk;
    exception when insufficient_privilege then ok := sqlerrm = 'audit_log_is_append_only'; err := sqlerrm; end;
    res := res || format('%s|Even the admin cannot edit audit entries|%s', ok, err);

    ok := false; err := 'no error';
    begin delete from public.audit_log where record_id = bk;
    exception when insufficient_privilege then ok := sqlerrm = 'audit_log_is_append_only'; err := sqlerrm; end;
    res := res || format('%s|Even the admin cannot delete recent audit entries|%s', ok, err);

    ok := false; err := 'no error';
    begin truncate public.audit_log;
    exception when insufficient_privilege then ok := sqlerrm = 'audit_log_is_append_only'; err := sqlerrm; end;
    res := res || format('%s|Even the admin cannot wipe the audit log with TRUNCATE|%s', ok, err);

    ---------------------------------------------------- RETENTION
    n := private.purge_booking_details();
    res := res || format('%s|Retention clears bookings from sessions ended 7+ days ago|cleared %s (expect 2)', n = 2, n);

    select count(*) into n from public.bookings
     where id in (old_b1, old_b2) and booker_name is null and guest_names = '{}' and details_purged_at is not null;
    res := res || format('%s|Names are gone from old bookings (clients and texters)|%s of 2', n = 2, n);

    select count(*) into n from public.bookings
     where id = old_b1 and party_size = 2 and payment_status = 'paid_in_person' and session_id = s_old;
    res := res || format('%s|Old bookings keep date, party size and payment for stats|%s', n = 1, n);

    select array_to_string(guest_names, ',') into v from public.bookings where id = new_b;
    res := res || format('%s|Recent bookings (ended 2 days ago) are left alone|guests: %s', v = 'Casey M.', v);

    select count(*) into n from public.audit_log where action = 'test.ancient';
    res := res || format('%s|Audit entries older than 1 year are deleted|left %s', n = 0, n);

    select count(*) into n from public.audit_log where action = 'retention.purged'
       and (details->>'bookings_cleared')::int = 2;
    res := res || format('%s|Retention run is logged once as a summary|found %s', n = 1, n);

    select count(*) into n from public.audit_log where record_id in (old_b1, old_b2) and action = 'booking.updated';
    res := res || format('%s|Clearing names does not add per-booking entries|found %s', n = 0, n);

    n := private.purge_booking_details();
    res := res || format('%s|Running retention again changes nothing|cleared %s', n = 0, n);

    -------------------------------------------------- undo everything
    raise exception 'audit_tests_rollback';
  exception when raise_exception then
    if sqlerrm <> 'audit_tests_rollback' then raise; end if;
  end;

  insert into audit_results
  select i,
         case when split_part(x, '|', 1) in ('t', 'true') then 'PASS' else 'FAIL' end,
         split_part(x, '|', 2),
         split_part(x, '|', 3)
  from unnest(res) with ordinality as u(x, i);
end $$;

select result, test, detail from audit_results order by n;
