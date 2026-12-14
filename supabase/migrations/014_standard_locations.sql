-- Add canonical location tables if an existing database predates migration 006.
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

-- Copy existing Lango-prefixed location data into the canonical tables.
do $$
begin
  if to_regclass('public.lango_districts') is not null
     and to_regclass('public.lango_subcounties') is not null
     and to_regclass('public.lango_parishes') is not null then
    execute $copy$
      insert into public.districts (name, subregion)
      select distinct name, 'Lango'
      from public.lango_districts
      on conflict (name) do nothing
    $copy$;

    execute $copy$
      insert into public.subcounties (district_id, name)
      select district.id, subcounty.name
      from public.lango_subcounties subcounty
      join public.lango_districts old_district on old_district.id = subcounty.district_id
      join public.districts district on district.name = old_district.name
      where not exists (
        select 1
        from public.subcounties existing
        where existing.district_id = district.id
          and existing.name = subcounty.name
      )
    $copy$;

    execute $copy$
      insert into public.wards (subcounty_id, name)
      select subcounty.id, parish.name
      from public.lango_parishes parish
      join public.lango_subcounties old_subcounty on old_subcounty.id = parish.subcounty_id
      join public.lango_districts old_district on old_district.id = old_subcounty.district_id
      join public.districts district on district.name = old_district.name
      join public.subcounties subcounty
        on subcounty.district_id = district.id
       and subcounty.name = old_subcounty.name
      where not exists (
        select 1
        from public.wards existing
        where existing.subcounty_id = subcounty.id
          and existing.name = parish.name
      )
    $copy$;
  end if;
end;
$$;
