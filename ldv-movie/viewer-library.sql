-- LDV Movie: cloud favorites and watch history
-- Run this script once in Supabase Dashboard > SQL Editor.
create table if not exists public.viewer_library (
  user_id uuid not null references auth.users(id) on delete cascade,
  item_type text not null check (item_type in ('favorite','history')),
  film_id text not null,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (user_id, item_type, film_id)
);

alter table public.viewer_library enable row level security;

drop policy if exists "Viewers read own library" on public.viewer_library;
create policy "Viewers read own library"
  on public.viewer_library for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "Viewers add own library items" on public.viewer_library;
create policy "Viewers add own library items"
  on public.viewer_library for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "Viewers update own library items" on public.viewer_library;
create policy "Viewers update own library items"
  on public.viewer_library for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Viewers delete own library items" on public.viewer_library;
create policy "Viewers delete own library items"
  on public.viewer_library for delete
  to authenticated
  using (auth.uid() = user_id);

grant select, insert, update, delete on public.viewer_library to authenticated;
