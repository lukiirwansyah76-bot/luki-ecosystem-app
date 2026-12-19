-- LDV Marketplace: keep disabled-payment orders out of the paid ledger.
-- This does not enable checkout or connect a payment gateway.
-- Admin can verify only orders explicitly marked unpaid by a supported/manual flow.
-- Preserve the commission snapshot used by the finance ledger.

create or replace function public.marketplace_admin_confirm_payment(
  p_order_id uuid,
  p_reference text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.marketplace_order_records%rowtype;
  v_rate numeric(5,2);
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;

  if p_reference is null
     or length(trim(p_reference)) < 4
     or length(trim(p_reference)) > 200 then
    raise exception 'Referensi pembayaran wajib 4 sampai 200 karakter';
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

  return 'Pembayaran terverifikasi secara manual. Jalankan sinkronisasi keuangan.';
end;
$$;

revoke all on function public.marketplace_admin_confirm_payment(uuid,text) from public, anon;
grant execute on function public.marketplace_admin_confirm_payment(uuid,text) to authenticated;
