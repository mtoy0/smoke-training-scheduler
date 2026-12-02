-- =====================================================================
-- Business settings tests: Cash App link (ADR-025)
--
-- Run in the Supabase SQL Editor (choose "Run without RLS": the warning
-- is about this script's temp results table). Creates throwaway users,
-- changes the setting, then ROLLS EVERYTHING BACK (the real $Cashtag is
-- untouched). Expect every row to say PASS.
-- =====================================================================

create temp table if not exists settings_results (n int, result text, test text, detail text);
truncate settings_results;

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
      (c, 'st-c@test.invalid', '{"full_name":"Client C"}'),
      (t, 'st-t@test.invalid', '{"full_name":"Trainer T"}'),
      (o, 'st-o@test.invalid', '{"full_name":"Operator O"}');
    update public.profiles set role = 'trainer' where id = t;
    update public.profiles set role = 'operator' where id = o;
    update public.business_settings set cashapp_tag = '$StartTag1';

    ---------------------------------------------------- logged out (anon)
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
    ok := false; err := 'read allowed';
    begin perform cashapp_tag from public.business_settings;
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Logged-out visitor cannot read settings|%s', ok, err);

    ---------------------------------------------------- CLIENT
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    select cashapp_tag into v from public.business_settings;
    res := res || format('%s|Client can read the $Cashtag|%s', v = '$StartTag1', v);

    update public.business_settings set cashapp_tag = '$Thief1' where id;
    get diagnostics n = row_count;
    res := res || format('%s|Client cannot change the $Cashtag|%s rows changed', n = 0, n);

    ok := false; err := 'insert allowed';
    begin insert into public.business_settings (id, cashapp_tag) values (true, '$Thief1');
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Client cannot insert settings|%s', ok, err);

    ok := false; err := 'delete allowed';
    begin delete from public.business_settings where id;
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Client cannot delete settings|%s', ok, err);

    ---------------------------------------------------- OPERATOR (aal2)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', o, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    update public.business_settings set cashapp_tag = '$Thief2' where id;
    get diagnostics n = row_count;
    res := res || format('%s|Operator cannot change the $Cashtag|%s rows changed', n = 0, n);

    ---------------------------------------------------- TRAINER, password only (aal1)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    update public.business_settings set cashapp_tag = '$Thief3' where id;
    get diagnostics n = row_count;
    res := res || format('%s|Trainer without 2-step code cannot change the $Cashtag|%s rows changed', n = 0, n);

    ---------------------------------------------------- TRAINER (aal2)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    update public.business_settings set cashapp_tag = '$NewTag22' where id;
    get diagnostics n = row_count;
    select cashapp_tag into v from public.business_settings;
    res := res || format('%s|Trainer (2-step verified) can change the $Cashtag|%s', n = 1 and v = '$NewTag22', v);

    foreach bad in array array['NoDollar1', '$', '$123456', '$has space', '$a/../evil', 'javascript:alert(1)',
                               '$abcdefghijklmnopqrstu', '$tag?x=1', '$tag.com'] loop
      ok := false; err := 'accepted';
      begin update public.business_settings set cashapp_tag = bad where id;
      exception when check_violation then ok := true; err := 'rejected';
      end;
      res := res || format('%s|Bad $Cashtag rejected: %s|%s', ok, bad, err);
    end loop;

    update public.business_settings set cashapp_tag = null where id;
    select cashapp_tag into v from public.business_settings;
    res := res || format('%s|Trainer can clear the $Cashtag (hides the button)|%s', v is null, coalesce(v, 'null'));

    ok := false; err := 'second row allowed';
    begin insert into public.business_settings (id) values (false);
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Trainer cannot add a second settings row|%s', ok, err);

    ---------------------------------------------------- audit trail (admin)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', '', true);

    select count(*) into n from public.audit_log
      where action = 'settings.cashapp_changed' and actor_id = t and actor_role = 'trainer';
    res := res || format('%s|Each trainer change is in the audit log with who did it|%s entries', n = 2, n);

    select count(*) into n from public.audit_log
      where action = 'settings.cashapp_changed' and actor_id = t
        and details -> 'cashapp_tag' = '["$StartTag1", "$NewTag22"]'::jsonb;
    res := res || format('%s|Audit entry records old and new $Cashtag|%s', n = 1, n);

    select count(*) into n from public.audit_log
      where action = 'settings.cashapp_changed' and actor_id in (c, o);
    res := res || format('%s|Blocked attempts changed nothing to audit|%s entries', n = 0, n);

    ok := not has_table_privilege('authenticated', 'public.business_settings', 'INSERT')
      and not has_table_privilege('authenticated', 'public.business_settings', 'DELETE')
      and not has_table_privilege('anon', 'public.business_settings', 'INSERT')
      and not has_table_privilege('anon', 'public.business_settings', 'DELETE');
    res := res || format('%s|No API role has insert or delete permission|%s', ok, case when ok then 'none granted' else 'granted' end);

    ok := false; err := 'second row allowed';
    begin insert into public.business_settings (id) values (false);
    exception when others then ok := true; err := sqlerrm; end;
    res := res || format('%s|Even the admin cannot add a second settings row|%s', ok, err);

    -------------------------------------------------- undo everything
    raise exception 'settings_tests_rollback';
  exception when raise_exception then
    if sqlerrm <> 'settings_tests_rollback' then raise; end if;
  end;

  insert into settings_results
  select u.ord,
         case when split_part(u.x, '|', 1) in ('t', 'true') then 'PASS' else 'FAIL' end,
         split_part(u.x, '|', 2),
         split_part(u.x, '|', 3)
  from unnest(res) with ordinality as u(x, ord);
end $$;

select result, test, detail from settings_results order by n;
