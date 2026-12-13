-- =====================================================================
-- Migration: Venmo and Apple Pay (Apple Cash) payment options (ADR-027)
--
-- Adds two settings next to the $Cashtag (ADR-025). On My bookings,
-- clients with an unpaid upcoming booking see every option the trainer
-- has turned on: Cash App, Venmo, Apple Pay, and cash at the session.
--
--   * venmo_username: stored WITHOUT the "@". Venmo's rule: 5-30
--     characters, letters, numbers, "-" and "_" only. The app builds
--     https://venmo.com/u/<username> from it and nothing else.
--   * applecash_phone: 10-digit US number, digits only (no "+1", no
--     dashes). Apple Cash is sent from the Messages app on an iPhone to
--     the phone number; the app shows the number and an sms: link that
--     opens Messages to it.
--
-- Same protections as the $Cashtag, because whoever changes these decides
-- where clients send money:
--   * only the trainer with a two-step-verified (aal2) session can change
--     them (existing policy on business_settings; column grants below)
--   * the format is checked in the database
--   * every change is audited with old and new values (these are the
--     business's public payment handles, not client data)
--   * signed-in users can read them; logged-out visitors cannot
--
-- The real handle and number are set after deploy from the Dashboard,
-- not here, so they aren't published in the public repo.
-- =====================================================================

alter table public.business_settings
  add column venmo_username text check (
    venmo_username is null or venmo_username ~ '^[A-Za-z0-9_-]{5,30}$'
  ),
  add column applecash_phone text check (
    applecash_phone is null or applecash_phone ~ '^[2-9][0-9]{2}[2-9][0-9]{6}$'
  );

comment on column public.business_settings.venmo_username is
  'Venmo username without the @ (ADR-027). Trainer (aal2) only; audited.';
comment on column public.business_settings.applecash_phone is
  '10-digit US phone number clients send Apple Cash to (ADR-027). Trainer (aal2) only; audited.';

-- Column grants add to the existing ones (cashapp_tag).
grant select (venmo_username, applecash_phone) on table public.business_settings to authenticated;
grant update (venmo_username, applecash_phone) on table public.business_settings to authenticated;

-- ---------- updated_at + audit (now covers all three) --------------------
create or replace function private.business_settings_changed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.updated_at := now();
  if new.cashapp_tag is distinct from old.cashapp_tag then
    perform private.audit('settings.cashapp_changed', null,
      jsonb_build_object('cashapp_tag', jsonb_build_array(old.cashapp_tag, new.cashapp_tag)));
  end if;
  if new.venmo_username is distinct from old.venmo_username then
    perform private.audit('settings.venmo_changed', null,
      jsonb_build_object('venmo_username', jsonb_build_array(old.venmo_username, new.venmo_username)));
  end if;
  if new.applecash_phone is distinct from old.applecash_phone then
    perform private.audit('settings.applecash_changed', null,
      jsonb_build_object('applecash_phone', jsonb_build_array(old.applecash_phone, new.applecash_phone)));
  end if;
  return new;
end;
$$;
