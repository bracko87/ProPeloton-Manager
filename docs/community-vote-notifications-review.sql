-- Apply after the challenge and Premium schema. Notification failures never reverse earned rewards.
begin;
create table public.community_vote_notification_outbox (
 user_id uuid not null references auth.users(id) on delete cascade,
 event_key text not null, kind text not null check(kind in ('activated','day2','day4','day7','day30','reset','reminder')),
 created_at timestamptz not null default now(), delivered_at timestamptz,
 primary key(user_id,event_key)
);
alter table public.community_vote_notification_outbox enable row level security;
revoke all on public.community_vote_notification_outbox from public,anon,authenticated;
grant select,insert,update on public.community_vote_notification_outbox to service_role;
create function public.community_vote_enqueue_notification_v1() returns trigger
language plpgsql security invoker set search_path='' as $body$
declare kind text; key text; day text;
begin
 day:=coalesce(new.last_completed,(now() at time zone 'UTC')::date)::text;
 if tg_op='INSERT' then kind:='activated';key:='activated';
 elsif old.last_completed is not null and new.last_completed is null then kind:='reset';key:='reset:'||old.last_completed::text;
 elsif new.last_completed is distinct from old.last_completed and new.last_completed is not null then
  kind:=case when old.streak=29 and new.streak=0 then 'day30' when old.cycle_day=6 and new.cycle_day=0 then 'day7' when new.cycle_day=2 then 'day2' when new.cycle_day=4 then 'day4' end;
  key:=kind||':'||day;
 end if;
 if kind is not null then insert into public.community_vote_notification_outbox(user_id,event_key,kind) values(new.user_id,key,kind) on conflict do nothing; end if;
 return new;
end $body$;
revoke all on function public.community_vote_enqueue_notification_v1() from public,anon,authenticated;
grant execute on function public.community_vote_enqueue_notification_v1() to service_role;
create trigger community_vote_notify after insert or update on public.community_vote_balances for each row execute function public.community_vote_enqueue_notification_v1();
create function public.flush_community_vote_notifications_v1(p_user uuid) returns integer
language plpgsql security invoker set search_path='' as $body$
declare item record; msg text; delivered integer:=0; result text; today date:=(now() at time zone 'UTC')::date;
begin
 if current_user<>'service_role' then raise exception 'service role required'; end if;
 -- Reset stale progress even if the player merely opens the challenge.
 update public.community_vote_balances set last_completed=null,cycle_day=0,streak=0,pending_coins=0,monthly_paid=0 where user_id=p_user and last_completed<today-1 and not suspended;
 -- Show a reminder on return visits in the last six hours of an incomplete challenge day.
 insert into public.community_vote_notification_outbox(user_id,event_key,kind)
 select user_id,'reminder:'||today::text,'reminder' from public.community_vote_balances where user_id=p_user and not suspended and streak>0 and last_completed<today and extract(hour from now() at time zone 'UTC')>=18
 on conflict do nothing;
 for item in select * from public.community_vote_notification_outbox where user_id=p_user and delivered_at is null order by created_at,event_key limit 20 for update skip locked loop
  msg:=case item.kind when 'activated' then 'Your Voting Challenge is active.' when 'day2' then 'You earned 3 pending Coins.' when 'day4' then 'You earned 3 more pending Coins.' when 'day7' then 'Seven days completed. 10 Coins have been secured.' when 'day30' then 'Thirty days completed. You earned 45 Coins in total and a 10-day limited Premium voucher.' when 'reset' then 'A daily challenge was missed. Pending Coins were cancelled; secured rewards remain.' when 'reminder' then 'Complete your remaining daily votes before midnight UTC.' end;
  begin
   result:=public.create_user_game_notification_v1(item.user_id,'WELCOME_MESSAGE','Voting Challenge',msg,'/dashboard/overview',jsonb_build_object('category','community_vote','kind',item.kind),'community_vote:'||item.event_key,null);
   if result is not null then update public.community_vote_notification_outbox set delivered_at=now() where user_id=item.user_id and event_key=item.event_key; delivered:=delivered+1; end if;
  exception when others then
   -- Keep undelivered entries for retry; no financial operation depends on notification delivery.
   continue;
  end;
 end loop;
 return delivered;
end $body$;
revoke all on function public.flush_community_vote_notifications_v1(uuid) from public,anon,authenticated;
grant execute on function public.flush_community_vote_notifications_v1(uuid) to service_role;
commit;
