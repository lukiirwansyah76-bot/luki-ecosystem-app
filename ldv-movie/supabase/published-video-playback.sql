-- LDV Movie: allow public playback only for verified, published video objects.
-- Uploaded files remain private; viewers receive short-lived signed URLs.
drop policy if exists "Public can stream published LDV films" on storage.objects;
create policy "Public can stream published LDV films"
on storage.objects
for select to anon, authenticated
using (
  bucket_id = 'ldv-films'
  and exists (
    select 1
    from public.films f
    where f.playback_url = 'ldv-storage://' || storage.objects.name
      and f.is_published = true
      and f.rights_verified = true
  )
);
