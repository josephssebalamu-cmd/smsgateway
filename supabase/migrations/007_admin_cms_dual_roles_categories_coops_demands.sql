-- Admin CMS auth fields, dual-role support, dynamic categories, cooperatives, bulk demands.

alter table public.users
  add column if not exists username text,
  add column if not exists password text;

-- Allow admin/user roles in addition to legacy farmer/buyer values.
alter table public.users
  drop constraint if exists users_role_check;
alter table public.users
  add constraint users_role_check
    check (role in ('admin', 'user', 'farmer', 'buyer'));
alter table public.users
  alter column role set default 'user';

create unique index if not exists users_username_unique_idx
  on public.users (lower(username))
  where username is not null;

create table if not exists public.listing_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  requires_quantity boolean not null default true,
  requires_byproducts boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

insert into public.listing_categories (name, requires_quantity, requires_byproducts, sort_order)
values
  ('Crops', true, false, 1),
  ('Livestock', true, true, 2),
  ('Supplies & Tools', true, false, 3),
  ('Services', false, false, 4),
  ('Jobs', false, false, 5)
on conflict (name) do update
set requires_quantity = excluded.requires_quantity,
    requires_byproducts = excluded.requires_byproducts,
    sort_order = excluded.sort_order;

alter table public.products
  add column if not exists category_id uuid references public.listing_categories(id);

update public.products p
   set category_id = c.id
  from public.listing_categories c
 where p.category_id is null
   and lower(coalesce(p.category, '')) = lower(c.name);

create table if not exists public.cooperatives (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  district text,
  subcounty text,
  parish text,
  description text,
  contact_phone text,
  created_by_phone text,
  created_at timestamptz not null default now()
);

create table if not exists public.bulk_demands (
  id uuid primary key default gen_random_uuid(),
  buyer_phone text not null,
  product_name text not null,
  quantity numeric(12,2) not null,
  unit text not null,
  target_price numeric(12,2) not null,
  district text,
  status text not null default 'active'
    check (status in ('active', 'fulfilled', 'cancelled')),
  created_at timestamptz not null default now()
);

create index if not exists cooperatives_district_idx
  on public.cooperatives (district, created_at desc);
create index if not exists bulk_demands_status_created_idx
  on public.bulk_demands (status, created_at desc);
create index if not exists bulk_demands_product_idx
  on public.bulk_demands (status, product_name);

-- New registrations should default to dual-role marketplace users.
create or replace function public.register_lango_user(
  p_phone text,
  p_name text,
  p_pin_hash text,
  p_district text,
  p_subcounty text,
  p_ward text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_name is null or length(trim(p_name)) = 0 then
    raise exception 'Name is required';
  end if;
  if p_pin_hash is null or p_pin_hash !~ '^\$2[aby]\$[0-9]{2}\$[./A-Za-z0-9]{53}$' then
    raise exception 'Invalid PIN hash';
  end if;
  if p_district is null or p_subcounty is null or p_ward is null then
    raise exception 'Complete location is required';
  end if;

  insert into public.users (
    phone, name, role, pin, district, subcounty, ward
  ) values (
    p_phone, trim(p_name), 'user', p_pin_hash,
    p_district, p_subcounty, p_ward
  )
  on conflict (phone) do update
    set name = excluded.name,
        pin = excluded.pin,
        district = excluded.district,
        subcounty = excluded.subcounty,
        ward = excluded.ward,
        role = case
          when public.users.role = 'admin' then public.users.role
          else 'user'
        end;
end;
$$;

revoke all on function public.register_lango_user(text, text, text, text, text, text)
  from public, anon, authenticated;
grant execute on function public.register_lango_user(text, text, text, text, text, text)
  to service_role;
