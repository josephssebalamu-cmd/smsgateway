alter table public.users
  add column if not exists is_blocked boolean not null default false,
  add column if not exists blocked_at timestamptz,
  add column if not exists blocked_reason text;

alter table public.products
  add column if not exists is_blocked boolean not null default false,
  add column if not exists blocked_at timestamptz,
  add column if not exists blocked_reason text;

create table if not exists public.moderation_reports (
  id uuid primary key default gen_random_uuid(),
  target_type text not null check (target_type in ('item', 'account')),
  target_product_id uuid,
  target_phone text not null,
  reported_by_phone text not null,
  reason text not null check (length(trim(reason)) > 0),
  status text not null default 'open'
    check (status in ('open', 'dismissed', 'actioned')),
  action text,
  review_note text,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  constraint moderation_reports_target_check check (
    (target_type = 'item' and target_product_id is not null)
    or (target_type = 'account' and target_product_id is null)
  )
);

create index if not exists moderation_reports_status_created_idx
  on public.moderation_reports (status, created_at desc);

create index if not exists moderation_reports_target_phone_idx
  on public.moderation_reports (target_phone);

do $$
begin
  if exists (
    select 1
      from pg_publication
     where pubname = 'supabase_realtime'
  ) and not exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'moderation_reports'
  ) then
    alter publication supabase_realtime add table public.moderation_reports;
  end if;
end;
$$;
