-- LDV Marketplace: prevent foreign-currency credits from inflating IDR seller balance.
-- Payout requests are stored as IDR amounts; therefore only IDR ledger credits
-- may contribute to the available balance. Other currencies remain in the ledger
-- and are intentionally excluded until currency-specific payout support exists.

create or replace function public.marketplace_seller_finance_summary()
returns table (
  total_earned numeric,
  payout_reserved numeric,
  available_balance numeric
)
language sql
security definer
set search_path = ''
as $$
  select
    coalesce((
      select sum(l.amount)
      from public.marketplace_finance_ledger l
      where l.seller_id = auth.uid()
        and l.entry_type = 'seller_credit'
        and l.currency = 'IDR'
    ), 0),
    coalesce((
      select sum(p.amount)
      from public.marketplace_payout_requests p
      where p.seller_id = auth.uid()
        and p.status in ('pending', 'approved')
    ), 0),
    coalesce((
      select sum(l.amount)
      from public.marketplace_finance_ledger l
      where l.seller_id = auth.uid()
        and l.entry_type = 'seller_credit'
        and l.currency = 'IDR'
    ), 0)
    -
    coalesce((
      select sum(p.amount)
      from public.marketplace_payout_requests p
      where p.seller_id = auth.uid()
        and p.status in ('pending', 'approved', 'paid')
    ), 0);
$$;

create or replace function public.marketplace_seller_request_payout(
  p_amount numeric,
  p_destination text
)
returns uuid
language plpgsql
security definer
set search_path = ''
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

  -- Serialize simultaneous payout requests from the same approved seller.
  select user_id into v_profile
  from public.marketplace_profiles
  where user_id = v_seller
    and seller_status = 'approved'
  for update;

  if not found then
    raise exception 'Akun penjual belum disetujui';
  end if;

  select
    coalesce((
      select sum(l.amount)
      from public.marketplace_finance_ledger l
      where l.seller_id = v_seller
        and l.entry_type = 'seller_credit'
        and l.currency = 'IDR'
    ), 0)
    -
    coalesce((
      select sum(p.amount)
      from public.marketplace_payout_requests p
      where p.seller_id = v_seller
        and p.status in ('pending', 'approved', 'paid')
    ), 0)
  into v_available;

  if p_amount > v_available then
    raise exception 'Saldo IDR tersedia tidak mencukupi';
  end if;

  insert into public.marketplace_payout_requests
    (seller_id, amount, payout_destination)
  values (v_seller, p_amount, trim(p_destination))
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public.marketplace_seller_finance_summary() from public, anon;
revoke all on function public.marketplace_seller_request_payout(numeric,text) from public, anon;
grant execute on function public.marketplace_seller_finance_summary() to authenticated;
grant execute on function public.marketplace_seller_request_payout(numeric,text) to authenticated;
