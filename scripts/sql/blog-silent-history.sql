begin;
create or replace function public.ppm_blog_unread_count_v1() returns integer language sql stable security invoker set search_path = '' as $$
 select count(*)::integer from public.ppm_blog_entries e where e.update_number > 63 and e.published_at <= now() and not exists (select 1 from public.ppm_blog_reads r where r.update_number=e.update_number and r.user_id=(select auth.uid()));
$$;
create or replace function public.ppm_blog_mark_read_v1(p_updates integer[]) returns void language sql security invoker set search_path = '' as $$
 insert into public.ppm_blog_reads(user_id, update_number)
 select (select auth.uid()), e.update_number from public.ppm_blog_entries e where e.update_number > 63 and e.update_number=any(p_updates) and e.published_at<=now() and (select auth.uid()) is not null
 on conflict do nothing;
$$;
commit;
