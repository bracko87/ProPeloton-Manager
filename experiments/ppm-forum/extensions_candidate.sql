begin;
-- 20261224211000_forum_notifications
create table public.ppm_forum_notification_preferences (
 user_id uuid primary key references auth.users(id) on delete cascade,
 enabled boolean not null default true,
 since_at timestamptz not null default now()
);
create table public.ppm_forum_thread_reads (
 user_id uuid not null references auth.users(id) on delete cascade,
 thread_id uuid not null references public.ppm_forum_threads(id) on delete cascade,
 read_at timestamptz not null,
 primary key(user_id,thread_id)
);
alter table public.ppm_forum_notification_preferences enable row level security;
alter table public.ppm_forum_thread_reads enable row level security;
revoke all on public.ppm_forum_notification_preferences,public.ppm_forum_thread_reads from public,anon,authenticated;
create function public.ppm_forum_notification_enabled_v1() returns boolean language sql stable security definer set search_path='' as $$
 select coalesce((select enabled from public.ppm_forum_notification_preferences where user_id=auth.uid()),true)
$$;
create function public.ppm_forum_notification_set_v1(p_enabled boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,true) then raise exception 'Permanent account required'; end if;
 insert into public.ppm_forum_notification_preferences(user_id,enabled,since_at) values(auth.uid(),p_enabled,now())
 on conflict(user_id) do update set enabled=excluded.enabled,since_at=case when ppm_forum_notification_preferences.enabled is distinct from excluded.enabled then now() else ppm_forum_notification_preferences.since_at end;
end $$;
create function public.ppm_forum_mark_read_v1(p_thread_id uuid,p_read_at timestamptz) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,true) then return; end if;
 insert into public.ppm_forum_thread_reads values(auth.uid(),p_thread_id,least(p_read_at,now()))
 on conflict(user_id,thread_id) do update set read_at=greatest(ppm_forum_thread_reads.read_at,excluded.read_at);
end $$;
create function public.ppm_forum_unread_count_v1() returns bigint language sql stable security definer set search_path='' as $$
 with prefs as (select u.id, greatest(u.created_at,coalesce(p.since_at,u.created_at)) as cutoff from auth.users u left join public.ppm_forum_notification_preferences p on p.user_id=u.id where u.id=auth.uid() and coalesce(p.enabled,true) and not coalesce((auth.jwt()->>'is_anonymous')::boolean,true))
 select count(*) from prefs p join (
 select id as thread_id,author_id,created_at from public.ppm_forum_threads union all select thread_id,author_id,created_at from public.ppm_forum_replies
 ) m on m.author_id<>p.id left join public.ppm_forum_thread_reads r on r.user_id=p.id and r.thread_id=m.thread_id
 where m.created_at>greatest(p.cutoff,coalesce(r.read_at,p.cutoff))
$$;
revoke all on function public.ppm_forum_notification_enabled_v1(),public.ppm_forum_notification_set_v1(boolean),public.ppm_forum_mark_read_v1(uuid,timestamptz),public.ppm_forum_unread_count_v1() from public,anon;
grant execute on function public.ppm_forum_notification_enabled_v1(),public.ppm_forum_notification_set_v1(boolean),public.ppm_forum_mark_read_v1(uuid,timestamptz),public.ppm_forum_unread_count_v1() to authenticated;



