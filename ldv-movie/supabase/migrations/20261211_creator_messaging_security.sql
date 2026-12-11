-- LDV Movie migration: creator messaging, notifications, and access hardening.
-- Safe to run repeatedly. Requires existing film_submissions and is_ldv_admin().

alter table public.film_submissions
  add column if not exists creator_user_id uuid references auth.users(id) on delete set null;

create index if not exists film_submissions_creator_created_idx
  on public.film_submissions(creator_user_id, created_at desc);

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
drop policy if exists "Message participants can read messages" on public.film_submission_messages;
create policy "Message participants can read messages"
on public.film_submission_messages for select to authenticated
using (
  public.is_ldv_admin()
  or (creator_user_id = auth.uid() and exists (
    select 1 from public.film_submissions s
    where s.id = submission_id and s.creator_user_id = auth.uid()
  ))
);

drop policy if exists "Creators can send messages on own submissions" on public.film_submission_messages;
drop policy if exists "Admins can send messages" on public.film_submission_messages;
drop policy if exists "Creators and admins can send messages" on public.film_submission_messages;
create policy "Creators and admins can send messages"
on public.film_submission_messages for insert to authenticated
with check (
  sender_id = auth.uid()
  and (
    (sender_role = 'admin' and public.is_ldv_admin()
      and exists (select 1 from public.film_submissions s
        where s.id = submission_id and s.creator_user_id = creator_user_id))
    or
    (sender_role = 'creator' and creator_user_id = auth.uid()
      and exists (select 1 from public.film_submissions s
        where s.id = submission_id and s.creator_user_id = auth.uid()))
  )
);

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
drop policy if exists "Users read own notifications" on public.ldv_notifications;
create policy "Users read own notifications"
on public.ldv_notifications for select to authenticated
using (recipient_id = auth.uid());

drop policy if exists "Users mark their own LDV notifications read" on public.ldv_notifications;
drop policy if exists "Users mark own notifications read" on public.ldv_notifications;
create policy "Users mark own notifications read"
on public.ldv_notifications for update to authenticated
using (recipient_id = auth.uid())
with check (recipient_id = auth.uid());

create or replace function public.ldv_notify_submission_status()
returns trigger language plpgsql security definer set search_path = public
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
returns trigger language plpgsql security definer set search_path = public
as $$
declare v_title text;
begin
  select title into v_title from public.film_submissions where id = new.submission_id;
  if new.sender_role = 'creator' then
    insert into public.ldv_notifications(recipient_id,submission_id,event_type,title,body)
    select user_id,new.submission_id,'creator_message','Pesan baru dari kreator',
      'Ada pesan baru terkait pengajuan "' || coalesce(v_title,'film') || '".'
    from public.ldv_admins where user_id <> new.sender_id;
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

-- Restrict browser access; RLS policies continue to control individual rows.
revoke all on table public.ldv_admins from anon, authenticated;
grant select on table public.ldv_admins to authenticated;

revoke all on table public.film_submission_messages from anon;
revoke update, delete, truncate, references, trigger on table public.film_submission_messages from authenticated;
grant select, insert on table public.film_submission_messages to authenticated;

revoke all on table public.ldv_notifications from anon;
revoke insert, delete, truncate, references, trigger on table public.ldv_notifications from authenticated;
revoke update on table public.ldv_notifications from authenticated;
grant select on table public.ldv_notifications to authenticated;
grant update (read_at) on table public.ldv_notifications to authenticated;

revoke all on table public.film_submissions from anon;
grant select, insert, update on table public.film_submissions to authenticated;
revoke delete on table public.film_submissions from authenticated;
