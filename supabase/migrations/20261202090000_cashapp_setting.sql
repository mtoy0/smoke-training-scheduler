-- =====================================================================
-- Migration: Cash App payment link (ADR-025)
--
-- One business setting: the trainer's $Cashtag. Clients see a
-- "Pay with Cash App" link on My bookings that opens cash.app/<tag>.
-- Paying in person still works; the trainer still marks bookings paid.
--
-- Why this needs care: whoever can change this value decides where
-- clients send money. So:
--   * Only the trainer WITH a two-step-verified session can change it
--     (private.is_trainer() requires aal2). Clients, the operator and a
--     trainer on password alone cannot.
--   * Every change is written to the audit log with old and new values
--     (a $Cashtag is the business's public handle, not client data).
--   * The format is checked in the database ($ + 1-20 letters/digits,
--     at least one letter), so nothing else can be turned into a link.
--   * One row only; no inserts or deletes through the API.
--   * Signed-in users can read it; logged-out visitors cannot.
--
-- The real $Cashtag is set after deploy (dashboard or SQL), not here,
-- so it isn't published in the repo.
-- =====================================================================

create table public.business_settings (
  id          boolean primary key default true check (id),   -- single row
  cashapp_tag text check (
    cashapp_tag is null
    or (cashapp_tag ~ '^\$[A-Za-z0-9]{1,20}$' and cashapp_tag ~ '[A-Za-z]')
  ),
  updated_at  timestamptz not null default now()
);

comment on table public.business_settings is
  'Single row of business settings. cashapp_tag: where clients are sent to pay (ADR-025). Trainer (aal2) only may change it; every change audited.';

insert into public.business_settings (id) values (true);

alter table public.business_settings enable row level security;
revoke all on table public.business_settings from anon, authenticated;

grant select (id, cashapp_tag) on table public.business_settings to authenticated;
grant update (cashapp_tag) on table public.business_settings to authenticated;

create policy "Signed-in users can read business settings"
  on public.business_settings for select to authenticated
  using (true);

create policy "Trainer (two-step verified) can change business settings"
  on public.business_settings for update to authenticated
  using ((select private.is_trainer()))
  with check ((select private.is_trainer()));

-- ---------- updated_at + audit -----------------------------------------
create or replace function private.business_settings_changed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.updated_at := now();
  if new.cashapp_tag is distinct from old.cashapp_tag then
    perform private.audit(
      'settings.cashapp_changed',
      null,
      jsonb_build_object('cashapp_tag', jsonb_build_array(old.cashapp_tag, new.cashapp_tag))
    );
  end if;
  return new;
end;
$$;
revoke all on function private.business_settings_changed() from public;

create trigger business_settings_changed
  before update on public.business_settings
  for each row execute function private.business_settings_changed();