-- 20261224212000_forum_topic_views
create table public.ppm_forum_topic_views (
 thread_id uuid not null references public.ppm_forum_threads(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 primary key(thread_id,user_id)
);
alter table public.ppm_forum_topic_views enable row level security;
revoke all on public.ppm_forum_topic_views from public,anon,authenticated;
create function public.ppm_forum_record_view_v1(p_thread_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,true) then return; end if;
 insert into public.ppm_forum_topic_views(thread_id,user_id) values(p_thread_id,auth.uid()) on conflict do nothing;
end $$;
create function public.ppm_forum_view_count_v1(p_thread_id uuid) returns bigint language sql stable security definer set search_path='' as $$
 select count(*) from public.ppm_forum_topic_views where thread_id=p_thread_id and auth.uid() is not null and not coalesce((auth.jwt()->>'is_anonymous')::boolean,true)
$$;
revoke all on function public.ppm_forum_record_view_v1(uuid),public.ppm_forum_view_count_v1(uuid) from public,anon,authenticated;
grant execute on function public.ppm_forum_record_view_v1(uuid) to authenticated;
grant execute on function public.ppm_forum_view_count_v1(uuid) to authenticated;


-- 20261224213000_forum_own_reply_removal
create or replace function public.ppm_forum_write_v1(p_action text,p_id uuid default null,p_category text default null,p_title text default null,p_body text default null,p_reply_id uuid default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); nm text; adm boolean; tid uuid; target public.ppm_forum_threads%rowtype;
begin
 if uid is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,true) then raise exception 'Permanent account required'; end if;
 select nullif(btrim(username),'') into nm from public.profiles where id=uid;
 adm := coalesce(public.ppm_forum_is_admin_v1(),false);
 if nm is null or nm='' then
  if not adm then raise exception 'Manager profile required'; end if;
  nm := 'Administrator';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(uid::text,0));
 if p_action in ('create','reply') and (exists(select 1 from public.ppm_forum_threads where author_id=uid and created_at>now()-interval '10 seconds') or exists(select 1 from public.ppm_forum_replies where author_id=uid and created_at>now()-interval '10 seconds')) then raise exception 'Please wait before posting again'; end if;
 if adm and p_action='category_save' then
  if p_category is null then raise exception 'Invalid category'; end if;
  if p_category !~ '^[a-z0-9-]{1,60}$' then raise exception 'Invalid category ID'; end if;
  if length(btrim(coalesce(p_title,''))) < 1 or length(btrim(coalesce(p_title,''))) > 100 then raise exception 'Invalid title'; end if;
  if length(btrim(coalesce(p_body,''))) < 1 or length(btrim(coalesce(p_body,''))) > 500 then raise exception 'Invalid description'; end if;
  insert into public.ppm_forum_categories(id,title,description,sort_order) values(p_category,trim(p_title),trim(p_body),100)
  on conflict(id) do update set title=excluded.title,description=excluded.description;
  return null;
 end if;
 if adm and p_action='report_resolve' then
  delete from public.ppm_forum_reports where id=p_id;
  return p_id;
 end if;
 if p_action='create' then
  if not exists(select 1 from public.ppm_forum_categories where id=p_category and (not admin_only or adm)) then raise exception 'Category unavailable'; end if;
  insert into public.ppm_forum_threads(category_id,author_id,author_name,title,body) values(p_category,uid,nm,trim(p_title),trim(p_body)) returning id into tid; return tid;
 end if;
 select * into target from public.ppm_forum_threads where id=p_id for update;
 if not found then raise exception 'Thread unavailable'; end if;
 if p_action='reply' then
  if target.locked and not adm then raise exception 'Thread locked'; end if;
  insert into public.ppm_forum_replies(thread_id,author_id,author_name,body) values(p_id,uid,nm,trim(p_body)) returning id into tid;
  update public.ppm_forum_threads set updated_at=now() where id=p_id;
 elsif p_action='edit' then
  if p_reply_id is null then
   update public.ppm_forum_threads set body=trim(p_body) where id=p_id and (adm or (author_id=uid and not locked));
  else
   update public.ppm_forum_replies set body=trim(p_body) where id=p_reply_id and thread_id=p_id and (adm or (author_id=uid and not target.locked));
  end if;
  if not found then raise exception 'Edit not allowed'; end if;
 elsif p_action='report' then
  if p_reply_id is not null and not exists(select 1 from public.ppm_forum_replies where id=p_reply_id and thread_id=p_id) then raise exception 'Reply unavailable'; end if;
  if exists(select 1 from public.ppm_forum_reports where reporter_id=uid and created_at>now()-interval '30 seconds') then raise exception 'Please wait before reporting again'; end if;
  insert into public.ppm_forum_reports(thread_id,reply_id,reporter_id,reason) values(p_id,p_reply_id,uid,trim(p_body));
 elsif adm and p_action='pin' then update public.ppm_forum_threads set pinned=not pinned where id=p_id;
 elsif adm and p_action='lock' then update public.ppm_forum_threads set locked=not locked where id=p_id;
 elsif p_action='delete' then
  if p_reply_id is null then
   if not adm then raise exception 'Action not allowed'; end if;
   delete from public.ppm_forum_threads where id=p_id;
  else
   delete from public.ppm_forum_replies where id=p_reply_id and thread_id=p_id and (adm or author_id=uid);
   if not found then raise exception 'Action not allowed'; end if;
  end if;
 else raise exception 'Action not allowed';
 end if;
 return coalesce(tid,p_id);
end $$;
revoke all on function public.ppm_forum_write_v1(text,uuid,text,text,text,uuid) from public,anon,authenticated;
grant execute on function public.ppm_forum_write_v1(text,uuid,text,text,text,uuid) to authenticated;



