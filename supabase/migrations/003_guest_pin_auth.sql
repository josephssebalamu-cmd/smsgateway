-- Guest sessions must exist before a users row is created.
alter table public.sessions
  drop constraint if exists sessions_phone_fkey;

delete from public.sessions;

alter table public.users
  add column if not exists pin text;

create extension if not exists pgcrypto with schema extensions;

create or replace function public.register_market_user(
  p_phone text,
  p_name text,
  p_pin text
)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if p_name is null or length(trim(p_name)) = 0 then
    raise exception 'Name is required';
  end if;
  if p_pin is null or p_pin !~ '^[0-9]{4}$' then
    raise exception 'PIN must contain exactly four digits';
  end if;

  insert into public.users (phone, name, role, pin)
  values (p_phone, trim(p_name), 'farmer', crypt(p_pin, gen_salt('bf', 12)));
end;
$$;

create or replace function public.set_market_pin(p_phone text, p_pin text)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if p_pin is null or p_pin !~ '^[0-9]{4}$' then
    raise exception 'PIN must contain exactly four digits';
  end if;

  update public.users
     set pin = crypt(p_pin, gen_salt('bf', 12))
   where phone = p_phone
     and pin is null;

  if not found then
    raise exception 'User does not exist or already has a PIN';
  end if;
end;
$$;

create or replace function public.verify_market_pin(p_phone text, p_pin text)
returns boolean
language sql
stable
security definer
set search_path = public, extensions
as $$
  select case
    when user_row.pin is null then null
    else user_row.pin = crypt(p_pin, user_row.pin)
  end
  from public.users as user_row
  where user_row.phone = p_phone;
$$;

revoke all on function public.register_market_user(text, text, text)
  from public, anon, authenticated;
grant execute on function public.register_market_user(text, text, text)
  to service_role;

revoke all on function public.set_market_pin(text, text)
  from public, anon, authenticated;
grant execute on function public.set_market_pin(text, text)
  to service_role;

revoke all on function public.verify_market_pin(text, text)
  from public, anon, authenticated;
grant execute on function public.verify_market_pin(text, text)
  to service_role;
