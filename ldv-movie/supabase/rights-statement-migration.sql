-- LDV Movie: require a written rights-to-screening declaration for every new submission.
-- Run this once in Supabase SQL Editor for project cabeebrqszidmvyylond.

alter table public.film_submissions
  add column if not exists rights_statement text,
  add column if not exists rights_statement_accepted boolean not null default false,
  add column if not exists rights_statement_accepted_at timestamptz;

drop policy if exists "Anyone can submit a film for review" on public.film_submissions;
create policy "Anyone can submit a film for review" on public.film_submissions
for insert to anon, authenticated
with check (
  ownership_confirmed = true
  and permission_confirmed = true
  and contact_confirmed = true
  and rights_statement_accepted = true
  and rights_statement is not null
  and char_length(btrim(rights_statement)) >= 80
);

comment on column public.film_submissions.rights_statement is
  'Creator-provided written grant/authorization for LDV Movie screening, including scope and term.';
comment on column public.film_submissions.rights_statement_accepted is
  'Creator explicitly confirms the written rights-to-screening declaration.';
comment on column public.film_submissions.rights_statement_accepted_at is
  'Timestamp when the creator accepted the written rights declaration.';
