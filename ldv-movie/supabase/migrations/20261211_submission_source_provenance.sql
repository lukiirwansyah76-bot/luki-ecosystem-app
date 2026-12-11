-- Record provenance for submitted videos, especially edited material sourced from social platforms.
alter table public.film_submissions
  add column if not exists source_type text,
  add column if not exists source_url text;

alter table public.film_submissions
  drop constraint if exists film_submissions_source_type_check;

alter table public.film_submissions
  add constraint film_submissions_source_type_check
  check (source_type is null or source_type in (
    'original',
    'authorized_edit',
    'open_license_edit',
    'public_domain_edit'
  ));
