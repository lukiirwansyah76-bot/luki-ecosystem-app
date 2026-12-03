-- LUKI DIGITAL MARKETPLACE: Finance Engine
-- Komisi 5%, bagian penjual 95%.
-- Saldo hanya dibuat dari pesanan completed + pembayaran terverifikasi.

create table if not exists public.marketplace_finance_settings (
  id boolean primary key default true check (id),
  commission_percent numeric(5,2) not null default 5.00
    check (commission_percent >= 0 and commission_percent <= 100),
  updated_at timestamptz not null default now()
);

insert into public.marketplace_finance_settings(id, commission_percent)
values (true, 5.00)
on conflict (id) do nothing;

create table if not exists public.marketplace_finance_ledger (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.marketplace_order_records(id),
  seller_id uuid not null references public.marketplace_profiles(user_id),
  entry_type text not null check (entry_type in ('platform_commission','seller_credit')),
  amount numeric(14,2) not null check (amount >= 0),
  currency text not null default 'IDR',
  created_at timestamptz not null default now(),
  unique(order_id, entry_type)
);

create index if not exists marketplace_finance_ledger_seller_idx
on public.marketplace_finance_ledger(seller_id, created_at desc);

create table if not exists public.marketplace_payout_requests (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.marketplace_profiles(user_id),
  amount numeric(14,2) not null check (amount > 0),
  payout_destination text not null,
  status text not null default 'pending'
    check (status in ('pending','approved','paid','rejected')),
  admin_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.marketplace_order_records
  add column if not exists payment_reference text,
  add column if not exists paid_at timestamptz;

alter table public.marketplace_finance_settings enable row level security;
alter table public.marketplace_finance_ledger enable row level security;
alter table public.marketplace_payout_requests enable row level security;

drop policy if exists "Seller reads own finance ledger"
on public.marketplace_finance_ledger;
create policy "Seller reads own finance ledger"
on public.marketplace_finance_ledger for select to authenticated
using (seller_id = (select auth.uid()));

drop policy if exists "Seller reads own payout requests"
on public.marketplace_payout_requests;
create policy "Seller reads own payout requests"
on public.marketplace_payout_requests for select to authenticated
using (seller_id = (select auth.uid()));

revoke all on public.marketplace_finance_settings from public, anon, authenticated;
revoke all on public.marketplace_finance_ledger from public, anon, authenticated;
revoke all on public.marketplace_payout_requests from public, anon, authenticated;
grant select on public.marketplace_finance_ledger to authenticated;
grant select on public.marketplace_payout_requests to authenticated;

-- Admin mengubah persentase komisi.
create or replace function public.marketplace_admin_set_commission(p_percent numeric)
returns text
language plpgsql security definer set search_path = ''
as $$
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;
  if p_percent < 0 or p_percent > 100 then
    raise exception 'Komisi harus antara 0 sampai 100 persen';
  end if;
  update public.marketplace_finance_settings
  set commission_percent = p_percent, updated_at = now()
  where id = true;
  return 'Komisi platform diperbarui menjadi ' || p_percent || '%';
end;
$$;

-- Admin mengonfirmasi pembayaran berdasarkan bukti/reference yang diverifikasi.
create or replace function public.marketplace_admin_confirm_payment(
  p_order_id uuid,
  p_reference text
)
returns text
language plpgsql security definer set search_path = ''
as $$
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;
  if p_reference is null or length(trim(p_reference)) < 4 then
    raise exception 'Referensi pembayaran wajib diisi';
  end if;

  update public.marketplace_order_records
  set payment_status = 'paid',
      payment_reference = trim(p_reference),
      paid_at = now(),
      updated_at = now()
  where id = p_order_id
    and status = 'completed'
    and payment_status in ('not_enabled','unpaid');

  if not found then
    raise exception 'Pesanan tidak ditemukan, belum selesai, atau sudah dibayar';
  end if;
  return 'Pembayaran terverifikasi. Jalankan sinkronisasi keuangan.';
end;
$$;

-- Hanya pesanan completed dan paid yang masuk ke buku besar.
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
  from public.marketplace_finance_settings where id = true;

  insert into public.marketplace_finance_ledger
    (order_id, seller_id, entry_type, amount, currency)
  select o.id, o.seller_id, 'platform_commission',
         round(o.total_amount * v_rate / 100, 2), o.currency
  from public.marketplace_order_records o
  where o.status = 'completed' and o.payment_status = 'paid'
  on conflict (order_id, entry_type) do nothing;

  insert into public.marketplace_finance_ledger
    (order_id, seller_id, entry_type, amount, currency)
  select o.id, o.seller_id, 'seller_credit',
         o.total_amount - round(o.total_amount * v_rate / 100, 2), o.currency
  from public.marketplace_order_records o
  where o.status = 'completed' and o.payment_status = 'paid'
  on conflict (order_id, entry_type) do nothing;

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

-- Penjual melihat saldo tersedia dan dana yang sedang ditahan untuk pencairan.
create or replace function public.marketplace_seller_finance_summary()
returns table (
  total_earned numeric,
  payout_reserved numeric,
  available_balance numeric
)
language sql security definer set search_path = ''
as $$
  select
    coalesce((select sum(amount)
      from public.marketplace_finance_ledger
      where seller_id = auth.uid() and entry_type = 'seller_credit'),0),
    coalesce((select sum(amount)
      from public.marketplace_payout_requests
      where seller_id = auth.uid() and status in ('pending','approved')),0),
    coalesce((select sum(amount)
      from public.marketplace_finance_ledger
      where seller_id = auth.uid() and entry_type = 'seller_credit'),0)
    -
    coalesce((select sum(amount)
      from public.marketplace_payout_requests
      where seller_id = auth.uid() and status in ('pending','approved','paid')),0);
$$;

-- Permintaan pencairan hanya mencatat permohonan; tidak mentransfer uang.
create or replace function public.marketplace_seller_request_payout(
  p_amount numeric,
  p_destination text
)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_seller uuid := auth.uid();
  v_available numeric(14,2);
  v_id uuid;
begin
  if v_seller is null then raise exception 'Login diperlukan'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Nominal tidak valid'; end if;
  if p_destination is null or length(trim(p_destination)) < 4 then
    raise exception 'Tujuan pencairan wajib diisi';
  end if;

  select
    coalesce((select sum(amount) from public.marketplace_finance_ledger
      where seller_id = v_seller and entry_type = 'seller_credit'),0)
    -
    coalesce((select sum(amount) from public.marketplace_payout_requests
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

-- Admin melihat permintaan pencairan.
create or replace function public.marketplace_admin_list_payouts()
returns table (
  payout_id uuid, seller_id uuid, seller_email text,
  amount numeric, payout_destination text, status text,
  admin_note text, created_at timestamptz
)
language plpgsql security definer set search_path = ''
as $$
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;

  return query
  select p.id, p.seller_id, u.email::text, p.amount,
         p.payout_destination, p.status, p.admin_note, p.created_at
  from public.marketplace_payout_requests p
  left join auth.users u on u.id = p.seller_id
  order by p.created_at desc limit 500;
end;
$$;

-- Admin mengubah status permintaan; status paid hanya setelah transfer manual.
create or replace function public.marketplace_admin_decide_payout(
  p_payout_id uuid, p_decision text, p_note text default null
)
returns text
language plpgsql security definer set search_path = ''
as $$
declare
  v_status text;
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;
  if p_decision not in ('approved','rejected','paid') then
    raise exception 'Status pencairan tidak valid';
  end if;

  select status into v_status
  from public.marketplace_payout_requests
  where id = p_payout_id for update;

  if not found then raise exception 'Permintaan tidak ditemukan'; end if;
  if not (
    (v_status = 'pending' and p_decision in ('approved','rejected'))
    or (v_status = 'approved' and p_decision in ('paid','rejected'))
  ) then
    raise exception 'Perubahan status tidak diizinkan';
  end if;

  update public.marketplace_payout_requests
  set status = p_decision, admin_note = p_note, updated_at = now()
  where id = p_payout_id;

  return 'Status pencairan diperbarui: ' || p_decision;
end;
$$;

revoke all on function public.marketplace_admin_set_commission(numeric) from public, anon;
revoke all on function public.marketplace_admin_confirm_payment(uuid,text) from public, anon;
revoke all on function public.marketplace_admin_sync_financials() from public, anon;
revoke all on function public.marketplace_seller_finance_summary() from public, anon;
revoke all on function public.marketplace_seller_request_payout(numeric,text) from public, anon;
revoke all on function public.marketplace_admin_list_payouts() from public, anon;
revoke all on function public.marketplace_admin_decide_payout(uuid,text,text) from public, anon;

grant execute on function public.marketplace_admin_set_commission(numeric) to authenticated;
grant execute on function public.marketplace_admin_confirm_payment(uuid,text) to authenticated;
grant execute on function public.marketplace_admin_sync_financials() to authenticated;
grant execute on function public.marketplace_seller_finance_summary() to authenticated;
grant execute on function public.marketplace_seller_request_payout(numeric,text) to authenticated;
grant execute on function public.marketplace_admin_list_payouts() to authenticated;
grant execute on function public.marketplace_admin_decide_payout(uuid,text,text) to authenticated;
