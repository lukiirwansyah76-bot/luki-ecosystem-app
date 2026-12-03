-- Admin Marketplace: akses dibatasi ke email pemilik platform.
create or replace function public.marketplace_admin_list_applications()
returns table (
  user_id uuid,
  business_name text,
  description text,
  contact_email text,
  status text,
  created_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;

  return query
  select a.user_id, a.business_name, a.description,
         a.contact_email, a.status, a.created_at
  from public.marketplace_seller_applications a
  order by a.created_at desc;
end;
$$;

create or replace function public.marketplace_admin_set_seller_status(
  p_user_id uuid,
  p_decision text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (auth.jwt() ->> 'email') is distinct from 'lukiirwansyah76@gmail.com' then
    raise exception 'Akses admin ditolak';
  end if;

  if p_decision not in ('approved', 'rejected') then
    raise exception 'Keputusan tidak valid';
  end if;

  update public.marketplace_seller_applications
  set status = p_decision
  where user_id = p_user_id;

  if not found then
    raise exception 'Pengajuan tidak ditemukan';
  end if;

  update public.marketplace_profiles
  set seller_status = p_decision
  where user_id = p_user_id;

  return 'Status penjual berhasil diperbarui: ' || p_decision;
end;
$$;

revoke all on function public.marketplace_admin_list_applications() from public, anon;
revoke all on function public.marketplace_admin_set_seller_status(uuid,text) from public, anon;
grant execute on function public.marketplace_admin_list_applications() to authenticated;
grant execute on function public.marketplace_admin_set_seller_status(uuid,text) to authenticated;
