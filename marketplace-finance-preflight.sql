-- LDV Marketplace finance migration preflight (READ ONLY).
-- Run this first in Supabase SQL Editor. It does not modify schema or data.

-- 1) Confirm required tables and columns exist. Compare the result with
-- the expected columns listed below before applying any migration.
select
  t.table_name,
  c.column_name,
  c.data_type,
  c.is_nullable
from information_schema.tables t
join information_schema.columns c
  on c.table_schema = t.table_schema
 and c.table_name = t.table_name
where t.table_schema = 'public'
  and t.table_type = 'BASE TABLE'
  and t.table_name in (
    'marketplace_profiles',
    'marketplace_products',
    'marketplace_order_records',
    'marketplace_finance_settings',
    'marketplace_finance_ledger',
    'marketplace_payout_requests'
  )
order by t.table_name, c.ordinal_position;

-- 2) Confirm which finance RPCs are currently installed.
select
  p.proname as function_name,
  pg_get_function_identity_arguments(p.oid) as arguments,
  pg_get_function_result(p.oid) as return_type,
  p.prosecdef as security_definer
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in (
    'marketplace_admin_list_payouts',
    'marketplace_admin_decide_payout',
    'marketplace_admin_set_commission',
    'marketplace_admin_finance_summary',
    'marketplace_admin_sync_financials',
    'marketplace_admin_confirm_payment',
    'marketplace_seller_finance_summary',
    'marketplace_seller_request_payout'
  )
order by p.proname, arguments;

-- 3) Check Row Level Security state for Marketplace financial/order tables.
select
  c.relname as table_name,
  c.relrowsecurity as rls_enabled,
  c.relforcerowsecurity as rls_forced
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind = 'r'
  and c.relname in (
    'marketplace_profiles',
    'marketplace_products',
    'marketplace_order_records',
    'marketplace_finance_settings',
    'marketplace_finance_ledger',
    'marketplace_payout_requests'
  )
order by c.relname;

-- 4) List existing policies on those tables for manual review.
select
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd,
  qual,
  with_check
from pg_policies
where schemaname = 'public'
  and tablename in (
    'marketplace_profiles',
    'marketplace_products',
    'marketplace_order_records',
    'marketplace_finance_settings',
    'marketplace_finance_ledger',
    'marketplace_payout_requests'
  )
order by tablename, policyname;

-- 5) Check whether the expected roles can execute the sensitive finance RPCs.
select
  p.proname as function_name,
  pg_get_function_identity_arguments(p.oid) as arguments,
  has_function_privilege('anon', p.oid, 'EXECUTE') as anon_can_execute,
  has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated_can_execute
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in (
    'marketplace_admin_finance_summary',
    'marketplace_admin_sync_financials',
    'marketplace_admin_confirm_payment',
    'marketplace_seller_finance_summary',
    'marketplace_seller_request_payout'
  )
order by p.proname, arguments;

-- 6) Only after confirming all three tables exist, inspect currency mix:
-- select 'marketplace_products' as source, coalesce(currency, '(NULL)') as currency, count(*) as rows
-- from public.marketplace_products group by currency
-- union all
-- select 'marketplace_order_records', coalesce(currency, '(NULL)'), count(*)
-- from public.marketplace_order_records group by currency
-- union all
-- select 'marketplace_finance_ledger', coalesce(currency, '(NULL)'), count(*)
-- from public.marketplace_finance_ledger group by currency
-- order by source, currency;


-- 6) Verify critical columns used by payment verification and ledger integrity.
select
  table_name,
  column_name,
  data_type,
  is_nullable
from information_schema.columns
where table_schema = 'public'
  and (
    (table_name = 'marketplace_order_records'
      and column_name in ('payment_reference', 'paid_at', 'commission_percent_snapshot'))
    or
    (table_name = 'marketplace_finance_ledger'
      and column_name in ('order_id', 'entry_type', 'currency'))
    or
    (table_name = 'marketplace_payout_requests'
      and column_name in ('seller_id', 'amount', 'payout_destination', 'status'))
  )
order by table_name, column_name;

-- 7) Confirm the ledger idempotency constraint exists before running finance sync.
select
  conname,
  pg_get_constraintdef(oid) as definition
from pg_constraint
where conrelid = to_regclass('public.marketplace_finance_ledger')
  and contype in ('u', 'p')
order by conname;

-- 8) Confirm the payout status constraint and allowed values.
select
  conname,
  pg_get_constraintdef(oid) as definition
from pg_constraint
where conrelid = to_regclass('public.marketplace_payout_requests')
  and contype = 'c'
order by conname;

-- Expected key columns:
-- marketplace_profiles(user_id, seller_status)
-- marketplace_products(currency)
-- marketplace_order_records(id, seller_id, total_amount, currency, status,
--   payment_status, commission_percent_snapshot)
-- marketplace_finance_settings(id, commission_percent)
-- marketplace_finance_ledger(order_id, seller_id, entry_type, amount, currency)
-- marketplace_payout_requests(seller_id, amount, status)
