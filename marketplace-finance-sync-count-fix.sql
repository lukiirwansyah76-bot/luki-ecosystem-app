-- LDV Marketplace: correct finance sync row count.
-- The previous function returned only the row count from the second INSERT.
-- This replacement returns the total number of ledger rows inserted by both INSERTs.
-- It preserves commission snapshots and remains admin-only.

create or replace function public.marketplace_admin_sync_financials()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rate numeric(5,2);
  v_count integer := 0;
  v_inserted integer := 0;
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

  get diagnostics v_inserted = row_count;
  v_count := v_count + v_inserted;

  insert into public.marketplace_finance_ledger
    (order_id, seller_id, entry_type, amount, currency)
  select o.id, o.seller_id, 'seller_credit',
         o.total_amount - round(o.total_amount * coalesce(o.commission_percent_snapshot,v_rate) / 100, 2),
         o.currency
  from public.marketplace_order_records o
  where o.status = 'completed' and o.payment_status = 'paid'
  on conflict (order_id, entry_type) do nothing;

  get diagnostics v_inserted = row_count;
  v_count := v_count + v_inserted;

  return v_count;
end;
$$;

revoke all on function public.marketplace_admin_sync_financials() from public, anon;
grant execute on function public.marketplace_admin_sync_financials() to authenticated;
