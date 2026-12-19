-- LDV Marketplace: keep disabled-payment orders out of the paid ledger.
-- This does not enable checkout or connect a payment gateway.
-- Admin can verify only orders explicitly marked unpaid by a supported/manual flow.

create or replace function public.marketplace_admin_confirm_payment(
  p_order_id uuid,
  p_reference text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwan@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;

  if p_reference is null
     or length(trim(p_reference)) < 4
     or length(trim(p_reference)) > 200 then
    raise exception 'Referensi pembayaran wajib 4 sampai 200 karakter';
  end if;

  update public.marketplace_order_records
  set payment_status = 'paid',
      payment_reference = trim(p_reference),
      paid_at = now(),
      updated_at = now()
  where id = p_order_id
    and status = 'completed'
    and payment_status = 'unpaid';

  if not found then
    raise exception 'Pesanan tidak ditemukan, belum selesai, belum berstatus unpaid, atau sudah dibayar';
  end if;

  return 'Pembayaran terverifikasi secara manual. Jalankan sinkronisasi keuangan.';
end;
$$;

revoke all on function public.marketplace_admin_confirm_payment(uuid,text) from public, anon;
grant execute on function public.marketplace_admin_confirm_payment(uuid,text) to authenticated;
