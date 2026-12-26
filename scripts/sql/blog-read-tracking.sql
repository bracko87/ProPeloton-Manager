begin;
create table public.ppm_blog_entries (
  update_number integer primary key check (update_number >= 0),
  published_at timestamptz not null default now(),
  title text not null,
  body text not null
);
create table public.ppm_blog_reads (
  user_id uuid not null references auth.users(id) on delete cascade,
  update_number integer not null references public.ppm_blog_entries(update_number) on delete cascade,
  primary key (user_id, update_number)
);
alter table public.ppm_blog_entries enable row level security;
alter table public.ppm_blog_reads enable row level security;
revoke all on public.ppm_blog_entries, public.ppm_blog_reads from public, anon, authenticated;
grant select on public.ppm_blog_entries to authenticated;
grant select, insert on public.ppm_blog_reads to authenticated;
create policy ppm_blog_visible on public.ppm_blog_entries for select to authenticated using (published_at <= now());
create policy ppm_blog_own_reads on public.ppm_blog_reads for select to authenticated using (user_id = (select auth.uid()));
create policy ppm_blog_insert_own on public.ppm_blog_reads for insert to authenticated with check (user_id = (select auth.uid()) and exists (select 1 from public.ppm_blog_entries e where e.update_number = ppm_blog_reads.update_number));
create function public.ppm_blog_unread_count_v1() returns integer language sql stable security invoker set search_path = '' as $$
 select count(*)::integer from public.ppm_blog_entries e where e.published_at <= now() and not exists (select 1 from public.ppm_blog_reads r where r.update_number=e.update_number and r.user_id=(select auth.uid()));
$$;
create function public.ppm_blog_mark_read_v1(p_updates integer[]) returns void language sql security invoker set search_path = '' as $$
 insert into public.ppm_blog_reads(user_id, update_number)
 select (select auth.uid()), e.update_number from public.ppm_blog_entries e where e.update_number=any(p_updates) and e.published_at<=now() and (select auth.uid()) is not null
 on conflict do nothing;
$$;
revoke all on function public.ppm_blog_unread_count_v1(), public.ppm_blog_mark_read_v1(integer[]) from public, anon, authenticated;
grant execute on function public.ppm_blog_unread_count_v1(), public.ppm_blog_mark_read_v1(integer[]) to authenticated;
insert into public.ppm_blog_entries(update_number,published_at,title,body) values (0,'2026-12-10 00:00:00+00','Official launch','ProPeloton Manager officially launched.');
commit;
