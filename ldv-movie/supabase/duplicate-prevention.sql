-- LDV Movie: duplicate screener protection
-- Safe to run on the existing LDV-MOVIE Supabase project.

alter table public.film_submissions
  add column if not exists normalized_video_url text,
  add column if not exists duplicate_of uuid references public.film_submissions(id) on delete set null;

create or replace function public.ldv_normalize_video_url(p_url text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v text;
  m text[];
begin
  v := btrim(coalesce(p_url, ''));
  -- Remove URL fragments; retain query strings because some providers store
  -- the actual video identifier in query parameters (for example YouTube).
  v := regexp_replace(v, '#.*$', '');
  v := regexp_replace(v, '/+$', '');
  m := regexp_match(v, '^([A-Za-z][A-Za-z0-9+.-]*://)([^/]+)(.*)$');
  if m is not null then
    v := lower(m[1]) || lower(m[2]) || m[3];
  end if;
  return v;
end;
$$;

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
as $$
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
$$;

drop trigger if exists ldv_guard_duplicate_submission on public.film_submissions;
create trigger ldv_guard_duplicate_submission
before insert or update of video_url on public.film_submissions
for each row execute function public.ldv_guard_duplicate_submission();

comment on column public.film_submissions.normalized_video_url is
  'Canonicalized screener URL used for cross-account duplicate prevention.';
comment on column public.film_submissions.duplicate_of is
  'Primary submission ID when this row is a pre-existing duplicate; kept for audit history.';
