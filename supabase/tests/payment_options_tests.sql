-- =====================================================================
-- Payment options tests: Venmo and Apple Pay / Apple Cash (ADR-027)
--
-- Run in the Supabase SQL Editor (choose "Run without RLS": the warning
-- is about this script's temp results table). Creates throwaway users,
-- changes the settings, then ROLLS EVERYTHING BACK (the real values are
-- untouched). Expect every row to say PASS.
-- =====================================================================

create temp table if not exists payopt_results (n int, result text, test text, detail text);
truncate payopt_results;

do $$
declare
  res   text[] := '{}';
  c     uuid := gen_random_uuid();   -- client
  t     uuid := gen_random_uuid();   -- trainer
  o     uuid := gen_random_uuid();   -- operator
  n     int;
  ok    boolean;
  err   text;
  v     text;
  bad   text;
begin
  begin
    ------------------------------------------------------------ setup (admin)
    insert into auth.users (id, email, raw_user_meta_data) values
      (c, 'po-c@test.invalid', '{"full_name":"Client C"}'),
      (t, 'po-t@test.invalid', '{"full_name":"Trainer T"}'),
      (o, 'po-o@test.invalid', '{"full_name":"Operator O"}');
    update public.profiles set role = 'trainer' where id = t;
    update public.profiles set role = 'operator' where id = o;
    update public.business_settings set venmo_username = 'start-venmo', applecash_phone = '4055550100';

    ---------------------------------------------------- logged out (anon)
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
    ok := false; err := 'read allowed';
    begin perform venmo_username, applecash_phone from public.business_settings;
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Logged-out visitor cannot read Venmo or Apple Pay|%s', ok, err);

    ---------------------------------------------------- CLIENT
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    select venmo_username into v from public.business_settings;
    res := res || format('%s|Client can read the Venmo username|%s', v = 'start-venmo', v);

    select applecash_phone into v from public.business_settings;
    res := res || format('%s|Client can read the Apple Pay number|%s', v = '4055550100', v);

    update public.business_settings set venmo_username = 'thief-venmo' where id;
    get diagnostics n = row_count;
    res := res || format('%s|Client cannot change the Venmo username|%s rows changed', n = 0, n);

    update public.business_settings set applecash_phone = '4055550199' where id;
    get diagnostics n = row_count;
    res := res || format('%s|Client cannot change the Apple Pay number|%s rows changed', n = 0, n);

    ---------------------------------------------------- OPERATOR (aal2)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', o, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    update public.business_settings set venmo_username = 'thief-venmo', applecash_phone = '4055550199' where id;
    get diagnostics n = row_count;
    res := res || format('%s|Operator cannot change Venmo or Apple Pay|%s rows changed', n = 0, n);

    ---------------------------------------------------- TRAINER, password only (aal1)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    update public.business_settings set venmo_username = 'thief-venmo', applecash_phone = '4055550199' where id;
    get diagnostics n = row_count;
    res := res || format('%s|Trainer without 2-step code cannot change Venmo or Apple Pay|%s rows changed', n = 0, n);

    ---------------------------------------------------- TRAINER (aal2)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    update public.business_settings set venmo_username = 'New_Venmo-1' where id;
    get diagnostics n = row_count;
    res := res || format('%s|Trainer (2-step verified) can change the Venmo username|%s rows changed', n = 1, n);

    update public.business_settings set applecash_phone = '4055550123' where id;
    get diagnostics n = row_count;
    res := res || format('%s|Trainer (2-step verified) can change the Apple Pay number|%s rows changed', n = 1, n);

    update public.business_settings set venmo_username = null, applecash_phone = null where id;
    get diagnostics n = row_count;
    res := res || format('%s|Trainer can turn both off (blank)|%s rows changed', n = 1, n);

    -- Bad Venmo usernames: "@" kept, too short, too long, space, link, quote
    foreach bad in array array['@thesmoke2022', 'abcd', repeat('a', 31), 'the smoke', 'venmo.com/u/x', 'abc"de'] loop
      ok := false; err := 'accepted';
      begin update public.business_settings set venmo_username = bad where id;
      exception when check_violation then ok := true; err := 'rejected';
      end;
      res := res || format('%s|Bad Venmo username rejected: "%s"|%s', ok, left(bad, 14), err);
    end loop;

    -- Bad phone numbers: formatted, +1, too short, too long, letters, area code 0/1, exchange 0/1
    foreach bad in array array['405-555-0123', '+14055550123', '405555012', '40555501234', '405555abcd', '1055550123', '4051550123'] loop
      ok := false; err := 'accepted';
      begin update public.business_settings set applecash_phone = bad where id;
      exception when check_violation then ok := true; err := 'rejected';
      end;
      res := res || format('%s|Bad Apple Pay number rejected: "%s"|%s', ok, bad, err);
    end loop;

    ---------------------------------------------------- audit trail (admin)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', '', true);

    select count(*) into n from public.audit_log
      where action = 'settings.venmo_changed' and actor_id = t and actor_role = 'trainer'
        and details -> 'venmo_username' = '["start-venmo", "New_Venmo-1"]'::jsonb;
    res := res || format('%s|Venmo change audited with who, old and new|%s entries', n = 1, n);

    select count(*) into n from public.audit_log
      where action = 'settings.applecash_changed' and actor_id = t
        and details -> 'applecash_phone' = '["4055550100", "4055550123"]'::jsonb;
    res := res || format('%s|Apple Pay change audited with who, old and new|%s entries', n = 1, n);

    select count(*) into n from public.audit_log
      where action in ('settings.venmo_changed', 'settings.applecash_changed') and actor_id in (c, o);
    res := res || format('%s|Blocked attempts changed nothing to audit|%s entries', n = 0, n);

    select count(*) into n from public.audit_log
      where action = 'settings.cashapp_changed' and actor_id = t;
    res := res || format('%s|Changing Venmo/Apple Pay does not log a Cash App change|%s entries', n = 0, n);

    ok := not has_column_privilege('anon', 'public.business_settings', 'venmo_username', 'SELECT')
      and not has_column_privilege('anon', 'public.business_settings', 'applecash_phone', 'SELECT')
      and not has_table_privilege('authenticated', 'public.business_settings', 'INSERT')
      and not has_table_privilege('authenticated', 'public.business_settings', 'DELETE');
    res := res || format('%s|No logged-out read; no insert/delete for signed-in users|%s', ok, case when ok then 'none granted' else 'granted' end);

    -------------------------------------------------- undo everything
    raise exception 'payopt_tests_rollback';
  exception when raise_exception then
    if sqlerrm <> 'payopt_tests_rollback' then raise; end if;
  end;

  insert into payopt_results
  select u.ord,
         case when split_part(u.x, '|', 1) in ('t', 'true') then 'PASS' else 'FAIL' end,
         split_part(u.x, '|', 2),
         split_part(u.x, '|', 3)
  from unnest(res) with ordinality as u(x, ord);
end $$;

select result, test, detail from payopt_results order by n;
