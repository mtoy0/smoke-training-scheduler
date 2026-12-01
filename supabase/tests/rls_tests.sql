-- =====================================================================
-- RLS access-rule tests (Phase 3, control #8)
--
-- Run in the Supabase SQL Editor. Creates throwaway users, sessions and
-- bookings, tries allowed and forbidden actions AS each user, then ROLLS
-- EVERYTHING BACK. Nothing is left in the database.
--
-- Output: one row per test with PASS/FAIL. All rows should say PASS.
-- =====================================================================

create temp table if not exists rls_results (n int, result text, test text, detail text);
truncate rls_results;

do $$
declare
  res   text[] := '{}';
  a     uuid := gen_random_uuid();   -- client A
  b     uuid := gen_random_uuid();   -- client B
  t     uuid := gen_random_uuid();   -- trainer
  o     uuid := gen_random_uuid();   -- operator
  s_pub uuid;                        -- scheduled session (booked by A)
  s_pub2 uuid;                       -- scheduled session (booked by B)
  s_can uuid;                        -- cancelled session
  n     int;
  ok    boolean;
  err   text;
begin
  begin
    ---------------------------------------------------------------- setup
    insert into auth.users (id, email, raw_user_meta_data) values
      (a, 'rls-a@test.invalid', '{"full_name":"Client A"}'),
      (b, 'rls-b@test.invalid', '{"full_name":"Client B"}'),
      (t, 'rls-t@test.invalid', '{"full_name":"Trainer T"}'),
      (o, 'rls-o@test.invalid', '{"full_name":"Operator O"}');
    update public.profiles set role = 'trainer'  where id = t;
    update public.profiles set role = 'operator' where id = o;

    insert into public.sessions (title, starts_at, ends_at, capacity, created_by)
      values ('RLS slot 1', now() + interval '1 day', now() + interval '1 day 1 hour', 4, t)
      returning id into s_pub;
    insert into public.sessions (title, starts_at, ends_at, capacity, created_by)
      values ('RLS slot 2', now() + interval '1 day 2 hours', now() + interval '1 day 3 hours', 4, t)
      returning id into s_pub2;
    insert into public.sessions (title, starts_at, ends_at, capacity, status, created_by)
      values ('RLS cancelled', now() + interval '2 day', now() + interval '2 day 1 hour', 4, 'cancelled', t)
      returning id into s_can;
    insert into public.bookings (session_id, client_id) values (s_pub, a), (s_pub2, b);

    ---------------------------------------------------- as CLIENT A (aal1)
    perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    select count(*) into n from public.profiles;
    res := res || format('%s|Client A sees only their own profile|saw %s', n = 1, n);

    select count(*) into n from public.profiles where id = b;
    res := res || format('%s|Client A cannot read Client B''s profile|saw %s', n = 0, n);

    select count(*) into n from public.bookings;
    res := res || format('%s|Client A sees only their own booking|saw %s', n = 1, n);

    select count(*) into n from public.bookings where client_id = b;
    res := res || format('%s|Client A cannot read Client B''s booking|saw %s', n = 0, n);

    select count(*) into n from public.sessions where id in (s_pub, s_pub2, s_can);
    res := res || format('%s|Client A sees scheduled sessions only (not cancelled)|saw %s of 2', n = 2, n);

    update public.profiles set full_name = 'Client A Edited' where id = a;
    get diagnostics n = row_count;
    res := res || format('%s|Client A can edit their own name|updated %s', n = 1, n);

    update public.profiles set full_name = 'Hacked' where id = b;
    get diagnostics n = row_count;
    res := res || format('%s|Client A cannot edit Client B''s name|updated %s', n = 0, n);

    ok := false; err := 'no error';
    begin
      update public.profiles set role = 'trainer' where id = a;
    exception when insufficient_privilege then ok := true; err := sqlerrm;
    end;
    res := res || format('%s|Client A cannot make themselves trainer|%s', ok, err);

    ok := false; err := 'no error';
    begin
      insert into public.sessions (title, starts_at, ends_at, capacity, created_by)
        values ('Fake', now(), now() + interval '1 hour', 4, a);
    exception when insufficient_privilege then ok := true; err := sqlerrm;
    end;
    res := res || format('%s|Client A cannot create sessions|%s', ok, err);

    ok := false; err := 'no error';
    begin
      insert into public.bookings (session_id, client_id) values (s_can, a);
    exception when insufficient_privilege then ok := true; err := sqlerrm;
    end;
    res := res || format('%s|Client A cannot insert bookings directly (Phase 4 function only)|%s', ok, err);

    update public.bookings set status = 'attended' where client_id = a;
    get diagnostics n = row_count;
    res := res || format('%s|Client A cannot mark themselves attended|updated %s', n = 0, n);

    ok := false; err := 'no error';
    begin
      delete from public.bookings where client_id = a;
    exception when insufficient_privilege then ok := true; err := sqlerrm;
    end;
    res := res || format('%s|Client A cannot delete bookings|%s', ok, err);

    ------------------------------------------- as TRAINER, password only (aal1)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);

    select count(*) into n from public.profiles;
    res := res || format('%s|Trainer WITHOUT 2-step code sees only own profile|saw %s', n = 1, n);

    select count(*) into n from public.bookings;
    res := res || format('%s|Trainer WITHOUT 2-step code sees no bookings|saw %s', n = 0, n);

    ok := false; err := 'no error';
    begin
      insert into public.sessions (title, starts_at, ends_at, capacity, created_by)
        values ('Nope', now(), now() + interval '1 hour', 4, t);
    exception when insufficient_privilege then ok := true; err := sqlerrm;
    end;
    res := res || format('%s|Trainer WITHOUT 2-step code cannot create sessions|%s', ok, err);

    ------------------------------------------- as TRAINER, 2-step verified (aal2)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', t, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    select count(*) into n from public.profiles where id in (a, b, t, o);
    res := res || format('%s|Trainer WITH 2-step code sees all profiles|saw %s of 4', n = 4, n);

    select count(*) into n from public.bookings where session_id in (s_pub, s_pub2);
    res := res || format('%s|Trainer WITH 2-step code sees all bookings|saw %s of 2', n = 2, n);

    select count(*) into n from public.sessions where id in (s_pub, s_can);
    res := res || format('%s|Trainer sees scheduled and cancelled sessions|saw %s of 2', n = 2, n);

    ok := true; err := 'created';
    begin
      insert into public.sessions (title, starts_at, ends_at, capacity, created_by)
        values ('Trainer slot', now() + interval '3 day', now() + interval '3 day 1 hour', 4, t);
    exception when others then ok := false; err := sqlerrm;
    end;
    res := res || format('%s|Trainer can create a session|%s', ok, err);

    update public.bookings set status = 'attended' where client_id = a and session_id = s_pub;
    get diagnostics n = row_count;
    res := res || format('%s|Trainer can check a client in|updated %s', n = 1, n);

    ok := false; err := 'no error';
    begin
      update public.profiles set role = 'operator' where id = a;
    exception when insufficient_privilege then ok := true; err := sqlerrm;
    end;
    res := res || format('%s|Trainer cannot change anyone''s role via the API|%s', ok, err);

    ------------------------------------------- as OPERATOR (aal2)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('sub', o, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);

    select count(*) into n from public.profiles;
    res := res || format('%s|Operator sees only own profile (no client data)|saw %s', n = 1, n);

    select count(*) into n from public.bookings;
    res := res || format('%s|Operator sees no bookings|saw %s', n = 0, n);

    ------------------------------------------- as ANON (logged out)
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
    perform set_config('role', 'anon', true);

    ok := false; err := 'no error';
    begin
      select count(*) into n from public.sessions;
    exception when insufficient_privilege then ok := true; err := sqlerrm;
    end;
    res := res || format('%s|Logged-out visitor cannot read sessions|%s', ok, err);

    ok := false; err := 'no error';
    begin
      select count(*) into n from public.profiles;
    exception when insufficient_privilege then ok := true; err := sqlerrm;
    end;
    res := res || format('%s|Logged-out visitor cannot read profiles|%s', ok, err);

    -------------------------------------------------- undo everything
    raise exception 'rls_tests_rollback';
  exception when raise_exception then
    if sqlerrm <> 'rls_tests_rollback' then raise; end if;
  end;

  insert into rls_results
  select i,
         case when split_part(x, '|', 1) in ('t', 'true') then 'PASS' else 'FAIL' end,
         split_part(x, '|', 2),
         split_part(x, '|', 3)
  from unnest(res) with ordinality as u(x, i);
end $$;

select result, test, detail from rls_results order by n;
