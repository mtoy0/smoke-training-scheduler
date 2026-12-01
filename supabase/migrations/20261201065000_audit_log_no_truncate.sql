-- =====================================================================
-- Migration: block TRUNCATE on the audit log (ADR-018 follow-up)
--
-- The append-only trigger runs per row, on UPDATE and DELETE. TRUNCATE
-- empties a table without firing row triggers, so a database admin could
-- still wipe the whole log in one statement. A statement-level trigger
-- closes that. Old entries are still removed by the retention job, which
-- uses DELETE (allowed only for entries older than 365 days).
-- =====================================================================

create or replace function private.audit_log_no_truncate()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'audit_log_is_append_only' using errcode = '42501';
end;
$$;

create trigger audit_log_no_truncate
  before truncate on public.audit_log
  for each statement execute function private.audit_log_no_truncate();