-- 20261224214000_forum_author_avatars
create or replace function public.ppm_forum_author_avatars_v1(p_author_ids uuid[])
returns table(author_id uuid,image_path text)
language sql stable security definer set search_path='' as $avatars$
 select distinct on (p.owner_user_id) p.owner_user_id,p.logo_path
 from public.clubs p
 where p.owner_user_id=any(p_author_ids)
 and auth.uid() is not null and not coalesce((auth.jwt()->>'is_anonymous')::boolean,true) and cardinality(p_author_ids)<=21 and p.deleted_at is null and p.archived_at is null and p.is_ai is false
 and (exists(select 1 from public.ppm_forum_threads t where t.author_id=p.owner_user_id)
 or exists(select 1 from public.ppm_forum_replies r where r.author_id=p.owner_user_id))
 order by p.owner_user_id,p.id
$avatars$;
revoke all on function public.ppm_forum_author_avatars_v1(uuid[]) from public,anon,authenticated;
grant execute on function public.ppm_forum_author_avatars_v1(uuid[]) to authenticated;


-- 20261224215000_forum_likes
create table public.ppm_forum_likes (
 id uuid primary key default gen_random_uuid(),
 thread_id uuid references public.ppm_forum_threads(id) on delete cascade,
 reply_id uuid references public.ppm_forum_replies(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 check ((thread_id is null) <> (reply_id is null)),
 unique(thread_id,user_id), unique(reply_id,user_id)
);
alter table public.ppm_forum_likes enable row level security;
revoke all on public.ppm_forum_likes from public,anon,authenticated;
create function public.ppm_forum_likes_v1(p_thread_id uuid)
returns table(post_id uuid,likes bigint,liked boolean)
language sql stable security definer set search_path='' as $likes$
 select coalesce(l.thread_id,l.reply_id),count(*),coalesce(bool_or(l.user_id=auth.uid()),false)
 from public.ppm_forum_likes l
 where auth.uid() is not null and not coalesce((auth.jwt()->>'is_anonymous')::boolean,true) and (l.thread_id=p_thread_id or l.reply_id in (select r.id from public.ppm_forum_replies r where r.thread_id=p_thread_id))
 group by coalesce(l.thread_id,l.reply_id)
$likes$;
create function public.ppm_forum_like_set_v1(p_post_id uuid,p_reply boolean,p_liked boolean)
returns void language plpgsql security definer set search_path='' as $like$
declare uid uuid:=auth.uid(); author uuid;
begin
 if uid is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,true) or not exists(select 1 from public.profiles p where p.id=uid) then raise exception 'Registered manager required'; end if;
 if p_reply then select author_id into author from public.ppm_forum_replies where id=p_post_id;
 else select author_id into author from public.ppm_forum_threads where id=p_post_id; end if;
 if author is null or author=uid then raise exception 'Action not allowed'; end if;
 if p_liked then
 insert into public.ppm_forum_likes(thread_id,reply_id,user_id) values(case when not p_reply then p_post_id end,case when p_reply then p_post_id end,uid) on conflict do nothing;
 else delete from public.ppm_forum_likes where user_id=uid and ((p_reply and reply_id=p_post_id) or (not p_reply and thread_id=p_post_id)); end if;
end;
$like$;
revoke all on function public.ppm_forum_likes_v1(uuid),public.ppm_forum_like_set_v1(uuid,boolean,boolean) from public,anon,authenticated;
grant execute on function public.ppm_forum_likes_v1(uuid) to authenticated;
grant execute on function public.ppm_forum_like_set_v1(uuid,boolean,boolean) to authenticated;


-- 20261224215500_forum_images
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('ppm-forum-images','ppm-forum-images',false,1048576,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;
create policy ppm_forum_image_insert on storage.objects for insert to authenticated
with check (bucket_id='ppm-forum-images' and (storage.foldername(name))[1]=auth.uid()::text and not coalesce((auth.jwt()->>'is_anonymous')::boolean,true));
create policy ppm_forum_image_read on storage.objects for select to authenticated using (bucket_id='ppm-forum-images' and not coalesce((auth.jwt()->>'is_anonymous')::boolean,true));
create policy ppm_forum_image_delete on storage.objects for delete to authenticated
using (bucket_id='ppm-forum-images' and (storage.foldername(name))[1]=auth.uid()::text and not coalesce((auth.jwt()->>'is_anonymous')::boolean,true));

alter table public.ppm_forum_threads add constraint ppm_forum_thread_image_limit check (cardinality(regexp_split_to_array(body,'\[image:')) <= 4);
alter table public.ppm_forum_replies add constraint ppm_forum_reply_image_limit check (cardinality(regexp_split_to_array(body,'\[image:')) <= 4);
commit;
