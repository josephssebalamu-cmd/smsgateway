create extension if not exists pgcrypto with schema extensions;

alter table public.users
  add column if not exists username text,
  add column if not exists password text;

-- Hash existing admin passwords once. Bcrypt strings are left unchanged.
update public.users
   set password = crypt(password, gen_salt('bf', 12))
 where role = 'admin'
   and password is not null
   and password !~ '^\$2[aby]\$[0-9]{2}\$[./A-Za-z0-9]{53}$';

create or replace function public.verify_admin_password(
  p_username text,
  p_password text
)
returns boolean
language sql
stable
security definer
set search_path = public, extensions
as $$
  select exists (
    select 1
    from public.users
    where role = 'admin'
      and lower(username) = lower(trim(p_username))
      and password is not null
      and password ~ '^\$2[aby]\$[0-9]{2}\$[./A-Za-z0-9]{53}$'
      and password = crypt(p_password, password)
  );
$$;

create or replace function public.set_admin_password(
  p_username text,
  p_password text
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if p_username is null or length(trim(p_username)) = 0 then
    raise exception 'Username is required';
  end if;
  if p_password is null or length(p_password) < 8 then
    raise exception 'Password must contain at least 8 characters';
  end if;

  update public.users
     set username = trim(p_username),
         password = crypt(p_password, gen_salt('bf', 12))
   where role = 'admin'
     and lower(username) = lower(trim(p_username));

  return found;
end;
$$;

revoke all on function public.verify_admin_password(text, text)
  from public;
grant execute on function public.verify_admin_password(text, text)
  to anon, authenticated;

revoke all on function public.set_admin_password(text, text)
  from public, anon, authenticated;
grant execute on function public.set_admin_password(text, text)
  to service_role;
