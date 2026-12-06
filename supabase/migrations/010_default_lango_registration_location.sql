-- Use Lango as the placeholder location when registration omits all location fields.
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
  if (p_district is null or p_subcounty is null or p_ward is null)
     and (p_district is not null or p_subcounty is not null or p_ward is not null) then
    raise exception 'Provide all location fields or leave them empty';
  end if;

  insert into public.users (
    phone, name, role, pin, district, subcounty, ward
  ) values (
    p_phone, trim(p_name), 'user', p_pin_hash,
    coalesce(nullif(trim(p_district), ''), 'Lango'),
    coalesce(nullif(trim(p_subcounty), ''), 'Lango'),
    coalesce(nullif(trim(p_ward), ''), 'Lango')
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
