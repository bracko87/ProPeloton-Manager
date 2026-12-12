-- First-party challenge operations. Apply after challenge, Premium and notification migrations.
begin;
create table public.community_vote_rollout (
 id boolean primary key default true check(id),
 enabled boolean not null default false
);
insert into public.community_vote_rollout(id) values(true);
alter table public.community_vote_rollout enable row level security;
revoke all on public.community_vote_rollout from public,anon,authenticated;
grant select,update on public.community_vote_rollout to service_role;
create table public.community_vote_admin_audit (
 id bigint generated always as identity primary key,
 user_id uuid not null references auth.users(id) on delete cascade,
 suspended boolean not null, reason text not null check(length(btrim(reason)) between 1 and 500),
 changed_at timestamptz not null default now()
);
alter table public.community_vote_admin_audit enable row level security;
revoke all on public.community_vote_admin_audit from public,anon,authenticated;
grant select,insert on public.community_vote_admin_audit to service_role;
create function public.community_vote_set_suspension_v1(p_user uuid,p_suspend boolean,p_reason text)
returns boolean language plpgsql security invoker set search_path='' as $body$
begin
 if current_user<>'service_role' then raise exception 'service role required'; end if;
 if p_suspend is null or p_reason is null or length(btrim(p_reason)) not between 1 and 500 then raise exception 'reason required';end if;
 update public.community_vote_balances set suspended=p_suspend,
 cycle_day=case when p_suspend then 0 else cycle_day end,
 streak=case when p_suspend then 0 else streak end,
 pending_coins=case when p_suspend then 0 else pending_coins end,
 monthly_paid=case when p_suspend then 0 else monthly_paid end,
 last_completed=case when p_suspend then null else last_completed end
 where user_id=p_user and suspended is distinct from p_suspend;
 if not found then return false;end if;
 insert into public.community_vote_admin_audit(user_id,suspended,reason) values(p_user,p_suspend,btrim(p_reason));
 return true;
end $body$;
revoke all on function public.community_vote_set_suspension_v1(uuid,boolean,text) from public,anon,authenticated;
grant execute on function public.community_vote_set_suspension_v1(uuid,boolean,text) to service_role;
-- Monitoring uses a security-invoker view, with no public grants.
create view public.community_vote_admin_monitor with(security_invoker=true) as
select b.user_id,b.accepted_at,b.suspended,b.last_completed,b.cycle_day,b.streak,b.pending_coins,b.monthly_paid,
 (select count(*) from public.community_vote_events e where e.user_id=b.user_id and (e.received_at at time zone 'UTC')::date=(now() at time zone 'UTC')::date) as today_confirmations,
 (select coalesce(sum(e.credited_coins),0) from public.community_vote_events e where e.user_id=b.user_id) as lifetime_coins
from public.community_vote_balances b;
revoke all on public.community_vote_admin_monitor from public,anon,authenticated;
grant select on public.community_vote_admin_monitor to service_role;
commit;
