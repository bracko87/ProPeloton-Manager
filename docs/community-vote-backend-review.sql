-- REVIEW ONLY: not a migration. Apply only to isolated staging after wallet contract tests.
-- All providers disabled; trusted callback adapters must authenticate events before invoking.
begin;
create table public.community_vote_providers (
 provider text primary key,
 enabled boolean not null default false,
 self_claim_allowed boolean not null default false,
 check(not self_claim_allowed or provider <> 'browsergameradar'),
 cooldown_seconds integer check(cooldown_seconds between 3600 and 31536000),
 utc_period_hours integer check(utc_period_hours in (12,24)),
 check(not enabled or ((cooldown_seconds is not null) <> (utc_period_hours is not null)))
);
insert into public.community_vote_providers(provider,cooldown_seconds,utc_period_hours) values
 ('vote4us',null,null),('webgamejp',null,null),('browsergamestop',86400,null),
 ('webgamecharts',43200,null),('browsermmorpg',null,null),('arena_top100',null,12),('browsergameradar',null,24);
create table public.community_vote_intents (
 token uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 provider text not null references public.community_vote_providers(provider),
 created_at timestamptz not null default now(),
 expires_at timestamptz not null default now()+interval '30 minutes'
);
create table public.community_vote_balances (
 user_id uuid primary key references auth.users(id) on delete cascade,
 week_start date not null, vote_count integer not null default 0 check(vote_count>=0),
 carry_quarters integer not null default 0 check(carry_quarters between 0 and 3)
);
create table public.community_vote_events (
 provider text not null references public.community_vote_providers(provider),
 event_id text not null check(length(event_id) between 1 and 128),
 token uuid not null unique references public.community_vote_intents(token),
 user_id uuid not null references auth.users(id) on delete cascade,
 received_at timestamptz not null,
 confirmation_method text not null check(confirmation_method in ('verified','self_confirmed')),
 week_start date not null,
 vote_number integer not null check(vote_number>0),
 reward_quarters integer not null check(reward_quarters in (0,1,2,4)),
 credited_coins integer not null check(credited_coins between 0 and 1),
 carry_quarters integer not null check(carry_quarters between 0 and 3),
 primary key(provider,event_id)
);
create unique index community_vote_one_per_utc_day on public.community_vote_events(user_id,provider,((received_at at time zone 'UTC')::date));
create index community_vote_user_provider_time on public.community_vote_events(user_id,provider,received_at desc);
alter table public.community_vote_providers enable row level security;
alter table public.community_vote_intents enable row level security;
alter table public.community_vote_balances enable row level security;
alter table public.community_vote_events enable row level security;
revoke all on public.community_vote_providers,public.community_vote_intents,public.community_vote_balances,public.community_vote_events from public,anon,authenticated;
grant select,insert,update on public.community_vote_providers,public.community_vote_intents,public.community_vote_balances,public.community_vote_events to service_role;
-- Read-only player history; no client-supplied reward amounts or write grants.
grant select on public.community_vote_events,public.community_vote_balances to authenticated;
create policy community_vote_own_events on public.community_vote_events for select to authenticated using ((select auth.uid())=user_id);
create policy community_vote_own_balance on public.community_vote_balances for select to authenticated using ((select auth.uid())=user_id);

create function public.apply_verified_community_vote_v1(p_provider text,p_event_id text,p_token uuid,p_claim_user uuid default null)
returns jsonb language plpgsql security invoker set search_path=public,pg_temp as $$
declare
 cfg public.community_vote_providers%rowtype;
 intent public.community_vote_intents%rowtype;
 bal public.community_vote_balances%rowtype;
 prev public.community_vote_events%rowtype;
 t timestamptz := clock_timestamp();
 wk date := date_trunc('week',t at time zone 'UTC')::date;
 last_vote timestamptz;
 n integer; q integer; paid integer; carry integer;
