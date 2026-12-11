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
  rights_statement text,
  rights_statement_accepted boolean not null default false,
  rights_statement_accepted_at timestamptz,
  ownership_confirmed boolean not null default false,
  permission_confirmed boolean not null default false,
  contact_confirmed boolean not null default false,
  status text not null default 'pending' check (status in ('pending','in_review','approved','rejected')),
  admin_note text,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint submission_confirmations check (ownership_confirmed and permission_confirmed and contact_confirmed)
);

alter table public.film_submissions
  add column if not exists normalized_video_url text,
  add column if not exists duplicate_of uuid references public.film_submissions(id) on delete set null;

create or replace function public.ldv_normalize_video_url(p_url text)
returns text
language plpgsql
immutable
set search_path = ''
as $
declare
  v text;
  m text[];
begin
  v := btrim(coalesce(p_url, ''));
  -- Remove URL fragments; retain query strings because some providers store
  -- the actual video identifier in query parameters (for example YouTube).
  v := regexp_replace(v, '#.*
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
  and rights_statement_accepted = true
  and rights_statement is not null
  and char_length(btrim(rights_statement)) >= 80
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
, '');
  v := regexp_replace(v, '/+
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
, '');
  m := regexp_match(v, '^([A-Za-z][A-Za-z0-9+.-]*://)([^/]+)(.*)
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
);
  if m is not null then
    v := lower(m[1]) || lower(m[2]) || m[3];
  end if;
  return v;
end;
$;

update public.film_submissions
set normalized_video_url = public.ldv_normalize_video_url(video_url)
where normalized_video_url is distinct from public.ldv_normalize_video_url(video_url);

-- Preserve all existing submissions. Keep the oldest as the primary record
-- and mark later submissions with the same normalized screener as duplicates.
with ranked as (
  select id,
         first_value(id) over (
           partition by normalized_video_url
           order by created_at asc, id asc
         ) as primary_id,
         row_number() over (
           partition by normalized_video_url
           order by created_at asc, id asc
         ) as rn
  from public.film_submissions
  where normalized_video_url is not null
)
update public.film_submissions s
set duplicate_of = r.primary_id
from ranked r
where s.id = r.id
  and r.rn > 1
  and s.duplicate_of is null;

create unique index if not exists film_submissions_unique_primary_video
  on public.film_submissions(normalized_video_url)
  where normalized_video_url is not null and duplicate_of is null;

create or replace function public.ldv_guard_duplicate_submission()
returns trigger
language plpgsql
security definer
set search_path = ''
as $
begin
  new.normalized_video_url := public.ldv_normalize_video_url(new.video_url);

  if exists (
    select 1
    from public.film_submissions s
    where s.normalized_video_url = new.normalized_video_url
      and s.duplicate_of is null
      and s.id is distinct from new.id
  ) then
    raise exception using
      errcode = '23505',
      message = 'DUPLICATE_VIDEO_URL: Tautan video ini sudah pernah diajukan ke LDV Movie.';
  end if;

  return new;
end;
$;

drop trigger if exists ldv_guard_duplicate_submission on public.film_submissions;
create trigger ldv_guard_duplicate_submission
before insert or update of video_url on public.film_submissions
for each row execute function public.ldv_guard_duplicate_submission();

comment on column public.film_submissions.normalized_video_url is
  'Canonicalized screener URL used for cross-account duplicate prevention.';
comment on column public.film_submissions.duplicate_of is
  'Primary submission ID when this row is a pre-existing duplicate; kept for audit history.';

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


