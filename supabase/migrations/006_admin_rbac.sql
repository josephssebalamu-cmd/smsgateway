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

create table if not exists public.districts (
  id bigint generated always as identity primary key,
  name text not null unique,
  subregion text not null default 'Lango'
);

create table if not exists public.subcounties (
  id bigint generated always as identity primary key,
  district_id bigint not null references public.districts(id) on delete cascade,
  name text not null
);

create table if not exists public.wards (
  id bigint generated always as identity primary key,
  subcounty_id bigint not null references public.subcounties(id) on delete cascade,
  name text not null
);

insert into public.settings (key, value)
values
  ('platform_fee_percent', '0'),
  ('maintenance_mode', 'false')
on conflict (key) do nothing;
