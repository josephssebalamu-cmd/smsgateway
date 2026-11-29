-- Admin RBAC support tables for BUY FROM LANGO.

create table if not exists public.units (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.settings (
  key text primary key,
  value text not null,
  updated_at timestamptz not null default now()
);

create table if not exists public.lango_districts (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.lango_subcounties (
  id uuid primary key default gen_random_uuid(),
  district_id uuid not null references public.lango_districts(id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.lango_parishes (
  id uuid primary key default gen_random_uuid(),
  subcounty_id uuid not null references public.lango_subcounties(id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now()
);

insert into public.settings (key, value)
values
  ('platform_fee_percent', '0'),
  ('maintenance_mode', 'false')
on conflict (key) do nothing;
