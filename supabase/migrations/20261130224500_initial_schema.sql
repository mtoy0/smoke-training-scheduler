-- =====================================================================
-- Migration: initial schema (Phase 1 — data model)
-- Tables: profiles, sessions, bookings
--
-- Security posture of this migration:
--   * RLS is enabled on every table with NO policies yet = deny by default.
--     Policies are added in Phase 3 (control #8).
--   * The API roles (anon, authenticated) get no table privileges yet.
--     Data API auto-expose is off; access is granted explicitly later.
--   * Data minimization (control #5): no health, injury, payment or
--     address data. Email lives in auth.users, not duplicated here.
--   * Roles are a server-side column, never read from user-editable
--     auth metadata (control #7).
-- =====================================================================

-- ---------- Types ----------------------------------------------------
create type public.app_role       as enum ('client', 'trainer', 'operator');
create type public.session_kind   as enum ('private', 'group');
create type public.session_status as enum ('scheduled', 'cancelled');
create type public.booking_status as enum ('booked', 'cancelled', 'attended', 'no_show');

-- ---------- profiles -------------------------------------------------
-- One row per signed-up user. Extends auth.users with the minimum the
-- trainer needs to run sessions.
create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  full_name   text not null
              check (char_length(full_name) between 1 and 100),
  phone       text
              check (phone ~ '^\+?[0-9 ()-]{7,20}$'),
  role        public.app_role not null default 'client',
  created_at  timestamptz not null default now()
);

comment on table  public.profiles      is 'App users. Minimum contact info only; no health or payment data (control #5).';
comment on column public.profiles.role is 'Set server-side only. Never copied from user-editable auth metadata (control #7).';

-- ---------- sessions -------------------------------------------------
-- A training slot on the trainer's calendar: private (1 seat) or group.
create table public.sessions (
  id          uuid primary key default gen_random_uuid(),
  title       text not null
              check (char_length(title) between 1 and 100),
  kind        public.session_kind not null,
  starts_at   timestamptz not null,
  ends_at     timestamptz not null,
  capacity    integer not null
              check (capacity between 1 and 50),
  status      public.session_status not null default 'scheduled',
  created_by  uuid references public.profiles (id) on delete set null,
  created_at  timestamptz not null default now(),

  constraint sessions_time_order       check (ends_at > starts_at),
  constraint sessions_private_capacity check (kind = 'group' or capacity = 1)
);

create index sessions_starts_at_idx on public.sessions (starts_at);

comment on table public.sessions is 'Training slots. Cancel (status) instead of deleting, so booking history stays consistent.';

-- ---------- bookings -------------------------------------------------
-- A client's seat in a session.
create table public.bookings (
  id            uuid primary key default gen_random_uuid(),
  session_id    uuid not null references public.sessions (id) on delete restrict,
  client_id     uuid not null references public.profiles (id) on delete cascade,
  status        public.booking_status not null default 'booked',
  created_at    timestamptz not null default now(),
  cancelled_at  timestamptz,

  constraint bookings_cancelled_at_matches_status
    check ((status = 'cancelled') = (cancelled_at is not null))
);

-- A client can hold only one active booking per session.
create unique index bookings_one_active_per_client
  on public.bookings (session_id, client_id)
  where status <> 'cancelled';

create index bookings_client_id_idx on public.bookings (client_id);

comment on table public.bookings is 'Seats in sessions. Seat limits are enforced by a locked booking function in Phase 4 (control #10).';

-- ---------- Row Level Security: deny by default ----------------------
alter table public.profiles enable row level security;
alter table public.sessions enable row level security;
alter table public.bookings enable row level security;

-- Belt and braces: the public API roles have no table access until
-- Phase 3 adds explicit grants + RLS policies.
revoke all on table public.profiles, public.sessions, public.bookings
  from anon, authenticated;
