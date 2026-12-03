-- Admin Marketplace: akses dibatasi ke email pemilik platform.
create or replace function public.marketplace_admin_list_applications()
returns table (
  user_id uuid,
  business_name text,
  description text,
  contact_email text,
  status text,
  created_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;

  return query
  select a.user_id, a.business_name, a.description,
         a.contact_email, a.status, a.created_at
  from public.marketplace_seller_applications a
  order by a.created_at desc;
end;
$$;

create or replace function public.marketplace_admin_set_seller_status(
  p_user_id uuid,
  p_decision text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;

  if p_decision not in ('approved', 'rejected') then
    raise exception 'Keputusan tidak valid';
  end if;

  update public.marketplace_seller_applications
  set status = p_decision
  where user_id = p_user_id;

  if not found then
    raise exception 'Pengajuan tidak ditemukan';
  end if;

  update public.marketplace_profiles
  set seller_status = p_decision
  where user_id = p_user_id;

  return 'Status penjual berhasil diperbarui: ' || p_decision;
end;
$$;

revoke all on function public.marketplace_admin_list_applications() from public, anon;
revoke all on function public.marketplace_admin_set_seller_status(uuid,text) from public, anon;
grant execute on function public.marketplace_admin_list_applications() to authenticated;
grant execute on function public.marketplace_admin_set_seller_status(uuid,text) to authenticated;


-- Admin monitoring seluruh pesanan marketplace (read-only).
create or replace function public.marketplace_admin_list_orders()
returns table (
  order_id uuid,
  checkout_id uuid,
  buyer_id uuid,
  buyer_email text,
  seller_id uuid,
  seller_email text,
  product_title text,
  product_type text,
  quantity integer,
  unit_price numeric,
  total_amount numeric,
  currency text,
  status text,
  payment_status text,
  created_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;

  return query
  select o.id, o.checkout_id, o.buyer_id, bu.email::text,
         o.seller_id, su.email::text, o.product_title, o.product_type,
         o.quantity, o.unit_price, o.total_amount, o.currency,
         o.status, o.payment_status, o.created_at
  from public.marketplace_order_records o
  left join auth.users bu on bu.id = o.buyer_id
  left join auth.users su on su.id = o.seller_id
  order by o.created_at desc
  limit 500;
end;
$$;

revoke all on function public.marketplace_admin_list_orders() from public, anon;
grant execute on function public.marketplace_admin_list_orders() to authenticated;
