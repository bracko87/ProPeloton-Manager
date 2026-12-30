begin;
create function public.ppm_forum_category_stats_v1()
returns table(category_id text, topics bigint, replies bigint, latest jsonb, activity jsonb)
language sql stable security invoker set search_path='' as $$
 select c.id,
 (select count(*) from public.ppm_forum_threads t where t.category_id=c.id),
 (select count(*) from public.ppm_forum_replies r join public.ppm_forum_threads t on t.id=r.thread_id where t.category_id=c.id),
 a.topic, a.post
 from public.ppm_forum_categories c
 left join lateral (
 select to_jsonb(t) as topic, x.post from public.ppm_forum_threads t
 cross join lateral (
 select to_jsonb(t) as post,t.created_at as at
 union all select to_jsonb(r),r.created_at from public.ppm_forum_replies r where r.thread_id=t.id
 order by at desc limit 1
 ) x where t.category_id=c.id order by x.at desc limit 1
 ) a on true
 order by c.sort_order
$$;
create function public.ppm_forum_topic_stats_v1(p_ids uuid[])
returns table(topic_id uuid,replies bigint,views bigint,last_reply jsonb)
language sql stable security invoker set search_path='' as $$
 select t.id,(select count(*) from public.ppm_forum_replies r where r.thread_id=t.id),
 public.ppm_forum_view_count_v1(t.id),
 (select to_jsonb(r) from public.ppm_forum_replies r where r.thread_id=t.id order by r.created_at desc,r.id desc limit 1)
 from public.ppm_forum_threads t where cardinality(p_ids)<=20 and t.id=any(p_ids)
$$;
revoke all on function public.ppm_forum_category_stats_v1(),public.ppm_forum_topic_stats_v1(uuid[]) from public;
grant execute on function public.ppm_forum_category_stats_v1(),public.ppm_forum_topic_stats_v1(uuid[]) to anon,authenticated;
commit;
