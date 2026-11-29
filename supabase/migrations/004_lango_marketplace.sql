alter table public.users
  add column if not exists district text,
  add column if not exists subcounty text,
  add column if not exists ward text;

alter table public.sessions
  add column if not exists updated_at timestamptz not null default now();

create extension if not exists pgcrypto with schema extensions;

alter table public.users
  alter column pin type text using pin::text;

update public.users
   set pin = crypt(pin, gen_salt('bf', 12))
 where pin ~ '^[0-9]{4}$';

alter table public.products
  add column if not exists category text not null default 'Crops',
  add column if not exists byproducts text,
  add column if not exists unit text not null default 'KG',
  add column if not exists ward text,
  add column if not exists subcounty text,
  add column if not exists district text;

alter table public.incoming_sms
  add column if not exists gateway_phone text;

alter table public.outbound_sms
  add column if not exists gateway_phone text;

create or replace function public.hash_market_pin(p_pin text)
returns text
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if p_pin is null or p_pin !~ '^[0-9]{4}$' then
    raise exception 'PIN must contain exactly four digits';
  end if;
  return crypt(p_pin, gen_salt('bf', 12));
end;
$$;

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
    p_phone, trim(p_name), 'farmer', p_pin_hash,
    p_district, p_subcounty, p_ward
  );
end;
$$;

revoke all on function public.hash_market_pin(text)
  from public, anon, authenticated;
grant execute on function public.hash_market_pin(text)
  to service_role;

revoke all on function public.register_lango_user(text, text, text, text, text, text)
  from public, anon, authenticated;
grant execute on function public.register_lango_user(text, text, text, text, text, text)
  to service_role;
