-- LDV Movie: deploy viewer review reports and admin moderation safely.
-- Idempotent; preserves all existing film_reviews rows.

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

revoke all on table public.film_review_reports from anon;
revoke delete, truncate, references, trigger on table public.film_review_reports from authenticated;
grant select, insert, update on table public.film_review_reports to authenticated;
