-- LUKI DIGITAL MARKETPLACE: Finance Security Hardening
-- 1. Simpan persentase komisi saat pembayaran diverifikasi.
-- 2. Kunci profil penjual selama pemeriksaan saldo pencairan.
-- 3. Tolak verifikasi untuk pembayaran yang belum diaktifkan.

alter table public.marketplace_order_records
  add column if not exists commission_percent_snapshot numeric(5,2)
  check (commission_percent_snapshot between 0 and 100);

create or replace function public.marketplace_admin_confirm_payment(
  p_order_id uuid,
  p_reference text
)
returns text
language plpgsql security definer set search_path = ''
as $$
declare
  v_order public.marketplace_order_records%rowtype;
  v_rate numeric(5,2);
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;

  if p_reference is null or length(trim(p_reference)) < 4
     or length(trim(p_reference)) > 160 then
    raise exception 'Referensi pembayaran wajib 4 sampai 160 karakter';
  end if;

  select * into v_order
  from public.marketplace_order_records
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Pesanan tidak ditemukan';
  end if;

  if v_order.status <> 'completed' then
    raise exception 'Pesanan harus selesai sebelum pembayaran diverifikasi';
  end if;

  if v_order.payment_status <> 'unpaid' then
    raise exception 'Verifikasi ditolak: pembayaran belum diaktifkan atau sudah diproses';
  end if;

  select commission_percent into v_rate
  from public.marketplace_finance_settings
  where id = true;

  if v_rate is null then
    raise exception 'Pengaturan komisi belum tersedia';
  end if;

  update public.marketplace_order_records
  set payment_status = 'paid',
      payment_reference = trim(p_reference),
      paid_at = now(),
      commission_percent_snapshot = v_rate,
      updated_at = now()
  where id = p_order_id;

  return 'Pembayaran terverifikasi. Persentase komisi telah dikunci.';
end;
$$;

create or replace function public.marketplace_admin_sync_financials()
returns integer
language plpgsql security definer set search_path = ''
as $$
declare
  v_rate numeric(5,2);
  v_count integer := 0;
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;

  select commission_percent into v_rate
  from public.marketplace_finance_settings
  where id = true;

  if v_rate is null then
    raise exception 'Pengaturan komisi belum tersedia';
  end if;

  insert into public.marketplace_finance_ledger
    (order_id, seller_id, entry_type, amount, currency)
  select o.id, o.seller_id, 'platform_commission',
         round(o.total_amount * coalesce(o.commission_percent_snapshot,v_rate) / 100, 2),
         o.currency
  from public.marketplace_order_records o
  where o.status = 'completed' and o.payment_status = 'paid'
  on conflict (order_id, entry_type) do nothing;

  insert into public.marketplace_finance_ledger
    (order_id, seller_id, entry_type, amount, currency)
  select o.id, o.seller_id, 'seller_credit',
         o.total_amount - round(o.total_amount * coalesce(o.commission_percent_snapshot,v_rate) / 100, 2),
         o.currency
  from public.marketplace_order_records o
  where o.status = 'completed' and o.payment_status = 'paid'
  on conflict (order_id, entry_type) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

create or replace function public.marketplace_seller_request_payout(
  p_amount numeric,
  p_destination text
)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_seller uuid := auth.uid();
  v_profile uuid;
  v_available numeric(14,2);
  v_id uuid;
begin
  if v_seller is null then
    raise exception 'Login diperlukan';
  end if;

  if p_amount is null or p_amount <= 0 or p_amount <> trunc(p_amount) then
    raise exception 'Nominal pencairan harus berupa Rupiah bulat yang valid';
  end if;

  if p_destination is null
     or length(trim(p_destination)) < 4
     or length(trim(p_destination)) > 200 then
    raise exception 'Tujuan pencairan wajib 4 sampai 200 karakter';
  end if;

  -- Mengunci baris profil agar permintaan bersamaan dari penjual
  -- yang sama tidak dapat memakai saldo yang sama dua kali.
  select user_id into v_profile
  from public.marketplace_profiles
  where user_id = v_seller
    and seller_status = 'approved'
  for update;

  if not found then
    raise exception 'Akun penjual belum disetujui';
  end if;

  select
    coalesce((select sum(amount)
      from public.marketplace_finance_ledger
      where seller_id = v_seller and entry_type = 'seller_credit'),0)
    -
    coalesce((select sum(amount)
      from public.marketplace_payout_requests
      where seller_id = v_seller and status in ('pending','approved','paid')),0)
  into v_available;

  if p_amount > v_available then
    raise exception 'Saldo tersedia tidak mencukupi';
  end if;

  insert into public.marketplace_payout_requests
    (seller_id, amount, payout_destination)
  values (v_seller, p_amount, trim(p_destination))
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public.marketplace_admin_confirm_payment(uuid,text) from public, anon;
revoke all on function public.marketplace_admin_sync_financials() from public, anon;
revoke all on function public.marketplace_seller_request_payout(numeric,text) from public, anon;

grant execute on function public.marketplace_admin_confirm_payment(uuid,text) to authenticated;
grant execute on function public.marketplace_admin_sync_financials() to authenticated;
grant execute on function public.marketplace_seller_request_payout(numeric,text) to authenticated;
