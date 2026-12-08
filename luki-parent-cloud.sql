-- LUKI DIGITAL VISION Parent Control Center cloud storage
-- Jalankan sekali di Supabase SQL Editor pada project WEB3 VISION / marketplace.
-- Tidak mengubah tabel marketplace yang sudah ada.

create table if not exists public.luki_parent_workspace (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  payload jsonb not null default '{"units":[],"projects":[],"tasks":[],"finance":[]}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.luki_parent_workspace enable row level security;

drop policy if exists "LUKI parent owner read" on public.luki_parent_workspace;
create policy "LUKI parent owner read"
on public.luki_parent_workspace
for select
to authenticated
using (
  owner_id = auth.uid()
  and (auth.jwt() ->> 'email') = 'lukiirwansyah76@gmail.com'
);

drop policy if exists "LUKI parent owner insert" on public.luki_parent_workspace;
create policy "LUKI parent owner insert"
on public.luki_parent_workspace
for insert
to authenticated
with check (
  owner_id = auth.uid()
  and (auth.jwt() ->> 'email') = 'lukiirwansyah76@gmail.com'
);

drop policy if exists "LUKI parent owner update" on public.luki_parent_workspace;
create policy "LUKI parent owner update"
on public.luki_parent_workspace
for update
to authenticated
using (
  owner_id = auth.uid()
  and (auth.jwt() ->> 'email') = 'lukiirwansyah76@gmail.com'
)
with check (
  owner_id = auth.uid()
  and (auth.jwt() ->> 'email') = 'lukiirwansyah76@gmail.com'
);

grant select, insert, update on public.luki_parent_workspace to authenticated;
revoke all on public.luki_parent_workspace from anon;
