-- Privacy controls, contact requests, negotiation, and shopfront support.
alter table public.products
  add column if not exists show_seller_number boolean not null default true;

alter table public.orders
  add column if not exists request_type text not null default 'order',
  add column if not exists offered_price numeric(12,2),
  add column if not exists seller_phone text;

alter table public.orders
  alter column quantity_kg drop not null,
  alter column total_price drop not null;

alter table public.orders
  drop constraint if exists orders_status_check;

alter table public.orders
  add constraint orders_status_check
    check (
      status in (
        'pending',
        'paid',
        'negotiating',
        'accepted',
        'approved',
        'rejected',
        'sold',
        'cancelled'
      )
    );

alter table public.orders
  drop constraint if exists orders_request_type_check;

alter table public.orders
  add constraint orders_request_type_check
    check (request_type in ('order', 'request_contact', 'negotiate'));

create index if not exists orders_seller_status_idx
  on public.orders (seller_phone, status, created_at desc);

create index if not exists orders_buyer_status_idx
  on public.orders (buyer_phone, status, created_at desc);

-- Backfill seller_phone for existing rows where possible.
update public.orders o
   set seller_phone = p.farmer_phone
  from public.products p
 where o.product_id = p.id
   and o.seller_phone is null;
