-- LDV Marketplace: restore the admin finance summary RPC expected by admin.html.
-- Read-only aggregate; admin-only via JWT email check.

create or replace function public.marketplace_admin_finance_summary()
returns table (
  commission_percent numeric,
  platform_commission numeric,
  seller_earnings numeric,
  pending_payouts numeric,
  completed_payouts numeric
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
  select
    coalesce(s.commission_percent, 5.00)::numeric,
    coalesce((
      select sum(l.amount)
      from public.marketplace_finance_ledger l
      where l.entry_type = 'platform_commission' and l.currency = 'IDR'
    ), 0)::numeric,
    coalesce((
      select sum(l.amount)
      from public.marketplace_finance_ledger l
      where l.entry_type = 'seller_credit' and l.currency = 'IDR'
    ), 0)::numeric,
    coalesce((
      select sum(p.amount)
      from public.marketplace_payout_requests p
      where p.status in ('pending', 'approved')
    ), 0)::numeric,
    coalesce((
      select sum(p.amount)
      from public.marketplace_payout_requests p
      where p.status = 'paid'
    ), 0)::numeric
  from public.marketplace_finance_settings s
  where s.id = true;

  if not found then
    return query select 5.00::numeric, 0::numeric, 0::numeric, 0::numeric, 0::numeric;
  end if;
end;
$$;

revoke all on function public.marketplace_admin_finance_summary() from public, anon;
grant execute on function public.marketplace_admin_finance_summary() to authenticated;
