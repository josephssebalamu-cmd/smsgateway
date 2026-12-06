create or replace function public.reset_market_pin(
  p_phone text,
  p_old_pin text,
  p_new_pin text
)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  current_hash text;
begin
  if p_old_pin is null or p_old_pin !~ '^[0-9]{4}$'
     or p_new_pin is null or p_new_pin !~ '^[0-9]{4}$' then
    raise exception 'PIN must contain exactly four digits';
  end if;
  if p_old_pin = p_new_pin then
    raise exception 'New PIN must be different';
  end if;

  select pin into current_hash
  from public.users
  where phone = p_phone;

  if current_hash is null or current_hash <> crypt(p_old_pin, current_hash) then
    raise exception 'Incorrect PIN';
  end if;

  update public.users
     set pin = crypt(p_new_pin, gen_salt('bf', 12))
   where phone = p_phone;
end;
$$;

revoke all on function public.reset_market_pin(text, text, text)
  from public, anon, authenticated;
grant execute on function public.reset_market_pin(text, text, text)
  to service_role;
