
-- LUKI DIGITAL MARKETPLACE: pencatatan pesanan tanpa pembayaran
create table if not exists public.marketplace_order_records (
  id uuid primary key default gen_random_uuid(),
  checkout_id uuid not null,
  buyer_id uuid not null references auth.users(id) on delete restrict,
  seller_id uuid not null references public.marketplace_profiles(user_id) on delete restrict,
  product_id uuid references public.marketplace_products(id) on delete set null,
  product_title text not null,
  product_type text not null,
  quantity integer not null check (quantity between 1 and 100),
  unit_price numeric(14,2) not null check (unit_price >= 0),
  currency text not null default 'IDR',
  total_amount numeric(14,2) not null check (total_amount >= 0),
  status text not null default 'pending'
    check (status in ('pending','accepted','processing','completed','cancelled')),
  payment_status text not null default 'not_enabled'
    check (payment_status in ('not_enabled','unpaid','paid','refunded')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists marketplace_order_records_buyer_idx
  on public.marketplace_order_records(buyer_id, created_at desc);
create index if not exists marketplace_order_records_seller_idx
  on public.marketplace_order_records(seller_id, created_at desc);
create index if not exists marketplace_order_records_checkout_idx
  on public.marketplace_order_records(checkout_id);

alter table public.marketplace_order_records enable row level security;

drop policy if exists "Order participants can read marketplace order records"
  on public.marketplace_order_records;
create policy "Order participants can read marketplace order records"
  on public.marketplace_order_records for select to authenticated
  using (buyer_id = (select auth.uid()) or seller_id = (select auth.uid()));

revoke all on public.marketplace_order_records from anon, authenticated;
grant select on public.marketplace_order_records to authenticated;

create or replace function public.marketplace_create_orders(p_items jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_buyer uuid := auth.uid();
  v_checkout uuid := gen_random_uuid();
  v_item jsonb;
  v_product_id uuid;
  v_quantity integer;
  v_seller uuid;
  v_title text;
  v_type text;
  v_price numeric(14,2);
  v_currency text;
begin
  if v_buyer is null then
    raise exception 'Silakan login untuk membuat pesanan';
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) < 1
     or jsonb_array_length(p_items) > 20 then
    raise exception 'Keranjang harus berisi 1 sampai 20 produk';
  end if;

  for v_item in select value from jsonb_array_elements(p_items)
  loop
    v_product_id := (v_item->>'product_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;

    if v_quantity is null or v_quantity < 1 or v_quantity > 100 then
      raise exception 'Jumlah produk tidak valid';
    end if;

    select p.seller_id, p.title, p.product_type,
           p.price::numeric(14,2), coalesce(p.currency,'IDR')
      into v_seller, v_title, v_type, v_price, v_currency
    from public.marketplace_products p
    join public.marketplace_profiles s on s.user_id = p.seller_id
    where p.id = v_product_id
      and p.status = 'active'
      and s.seller_status = 'approved'
    for share of p;

    if not found then
      raise exception 'Produk tidak ditemukan atau tidak lagi tersedia';
    end if;
    if v_seller = v_buyer then
      raise exception 'Kamu tidak dapat memesan produk milik sendiri';
    end if;

    insert into public.marketplace_order_records (
      checkout_id, buyer_id, seller_id, product_id, product_title,
      product_type, quantity, unit_price, currency, total_amount,
      status, payment_status
    ) values (
      v_checkout, v_buyer, v_seller, v_product_id, v_title,
      v_type, v_quantity, v_price, v_currency, v_price * v_quantity,
      'pending', 'not_enabled'
    );
  end loop;

  return v_checkout;
end;
$$;

create or replace function public.marketplace_seller_update_order_status(
  p_order_id uuid,
  p_decision text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.marketplace_order_records%rowtype;
  v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'Login diperlukan'; end if;
  if p_decision not in ('accepted','processing','completed','cancelled') then
    raise exception 'Status pesanan tidak valid';
  end if;

  select * into v_order
  from public.marketplace_order_records
  where id = p_order_id and seller_id = v_user
  for update;

  if not found then raise exception 'Pesanan tidak ditemukan'; end if;

  if not (
    (v_order.status = 'pending' and p_decision in ('accepted','cancelled'))
    or (v_order.status = 'accepted' and p_decision in ('processing','cancelled'))
    or (v_order.status = 'processing' and p_decision in ('completed','cancelled'))
  ) then
    raise exception 'Perubahan status tidak diizinkan dari status saat ini';
  end if;

  update public.marketplace_order_records
  set status = p_decision, updated_at = now()
  where id = p_order_id;

  return 'Status pesanan diperbarui: ' || p_decision;
end;
$$;

revoke all on function public.marketplace_create_orders(jsonb) from public, anon;
revoke all on function public.marketplace_seller_update_order_status(uuid,text) from public, anon;
grant execute on function public.marketplace_create_orders(jsonb) to authenticated;
grant execute on function public.marketplace_seller_update_order_status(uuid,text) to authenticated;
