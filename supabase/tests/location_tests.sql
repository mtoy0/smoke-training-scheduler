-- =====================================================================
-- Gym location tests (ADR-026)
--
-- Run in the Supabase SQL Editor (choose "Run without RLS": the warning
-- is about this script's temp results table). Creates throwaway users,
-- gyms and slots, tries allowed and forbidden actions as each role, then
-- ROLLS EVERYTHING BACK. Expect every row to say PASS.
-- =====================================================================

create temp table if not exists location_results (n int, result text, test text, detail text);
truncate location_results;

do $$
declare
  res   text[] := '{}';
  c     uuid := gen_random_uuid();   -- client
  t     uuid := gen_random_uuid();   -- trainer
  o     uuid := gen_random_uuid();   -- operator
  g1    uuid;                        -- active gym
  g2    uuid;                        -- gym the trainer adds
  g_off uuid;                        -- inactive gym
  s1    uuid;                        -- slot at g1
  s_old uuid;                        -- slot with no gym (posted before gyms existed)
  n     int;
  ok    boolean;
  err   text;
  v     text;
  bad   text;
begin
  begin
    ------------------------------------------------------------ setup (admin)
    insert into auth.users (id, email, raw_user_meta_data) values
      (c, 'lt-c@test.invalid', '{"full_name":"Client C"}'),
      (t, 'lt-t@test.invalid', '{"full_name":"Trainer T"}'),
      (o, 'lt-o@test.invalid', '{"full_name":"Operator O"}');
    update public.profiles set role = 'trainer' where id = t;
    update public.profiles set role = 'operator' where id = o;

    insert into public.locations (name, address) values ('LT Gym North', '1 Test St, Oklahoma City, OK')
      returning id into g1;
    insert into public.locations (name, active) values ('LT Gym Closed', false)
      returning id into g_off;
    insert into public.sessions (starts_at, ends_at, capacity, created_by, location_id)
      values (now() + interval '3 days', now() + interval '3 days 1 hour', 4, t, g1)
      returning id into s1;
    insert into public.sessions (starts_at, ends_at, capacity, created_by)
      values (now() + interval '4 days', now() + interval '4 days 1 hour', 4, t)
      returning id into s_old;

    ---------------------------------------------------- logged out (anon)
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
    ok := false; err := 'read allowed';
    begin perform name from public.locations;
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Logged-out visitor cannot read gyms|%s', ok, err);

    ---------------------------------------------------- CLIENT
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    select count(*) into n from public.locations where id in (g1, g_off);
    res := res || format('%s|Client can read gym names (incl. inactive, for booking history)|%s rows', n = 2, n);

    ok := false; err := 'insert allowed';
    begin insert into public.locations (name) values ('LT Fake Gym');
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Client cannot add a gym|%s', ok, err);

    update public.locations set name = 'LT Hijacked' where id = g1;
    get diagnostics n = row_count;
    res := res || format('%s|Client cannot rename a gym|%s rows changed', n = 0, n);

    ok := false; err := 'delete allowed';
    begin delete from public.locations where id = g1;
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Client cannot delete a gym|%s', ok, err);

    update public.sessions set location_id = null where id = s1;
    get diagnostics n = row_count;
    res := res || format('%s|Client cannot move a slot to another gym|%s rows changed', n = 0, n);

    select location_name into v from public.list_open_slots() where id = s1;
    res := res || format('%s|Open slots show the gym name to clients|%s', v = 'LT Gym North', coalesce(v, 'null'));

    select location_address into v from public.list_open_slots() where id = s1;
    res := res || format('%s|Open slots show the gym address to clients|%s', v = '1 Test St, Oklahoma City, OK', coalesce(v, 'null'));

    select count(*) into n from public.list_open_slots() where id = s_old and location_id is null;
    res := res || format('%s|Slots posted before gyms existed still list (no gym)|%s', n = 1, n);

    ---------------------------------------------------- OPERATOR (aal2)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', o, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := false; err := 'insert allowed';
    begin insert into public.locations (name) values ('LT Operator Gym');
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Operator cannot add a gym|%s', ok, err);

    ---------------------------------------------------- TRAINER, password only (aal1)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    ok := false; err := 'insert allowed';
    begin insert into public.locations (name) values ('LT Stolen Password Gym');
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Trainer without 2-step code cannot add a gym|%s', ok, err);

    update public.locations set name = 'LT Hijacked' where id = g1;
    get diagnostics n = row_count;
    res := res || format('%s|Trainer without 2-step code cannot rename a gym|%s rows changed', n = 0, n);

    ---------------------------------------------------- TRAINER (aal2)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    insert into public.locations (name, address) values ('LT Gym South', '2 Test Ave, Moore, OK')
      returning id into g2;
    res := res || format('%s|Trainer (2-step verified) can add a gym|%s', g2 is not null, coalesce(g2::text, 'null'));

    update public.locations set name = 'LT Gym South Side' where id = g2;
    get diagnostics n = row_count;
    res := res || format('%s|Trainer can rename a gym|%s rows changed', n = 1, n);

    ok := false; err := 'duplicate allowed';
    begin insert into public.locations (name) values ('lt gym north');
    exception when unique_violation then ok := true; err := 'rejected';
    end;
    res := res || format('%s|Same gym name twice (any capitals) rejected|%s', ok, err);

    foreach bad in array array['', ' LT Padded', repeat('x', 61)] loop
      ok := false; err := 'accepted';
      begin insert into public.locations (name) values (bad);
      exception when check_violation then ok := true; err := 'rejected';
      end;
      res := res || format('%s|Bad gym name rejected: "%s"|%s', ok, left(bad, 12), err);
    end loop;

    ok := false; err := 'accepted';
    begin update public.locations set address = repeat('x', 201) where id = g2;
    exception when check_violation then ok := true; err := 'rejected';
    end;
    res := res || format('%s|Address over 200 characters rejected|%s', ok, err);

    ok := false; err := 'delete allowed';
    begin delete from public.locations where id = g2;
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Trainer cannot delete a gym (deactivate instead)|%s', ok, err);

    insert into public.sessions (starts_at, ends_at, capacity, created_by, location_id)
      values (now() + interval '5 days', now() + interval '5 days 1 hour', 4, t, g2);
    get diagnostics n = row_count;
    res := res || format('%s|Trainer can post a slot at an active gym|%s rows', n = 1, n);

    ok := false; err := 'accepted';
    begin
      insert into public.sessions (starts_at, ends_at, capacity, created_by, location_id)
        values (now() + interval '6 days', now() + interval '6 days 1 hour', 4, t, g_off);
    exception when others then ok := sqlerrm = 'location_inactive'; err := sqlerrm; end;
    res := res || format('%s|Posting a slot at an inactive gym is rejected|%s', ok, err);

    ok := false; err := 'accepted';
    begin update public.sessions set location_id = g_off where id = s1;
    exception when others then ok := sqlerrm = 'location_inactive'; err := sqlerrm; end;
    res := res || format('%s|Moving a slot to an inactive gym is rejected|%s', ok, err);

    update public.sessions set location_id = g2 where id = s1;
    get diagnostics n = row_count;
    res := res || format('%s|Trainer can move a slot to another active gym|%s rows changed', n = 1, n);

    update public.locations set active = false where id = g2;
    update public.sessions set capacity = 5 where id = s1;
    select l.name into v from public.sessions s join public.locations l on l.id = s.location_id where s.id = s1;
    res := res || format('%s|Deactivating a gym keeps it on existing slots (still editable)|%s', v = 'LT Gym South Side', coalesce(v, 'null'));

    ---------------------------------------------------- audit trail (admin)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', '', true);

    select count(*) into n from public.audit_log
      where action = 'location.created' and record_id = g2 and actor_id = t and actor_role = 'trainer';
    res := res || format('%s|Adding a gym is in the audit log with who did it|%s entries', n = 1, n);

    select count(*) into n from public.audit_log
      where action = 'location.updated' and record_id = g2
        and details -> 'name' = '["LT Gym South", "LT Gym South Side"]'::jsonb;
    res := res || format('%s|Audit records old and new gym name|%s', n = 1, n);

    select count(*) into n from public.audit_log
      where action = 'location.updated' and record_id = g2 and details -> 'active' = '[true, false]'::jsonb;
    res := res || format('%s|Audit records deactivating a gym|%s', n = 1, n);

    select count(*) into n from public.audit_log
      where action = 'session.updated' and record_id = s1
        and details -> 'location_id' = jsonb_build_array(g1, g2);
    res := res || format('%s|Moving a slot to another gym is audited (old and new gym)|%s', n = 1, n);

    select count(*) into n from public.audit_log
      where action in ('location.created', 'location.updated') and actor_id in (c, o);
    res := res || format('%s|Blocked attempts changed nothing to audit|%s entries', n = 0, n);

    ok := not has_table_privilege('authenticated', 'public.locations', 'DELETE')
      and not has_table_privilege('anon', 'public.locations', 'DELETE')
      and not has_table_privilege('anon', 'public.locations', 'INSERT');
    res := res || format('%s|No API role can delete gyms; logged-out cannot add|%s', ok, case when ok then 'none granted' else 'granted' end);

    ok := has_table_privilege('backup_reader', 'public.locations', 'SELECT')
      and not has_table_privilege('backup_reader', 'public.locations', 'INSERT');
    res := res || format('%s|Backup role can read gyms, not write them|%s', ok, case when ok then 'read only' else 'wrong' end);

    ok := false; err := 'delete allowed';
    begin delete from public.locations where id = g2;   -- s1 is at g2 now
    exception when foreign_key_violation then ok := true; err := 'blocked'; end;
    res := res || format('%s|Even the admin cannot delete a gym that has slots|%s', ok, err);

    -------------------------------------------------- undo everything
    raise exception 'location_tests_rollback';
  exception when raise_exception then
    if sqlerrm <> 'location_tests_rollback' then raise; end if;
  end;

  insert into location_results
  select u.ord,
         case when split_part(u.x, '|', 1) in ('t', 'true') then 'PASS' else 'FAIL' end,
         split_part(u.x, '|', 2),
         split_part(u.x, '|', 3)
  from unnest(res) with ordinality as u(x, ord);
end $$;

select result, test, detail from location_results order by n;