-- Viewer ratings and reviews. Apply this schema in the Supabase SQL Editor.
create table if not exists public.film_reviews (
  id uuid primary key default gen_random_uuid(),
  film_id uuid not null references public.films(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  review text not null check (char_length(btrim(review)) between 10 and 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint film_reviews_one_per_viewer unique (film_id, user_id)
);
create index if not exists film_reviews_film_created_idx
  on public.film_reviews(film_id, created_at desc);
alter table public.film_reviews enable row level security;
drop policy if exists "Public can read film reviews" on public.film_reviews;
create policy "Public can read film reviews" on public.film_reviews
  for select to anon, authenticated using (true);
drop policy if exists "Viewers can add their own film review" on public.film_reviews;
create policy "Viewers can add their own film review" on public.film_reviews
  for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "Viewers can edit their own film review" on public.film_reviews;
create policy "Viewers can edit their own film review" on public.film_reviews
  for update to authenticated using (auth.uid() = user_id)
  with check (auth.uid() = user_id);
drop policy if exists "Viewers can delete their own film review" on public.film_reviews;
create policy "Viewers can delete their own film review" on public.film_reviews
  for delete to authenticated using (auth.uid() = user_id);


-- Publication guard: prevent accidental publication before rights verification.
create or replace function public.ldv_guard_film_publication()
returns trigger language plpgsql set search_path = ''
as $$
begin
  if new.is_published and (
    not coalesce(new.rights_verified, false)
    or nullif(btrim(coalesce(new.rights_note, '')), '') is null
  ) then
    raise exception using errcode = '23514',
      message = 'LDV_RIGHTS_REQUIRED: Verifikasi hak tayang dan isi catatan hak sebelum menerbitkan film.';
  end if;
  if new.featured and not new.is_published then
    raise exception using errcode = '23514',
      message = 'LDV_FEATURED_MUST_BE_PUBLISHED: Film unggulan harus sudah diterbitkan.';
  end if;
  return new;
end;
$$;
drop trigger if exists ldv_guard_film_publication on public.films;
create trigger ldv_guard_film_publication
before insert or update of is_published, rights_verified, rights_note, featured
on public.films for each row execute function public.ldv_guard_film_publication();

-- Reviews are visible and writable only for published, rights-verified films.
drop policy if exists "Public can read film reviews" on public.film_reviews;
create policy "Public can read film reviews" on public.film_reviews
for select to anon, authenticated using (
  exists (select 1 from public.films f where f.id = film_reviews.film_id
    and f.is_published = true and f.rights_verified = true)
);
drop policy if exists "Viewers can add their own film review" on public.film_reviews;
create policy "Viewers can add their own film review" on public.film_reviews
for insert to authenticated with check (
  auth.uid() = user_id and exists (
    select 1 from public.films f where f.id = film_reviews.film_id
      and f.is_published = true and f.rights_verified = true
  )
);
drop policy if exists "Viewers can edit their own film review" on public.film_reviews;
create policy "Viewers can edit their own film review" on public.film_reviews
for update to authenticated using (auth.uid() = user_id)
with check (
  auth.uid() = user_id and exists (
    select 1 from public.films f where f.id = film_reviews.film_id
      and f.is_published = true and f.rights_verified = true
  )
);

create or replace function public.ldv_set_review_updated_at()
returns trigger language plpgsql set search_path = ''
as $$ begin new.updated_at = now(); return new; end; $$;
drop trigger if exists ldv_set_review_updated_at on public.film_reviews;
create trigger ldv_set_review_updated_at
before update on public.film_reviews
for each row execute function public.ldv_set_review_updated_at();


-- Review moderation and viewer reports.
alter table public.film_reviews
  add column if not exists is_hidden boolean not null default false;

drop policy if exists "Admins can moderate film reviews" on public.film_reviews;
create policy "Admins can moderate film reviews"
on public.film_reviews for update to authenticated
using (public.is_ldv_admin())
with check (public.is_ldv_admin());

create table if not exists public.film_review_reports (
  id uuid primary key default gen_random_uuid(),
  review_id uuid not null references public.film_reviews(id) on delete cascade,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reason text not null check (char_length(btrim(reason)) between 5 and 500),
  status text not null default 'open' check (status in ('open','resolved','dismissed')),
  admin_note text,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  unique (review_id, reporter_id)
);
create index if not exists film_review_reports_status_created_idx
  on public.film_review_reports(status, created_at desc);
alter table public.film_review_reports enable row level security;

drop policy if exists "Viewers can report reviews" on public.film_review_reports;
create policy "Viewers can report reviews"
on public.film_review_reports for insert to authenticated
with check (
  auth.uid() = reporter_id
  and exists (
    select 1 from public.film_reviews r
    where r.id = review_id and r.user_id <> auth.uid()
  )
);

drop policy if exists "Reporters can read their own reports" on public.film_review_reports;
create policy "Reporters can read their own reports"
on public.film_review_reports for select to authenticated
using (auth.uid() = reporter_id);

drop policy if exists "Admins can manage review reports" on public.film_review_reports;
create policy "Admins can manage review reports"
on public.film_review_reports for all to authenticated
using (public.is_ldv_admin())
with check (public.is_ldv_admin());


-- Creator account ownership and private submission tracking.
alter table public.film_submissions
  add column if not exists creator_user_id uuid references auth.users(id) on delete set null;

create index if not exists film_submissions_creator_created_idx
  on public.film_submissions(creator_user_id, created_at desc);

drop policy if exists "Anyone can submit a film for review" on public.film_submissions;
create policy "Signed-in creators can submit their own work"
on public.film_submissions
for insert to authenticated
with check (
  creator_user_id = auth.uid()
  and ownership_confirmed = true
  and permission_confirmed = true
  and contact_confirmed = true
  and rights_statement_accepted = true
  and rights_statement is not null
  and char_length(btrim(rights_statement)) >= 80
);

drop policy if exists "Creators can read their own submissions" on public.film_submissions;
create policy "Creators can read their own submissions"
on public.film_submissions
for select to authenticated
using (creator_user_id = auth.uid());


-- Secure two-way messages between a creator and LDV Movie admins.
create table if not exists public.film_submission_messages (
  id uuid primary key default gen_random_uuid(),
  submission_id uuid not null references public.film_submissions(id) on delete cascade,
  creator_user_id uuid not null references auth.users(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  sender_role text not null check (sender_role in ('creator','admin')),
  message text not null check (char_length(btrim(message)) between 1 and 3000),
  created_at timestamptz not null default now()
);
create index if not exists film_submission_messages_thread_idx
  on public.film_submission_messages(submission_id, created_at);

alter table public.film_submission_messages enable row level security;
drop policy if exists "Creators and admins can read submission messages" on public.film_submission_messages;
create policy "Creators and admins can read submission messages"
on public.film_submission_messages for select to authenticated
using (
  public.is_ldv_admin()
  or (creator_user_id = auth.uid() and exists (
    select 1 from public.film_submissions s
    where s.id = submission_id and s.creator_user_id = auth.uid()
  ))
);
drop policy if exists "Creators can send messages on own submissions" on public.film_submission_messages;
create policy "Creators can send messages on own submissions"
on public.film_submission_messages for insert to authenticated
with check (
  sender_role = 'creator'
  and sender_id = auth.uid()
  and creator_user_id = auth.uid()
  and exists (
    select 1 from public.film_submissions s
    where s.id = submission_id and s.creator_user_id = auth.uid()
  )
);
drop policy if exists "Admins can send messages" on public.film_submission_messages;
create policy "Admins can send messages"
on public.film_submission_messages for insert to authenticated
with check (
  sender_role = 'admin'
  and sender_id = auth.uid()
  and public.is_ldv_admin()
  and exists (
    select 1 from public.film_submissions s
    where s.id = submission_id and s.creator_user_id = creator_user_id
  )
);


-- In-app notifications for creators and admins.
create table if not exists public.ldv_notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references auth.users(id) on delete cascade,
  submission_id uuid references public.film_submissions(id) on delete cascade,
  event_type text not null check (event_type in ('status_changed','creator_message','admin_message')),
  title text not null,
  body text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists ldv_notifications_recipient_created_idx
  on public.ldv_notifications(recipient_id, created_at desc);
alter table public.ldv_notifications enable row level security;
drop policy if exists "Users read their own LDV notifications" on public.ldv_notifications;
create policy "Users read their own LDV notifications"
on public.ldv_notifications for select to authenticated
using (recipient_id = auth.uid());
drop policy if exists "Users mark their own LDV notifications read" on public.ldv_notifications;
create policy "Users mark their own LDV notifications read"
on public.ldv_notifications for update to authenticated
using (recipient_id = auth.uid())
with check (recipient_id = auth.uid());

create or replace function public.ldv_notify_submission_status()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status is distinct from old.status and new.creator_user_id is not null then
    insert into public.ldv_notifications(recipient_id,submission_id,event_type,title,body)
    values(new.creator_user_id,new.id,'status_changed','Status pengajuan diperbarui',
      'Pengajuan "' || new.title || '" kini berstatus: ' || new.status || '.');
  end if;
  return new;
end;
$$;
drop trigger if exists ldv_submission_status_notification on public.film_submissions;
create trigger ldv_submission_status_notification
after update of status on public.film_submissions
for each row execute function public.ldv_notify_submission_status();

create or replace function public.ldv_notify_submission_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_title text;
begin
  select title into v_title from public.film_submissions where id = new.submission_id;
  if new.sender_role = 'creator' then
    insert into public.ldv_notifications(recipient_id,submission_id,event_type,title,body)
    select user_id,new.submission_id,'creator_message','Pesan baru dari kreator',
      'Ada pesan baru terkait pengajuan "' || coalesce(v_title,'film') || '".'
    from public.ldv_admins
    where user_id <> new.sender_id;
  elsif new.sender_role = 'admin' then
    insert into public.ldv_notifications(recipient_id,submission_id,event_type,title,body)
    values(new.creator_user_id,new.submission_id,'admin_message','Balasan dari tim LDV Movie',
      'Tim membalas percakapan pengajuan "' || coalesce(v_title,'film') || '".');
  end if;
  return new;
end;
$$;
drop trigger if exists ldv_submission_message_notification on public.film_submission_messages;
create trigger ldv_submission_message_notification
after insert on public.film_submission_messages
for each row execute function public.ldv_notify_submission_message();


-- LDV Movie security hardening: keep privileged tables server-controlled.
-- Admin membership can only be changed through the Supabase SQL dashboard.
revoke all on table public.ldv_admins from anon, authenticated;
grant select on table public.ldv_admins to authenticated;

-- Messages are append-only from the application; no client-side edits/deletes.
revoke all on table public.film_submission_messages from anon;
revoke update, delete, truncate, references, trigger on table public.film_submission_messages from authenticated;
grant select, insert on table public.film_submission_messages to authenticated;

-- Notifications are created only by trusted database triggers.
-- A signed-in user can read their own rows and update only the read_at column.
revoke all on table public.ldv_notifications from anon;
revoke insert, delete, truncate, references, trigger on table public.ldv_notifications from authenticated;
revoke update on table public.ldv_notifications from authenticated;
grant select on table public.ldv_notifications to authenticated;
grant update (read_at) on table public.ldv_notifications to authenticated;

-- Submission creation and review require an authenticated account.
-- Row-level policies still decide which creator/admin can access each row.
revoke all on table public.film_submissions from anon;
grant select, insert, update on table public.film_submissions to authenticated;
revoke delete on table public.film_submissions from authenticated;

-- Never allow browser roles to add or remove admin identities.
