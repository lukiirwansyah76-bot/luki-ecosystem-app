-- LDV Movie database schema (Supabase / PostgreSQL)
-- Run in Supabase SQL Editor. Then create an Auth user for the owner and
-- insert that user's UUID into public.ldv_admins (instructions below).

create extension if not exists pgcrypto;

create table if not exists public.ldv_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.film_submissions (
  id uuid primary key default gen_random_uuid(),
  creator_name text not null check (char_length(creator_name) between 2 and 100),
  email text not null check (char_length(email) <= 150),
  title text not null check (char_length(title) between 1 and 150),
  category text not null,
  age_rating text not null,
  synopsis text not null check (char_length(synopsis) <= 1200),
  video_url text not null,
  poster_url text,
  rights_status text not null,
  license_type text not null,
  proof_url text,
  ownership_confirmed boolean not null default false,
  permission_confirmed boolean not null default false,
  contact_confirmed boolean not null default false,
  status text not null default 'pending' check (status in ('pending','in_review','approved','rejected')),
  admin_note text,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint submission_confirmations check (ownership_confirmed and permission_confirmed and contact_confirmed)
);

create table if not exists public.films (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category text not null,
  age_rating text not null,
  synopsis text not null default '',
  poster_url text,
  playback_url text not null,
  playback_type text not null default 'embed' check (playback_type in ('embed','file','external')),
  rights_verified boolean not null default false,
  rights_note text,
  is_published boolean not null default false,
  featured boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists film_submissions_status_created_idx
  on public.film_submissions(status, created_at desc);
create index if not exists films_published_category_idx
  on public.films(is_published, category);

alter table public.ldv_admins enable row level security;
alter table public.film_submissions enable row level security;
alter table public.films enable row level security;

-- SECURITY DEFINER avoids recursive RLS when checking the admin allowlist.
create or replace function public.is_ldv_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $func$
  select exists (select 1 from public.ldv_admins a where a.user_id = auth.uid());
$func$;
revoke all on function public.is_ldv_admin() from public;
grant execute on function public.is_ldv_admin() to authenticated;

-- Admin membership is never self-assignable from the browser.
drop policy if exists "Admins can read admin roster" on public.ldv_admins;
create policy "Admins can read admin roster" on public.ldv_admins
for select to authenticated using (public.is_ldv_admin());

drop policy if exists "Anyone can submit a film for review" on public.film_submissions;
create policy "Anyone can submit a film for review" on public.film_submissions
for insert to anon, authenticated with check (
  ownership_confirmed = true and permission_confirmed = true and contact_confirmed = true
);

drop policy if exists "Admins can read submissions" on public.film_submissions;
create policy "Admins can read submissions" on public.film_submissions
for select to authenticated using (
  public.is_ldv_admin()
);

drop policy if exists "Admins can review submissions" on public.film_submissions;
create policy "Admins can review submissions" on public.film_submissions
for update to authenticated using (
  public.is_ldv_admin()
) with check (
  public.is_ldv_admin()
);

drop policy if exists "Published films are public" on public.films;
create policy "Published films are public" on public.films
for select to anon, authenticated using (is_published = true);

drop policy if exists "Admins can manage all films" on public.films;
create policy "Admins can manage all films" on public.films
for all to authenticated using (
  public.is_ldv_admin()
) with check (
  public.is_ldv_admin()
);

-- Public bucket for promotional poster images only (never store film videos here).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('ldv-posters', 'ldv-posters', true, 5242880,
        array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "Public can view LDV posters" on storage.objects;
create policy "Public can view LDV posters" on storage.objects
for select to anon, authenticated using (bucket_id = 'ldv-posters');

drop policy if exists "LDV admins upload posters" on storage.objects;
create policy "LDV admins upload posters" on storage.objects
for insert to authenticated with check (
  bucket_id = 'ldv-posters' and public.is_ldv_admin()
);
drop policy if exists "LDV admins update posters" on storage.objects;
create policy "LDV admins update posters" on storage.objects
for update to authenticated using (
  bucket_id = 'ldv-posters' and public.is_ldv_admin()
) with check (bucket_id = 'ldv-posters' and public.is_ldv_admin());
drop policy if exists "LDV admins delete posters" on storage.objects;
create policy "LDV admins delete posters" on storage.objects
for delete to authenticated using (
  bucket_id = 'ldv-posters' and public.is_ldv_admin()
);

-- Optional private storage bucket for licensed video files.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('ldv-films', 'ldv-films', false, 2147483648,
        array['video/mp4','video/webm','video/quicktime'])
on conflict (id) do nothing;

drop policy if exists "LDV admins upload film files" on storage.objects;
create policy "LDV admins upload film files" on storage.objects
for insert to authenticated with check (
  bucket_id = 'ldv-films' and exists (
    select 1 from public.ldv_admins a where a.user_id = auth.uid()
  )
);
drop policy if exists "LDV admins read film files" on storage.objects;
create policy "LDV admins read film files" on storage.objects
for select to authenticated using (
  bucket_id = 'ldv-films' and exists (
    select 1 from public.ldv_admins a where a.user_id = auth.uid()
  )
);
drop policy if exists "LDV admins update film files" on storage.objects;
create policy "LDV admins update film files" on storage.objects
for update to authenticated using (
  bucket_id = 'ldv-films' and exists (
    select 1 from public.ldv_admins a where a.user_id = auth.uid()
  )
) with check (
  bucket_id = 'ldv-films' and exists (
    select 1 from public.ldv_admins a where a.user_id = auth.uid()
  )
);
drop policy if exists "LDV admins delete film files" on storage.objects;
create policy "LDV admins delete film files" on storage.objects
for delete to authenticated using (
  bucket_id = 'ldv-films' and exists (
    select 1 from public.ldv_admins a where a.user_id = auth.uid()
  )
);

-- After signing up the owner in Supabase Auth, run:
-- insert into public.ldv_admins (user_id) values ('PASTE_AUTH_USER_UUID_HERE');