begin
 if current_user <> 'service_role' then raise exception 'service role required'; end if;
 if p_event_id is null or length(p_event_id) not between 1 and 128 or p_token is null then raise exception 'invalid event'; end if;
 select * into cfg from public.community_vote_providers where provider=p_provider for share;
 if not found or not cfg.enabled then return jsonb_build_object('status','disabled'); end if;
 select * into intent from public.community_vote_intents where token=p_token and provider=p_provider for update;
 if not found then return jsonb_build_object('status','unknown_token'); end if;
 if p_claim_user is not null and (not cfg.self_claim_allowed or intent.user_id<>p_claim_user) then return jsonb_build_object('status','not_allowed'); end if;
 -- Global per-account serialization also covers concurrent callbacks from different providers.
 insert into public.community_vote_balances(user_id,week_start) values(intent.user_id,wk) on conflict do nothing;
 select * into strict bal from public.community_vote_balances where user_id=intent.user_id for update;
 select * into prev from public.community_vote_events where (provider=p_provider and event_id=p_event_id) or token=p_token limit 1;
 if found then
   if prev.user_id<>intent.user_id or prev.token<>p_token then raise exception 'event ownership mismatch'; end if;
   return jsonb_build_object('status','duplicate','coin_delta',0);
 end if;
 t:=clock_timestamp(); wk:=date_trunc('week',t at time zone 'UTC')::date;
 if p_claim_user is not null and t<intent.created_at+interval '30 seconds' then return jsonb_build_object('status','too_early'); end if;
 if intent.expires_at<t then return jsonb_build_object('status','expired'); end if;
 -- The service adapter must also verify permanent account eligibility when issuing the token.
 select max(received_at) into last_vote from public.community_vote_events where user_id=intent.user_id and provider=p_provider;
 -- Independent global reward rule: one rewarded vote per provider/account/UTC calendar day.
 if last_vote is not null and (last_vote at time zone 'UTC')::date >= (t at time zone 'UTC')::date then
   return jsonb_build_object('status','daily_limit','coin_delta',0,'next_daily_reset',((t at time zone 'UTC')::date+1)::timestamp at time zone 'UTC');
 end if;
 if last_vote is not null and (
   (cfg.cooldown_seconds is not null and t<last_vote+make_interval(secs=>cfg.cooldown_seconds)) or
   (cfg.utc_period_hours is not null and floor(extract(epoch from t)/(cfg.utc_period_hours*3600))=floor(extract(epoch from last_vote)/(cfg.utc_period_hours*3600)))
 ) then return jsonb_build_object('status','cooldown','coin_delta',0); end if;
 n:=case when bal.week_start=wk then bal.vote_count+1 else 1 end;
 q:=case when n<=5 then 4 when n<=15 then 2 when n<=35 then 1 else 0 end;
 paid:=(bal.carry_quarters+q)/4;
 carry:=(bal.carry_quarters+q)%4;
 insert into public.community_vote_events values(p_provider,p_event_id,p_token,intent.user_id,t,case when p_claim_user is null then 'verified' else 'self_confirmed' end,wk,n,q,paid,carry);
 if paid>0 then
   perform public.apply_coin_delta(intent.user_id,paid,'community_vote_reward',
     jsonb_build_object('system_key','community_vote_'||p_provider||'_'||p_event_id,'category','community_vote','provider',p_provider,'event_id',p_event_id,'confirmation_method',case when p_claim_user is null then 'verified' else 'self_confirmed' end));
 end if;
 update public.community_vote_balances set week_start=wk,vote_count=n,carry_quarters=carry where user_id=intent.user_id;
 return jsonb_build_object('status',case when p_claim_user is null then 'verified' else 'self_confirmed' end,'coin_delta',paid,'reward_quarters',q,'carry_quarters',carry,'vote_number',n);
end $$;
revoke all on function public.apply_verified_community_vote_v1(text,text,uuid,uuid) from public,anon,authenticated;
grant execute on function public.apply_verified_community_vote_v1(text,text,uuid,uuid) to service_role;
-- Authenticated edge function supplies the user ID from a validated session, never from client input.
create function public.start_community_vote_claim_v1(p_user uuid,p_provider text)
returns jsonb language plpgsql security invoker set search_path=public,pg_temp as $
declare cfg public.community_vote_providers%rowtype; i public.community_vote_intents%rowtype;
begin
 if current_user <> 'service_role' then raise exception 'service role required'; end if;
 select * into cfg from public.community_vote_providers where provider=p_provider for share;
 if not found or not cfg.enabled or not cfg.self_claim_allowed then return jsonb_build_object('status','disabled'); end if;
 if not exists(select 1 from auth.users where id=p_user and not is_anonymous and email_confirmed_at is not null) then return jsonb_build_object('status','ineligible'); end if;
 perform pg_advisory_xact_lock(hashtextextended(p_user::text||':'||p_provider,0));
 select * into i from public.community_vote_intents where user_id=p_user and provider=p_provider and expires_at>now() and not exists(select 1 from public.community_vote_events e where e.token=community_vote_intents.token) order by created_at desc limit 1;
 if not found then insert into public.community_vote_intents(user_id,provider) values(p_user,p_provider) returning * into i; end if;
 return jsonb_build_object('status','started','token',i.token,'claim_after',i.created_at+interval '30 seconds','expires_at',i.expires_at);
end $;
revoke all on function public.start_community_vote_claim_v1(uuid,text) from public,anon,authenticated;
grant execute on function public.start_community_vote_claim_v1(uuid,text) to service_role;
commit;
