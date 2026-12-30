begin;
create table public.ppm_forum_admins(user_id uuid primary key references auth.users(id) on delete cascade);
alter table public.ppm_forum_admins enable row level security;
revoke all on public.ppm_forum_admins from public,anon,authenticated;
create function public.ppm_forum_is_admin_v1() returns boolean language sql stable security definer set search_path='' as $forum_admin$
 select auth.uid() is not null and not coalesce((auth.jwt()->>'is_anonymous')::boolean,true) and exists(select 1 from public.ppm_forum_admins where user_id=auth.uid())
$forum_admin$;
revoke all on function public.ppm_forum_is_admin_v1() from public,anon;
grant execute on function public.ppm_forum_is_admin_v1() to authenticated;

create table public.ppm_forum_categories (
 id text primary key, title text not null, description text not null, sort_order integer not null, admin_only boolean not null default false
);
create table public.ppm_forum_threads (
 id uuid primary key default gen_random_uuid(), category_id text not null references public.ppm_forum_categories(id), author_id uuid not null, author_name text not null, title text not null check(char_length(trim(title)) between 3 and 160), body text not null check(char_length(trim(body)) between 1 and 10000), created_at timestamptz not null default now(), updated_at timestamptz not null default now(), pinned boolean not null default false, locked boolean not null default false
);
create table public.ppm_forum_replies (
 id uuid primary key default gen_random_uuid(), thread_id uuid not null references public.ppm_forum_threads(id) on delete cascade, author_id uuid not null, author_name text not null, body text not null check(char_length(trim(body)) between 1 and 10000), created_at timestamptz not null default now()
);
create table public.ppm_forum_reports (
 id uuid primary key default gen_random_uuid(), thread_id uuid not null references public.ppm_forum_threads(id) on delete cascade, reply_id uuid references public.ppm_forum_replies(id) on delete cascade, reporter_id uuid not null, reason text not null check(char_length(trim(reason)) between 1 and 1000), created_at timestamptz not null default now()
);
create index on public.ppm_forum_threads(category_id,pinned desc,updated_at desc);
create index on public.ppm_forum_reports(reporter_id,created_at);
create index on public.ppm_forum_replies(thread_id,created_at);
create index on public.ppm_forum_threads(author_id,created_at);
create index on public.ppm_forum_replies(author_id,created_at);
insert into public.ppm_forum_categories values
 ('announcements','Official Announcements','Official news and updates',1,true),
 ('general','General Discussion','Discuss the game',2,false),
 ('help','Help & Questions','Ask other players for help',3,false),
 ('suggestions','Suggestions & Ideas','Share your ideas',4,false),
 ('bugs','Bug Reports','Discuss game issues',5,false),
 ('races','Race & Tactics','Discuss race results and tactics',6,false),
 ('recruitment','Team Recruitment','Discuss team recruitment',7,false),
 ('off-topic','Off Topic','Other community discussions',8,false);
alter table public.ppm_forum_categories enable row level security;
alter table public.ppm_forum_threads enable row level security;
alter table public.ppm_forum_replies enable row level security;
alter table public.ppm_forum_reports enable row level security;
revoke all on public.ppm_forum_categories,public.ppm_forum_threads,public.ppm_forum_replies,public.ppm_forum_reports from anon,authenticated;
grant select on public.ppm_forum_categories,public.ppm_forum_threads,public.ppm_forum_replies to authenticated;
grant select on public.ppm_forum_reports to authenticated;
create policy forum_read_categories on public.ppm_forum_categories for select to authenticated using(auth.uid() is not null and not coalesce((auth.jwt()->>'is_anonymous')::boolean,true));
create policy forum_read_threads on public.ppm_forum_threads for select to authenticated using(auth.uid() is not null and not coalesce((auth.jwt()->>'is_anonymous')::boolean,true));
create policy forum_read_replies on public.ppm_forum_replies for select to authenticated using(auth.uid() is not null and not coalesce((auth.jwt()->>'is_anonymous')::boolean,true));
create policy forum_read_reports on public.ppm_forum_reports for select to authenticated using(public.ppm_forum_is_admin_v1());
create function public.ppm_forum_write_v1(p_action text,p_id uuid default null,p_category text default null,p_title text default null,p_body text default null,p_reply_id uuid default null) returns uuid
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
 elsif adm and p_action='delete' then
  if p_reply_id is null then delete from public.ppm_forum_threads where id=p_id; else delete from public.ppm_forum_replies where id=p_reply_id and thread_id=p_id; end if;
 else raise exception 'Action not allowed';
 end if;
 return coalesce(tid,p_id);
end $$;
revoke all on function public.ppm_forum_write_v1(text,uuid,text,text,text,uuid) from public,anon,authenticated;
grant execute on function public.ppm_forum_write_v1(text,uuid,text,text,text,uuid) to authenticated;
commit;
