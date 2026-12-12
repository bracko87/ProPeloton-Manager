-- Run after all challenge migrations. Scheduled work is opt-in via the rollout switch.
begin;
create function public.community_vote_maintenance_v1(p_limit integer default 200)
returns integer language plpgsql security invoker set search_path='' as $body$
declare item record; n integer:=0; today date:=(now() at time zone 'UTC')::date;
begin
 if current_user<>'service_role' then raise exception 'service role required';end if;
 if not exists(select 1 from public.community_vote_rollout where id and enabled) then return 0;end if;
 for item in
 select b.user_id from public.community_vote_balances b
 where exists(select 1 from public.community_vote_notification_outbox o where o.user_id=b.user_id and o.delivered_at is null)
 or (not b.suspended and (b.last_completed<today-1 or
 (b.streak>0 and b.last_completed<today and extract(hour from now() at time zone 'UTC')>=18
 and not exists(select 1 from public.community_vote_notification_outbox o where o.user_id=b.user_id and o.event_key='reminder:'||today::text))))
 order by b.last_completed nulls last,b.user_id
 limit greatest(1,least(coalesce(p_limit,200),500))
 loop
 begin
 perform public.flush_community_vote_notifications_v1(item.user_id);
 n:=n+1;
 exception when others then continue; end;
 end loop;
 return n;
end $body$;
revoke all on function public.community_vote_maintenance_v1(integer) from public,anon,authenticated;
grant execute on function public.community_vote_maintenance_v1(integer) to service_role;
commit;
