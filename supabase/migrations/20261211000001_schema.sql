-- HeyTanda: private, interest-free rotating savings groups ("tandas").
-- The app never holds money: every payment goes by CoDi from one member's bank
-- account straight to another member's bank account.
-- Clients only read (RLS). All writes go through the RPCs or the service role.

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (length(trim(full_name)) between 2 and 80),
  phone text not null check (phone ~ '^\+52[0-9]{10}$'),
  phone_verified_at timestamptz,
  created_at timestamptz not null default now()
);
-- One verified account per phone: leaving a debt behind and signing up again must not be free.
create unique index profiles_verified_phone on public.profiles (phone) where phone_verified_at is not null;

-- Where a member receives money. The full CLABE goes to Pey and is never stored here.
create table public.payout_accounts (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  pey_id text unique,
  holder_name text not null check (length(trim(holder_name)) between 1 and 255),
  clabe_last4 text not null check (clabe_last4 ~ '^[0-9]{4}$'),
  bank text,
  status text not null default 'pending' check (status in ('pending', 'processing', 'active', 'error')),
  error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'active' or pey_id is not null)
);
create index payout_accounts_profile on public.payout_accounts (profile_id, created_at desc);
create unique index payout_accounts_in_progress on public.payout_accounts (profile_id)
  where status in ('pending', 'processing');

create table public.networks (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 2 and 60),
  owner_id uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.network_members (
  network_id uuid not null references public.networks(id) on delete cascade,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  invited_by uuid references public.profiles(id) on delete set null,
  joined_at timestamptz not null default now(),
  primary key (network_id, profile_id)
);
create index network_members_profile on public.network_members (profile_id);

-- The only way into a network. There is no public directory.
create table public.network_invites (
  token text primary key default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  network_id uuid not null references public.networks(id) on delete cascade,
  created_by uuid not null references public.profiles(id) on delete cascade,
  uses_left int not null default 20 check (uses_left >= 0),
  expires_at timestamptz not null default now() + interval '7 days',
  created_at timestamptz not null default now()
);

create table public.tandas (
  id uuid primary key default gen_random_uuid(),
  network_id uuid not null references public.networks(id),
  organizer_id uuid not null references public.profiles(id),
  name text not null check (length(trim(name)) between 2 and 60),
  contribution_cents int not null check (contribution_cents >= 1),
  -- Even, because every round pays two members (see start_tanda).
  size int not null check (size between 4 and 20 and size % 2 = 0),
  frequency text not null check (frequency in ('weekly', 'biweekly', 'monthly')),
  start_date date not null,
  grace_days int not null default 7 check (grace_days between 1 and 15),
  status text not null default 'forming' check (status in ('forming', 'active', 'completed', 'cancelled')),
  created_at timestamptz not null default now()
);
create index tandas_network on public.tandas (network_id);

create table public.tanda_members (
  tanda_id uuid not null references public.tandas(id) on delete cascade,
  profile_id uuid not null references public.profiles(id),
  position int,
  status text not null default 'active' check (status in ('active', 'defaulted')),
  -- Consent to the rules: two halves, hold when late, shared coverage.
  terms_accepted_at timestamptz not null default now(),
  defaulted_at timestamptz,
  primary key (tanda_id, profile_id),
  unique (tanda_id, position)
);
create index tanda_members_profile on public.tanda_members (profile_id);

-- What one member must pay another.
--   contribution  the regular quota of a round
--   coverage      settles the gap left by a member who defaulted
--   recovery      what that member owes each person who absorbed the gap
create table public.payments (
  id uuid primary key default gen_random_uuid(),
  folio bigint generated always as identity unique,
  tanda_id uuid not null references public.tandas(id) on delete cascade,
  kind text not null default 'contribution' check (kind in ('contribution', 'coverage', 'recovery')),
  round int,
  payer_id uuid not null references public.profiles(id),
  payee_id uuid not null references public.profiles(id),
  amount_cents int not null check (amount_cents > 0),
  due_date date,
  status text not null default 'pending' check (status in ('pending', 'late', 'paid', 'cancelled')),
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  check (payer_id <> payee_id),
  check ((status = 'paid') = (paid_at is not null)),
  check ((kind = 'contribution') = (round is not null)),
  check ((kind = 'recovery') = (due_date is null))
);
create index payments_tanda on public.payments (tanda_id, round);
create index payments_payer_open on public.payments (payer_id) where status in ('pending', 'late');
create index payments_payee on public.payments (payee_id);

-- A CoDi message (QR or push) sent to collect a payment.
create table public.charges (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.payments(id) on delete cascade,
  payout_account_id uuid not null references public.payout_accounts(id),
  pey_id text unique,
  channel text not null check (channel in ('qr', 'push')),
  qr_content text,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index charges_payment on public.charges (payment_id, created_at desc);

-- Confirmed CoDi transfers. A QR can be paid twice: the second one is kept as a
-- surplus so the payee can return it; it never counts as another payment.
create table public.transfers (
  transaction_id text primary key,
  charge_id uuid not null references public.charges(id),
  amount_cents int not null check (amount_cents > 0),
  surplus boolean not null default false,
  created_at timestamptz not null default now()
);
