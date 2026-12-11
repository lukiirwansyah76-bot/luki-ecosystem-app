-- LDV Movie: allow authenticated creators to upload private review files.
-- Files are scoped to the uploader's auth UUID folder. Public access is never granted.

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('ldv-films','ldv-films',false,2147483648,array['video/mp4','video/webm','video/quicktime'])
on conflict (id) do update
set public=false,
    file_size_limit=2147483648,
    allowed_mime_types=array['video/mp4','video/webm','video/quicktime'];

drop policy if exists "LDV admins upload film files" on storage.objects;
drop policy if exists "LDV admins read film files" on storage.objects;
drop policy if exists "LDV admins update film files" on storage.objects;
drop policy if exists "LDV admins delete film files" on storage.objects;
drop policy if exists "LDV creators upload own review videos" on storage.objects;
drop policy if exists "LDV creators and admins read review videos" on storage.objects;
drop policy if exists "LDV admins update review videos" on storage.objects;
drop policy if exists "LDV admins delete review videos" on storage.objects;

create policy "LDV creators upload own review videos"
on storage.objects for insert to authenticated
with check (
  bucket_id='ldv-films'
  and (storage.foldername(name))[1]=auth.uid()::text
);

create policy "LDV creators and admins read review videos"
on storage.objects for select to authenticated
using (
  bucket_id='ldv-films'
  and (
    public.is_ldv_admin()
    or (storage.foldername(name))[1]=auth.uid()::text
  )
);

create policy "LDV admins update review videos"
on storage.objects for update to authenticated
using (bucket_id='ldv-films' and public.is_ldv_admin())
with check (bucket_id='ldv-films' and public.is_ldv_admin());

create policy "LDV admins delete review videos"
on storage.objects for delete to authenticated
using (bucket_id='ldv-films' and public.is_ldv_admin());
