-- REVIEW ONLY: not a migration. Apply only to isolated staging after wallet contract tests.
-- All providers initially disabled. First-party self-confirmation is explicitly recorded as self_confirmed, never external proof.
begin;
-- Service-only account eligibility checks need these columns, not full auth table access.
grant select(id,is_anonymous,email_confirmed_at,deleted_at) on auth.users to service_role;
create table public.community_vote_providers (
 provider text primary key,
 enabled boolean not null default false,
 self_claim_allowed boolean not null default false,
 check(not self_claim_allowed or provider in ('vote4us','webgamejp','browsergamestop','browsermmorpg','arena_top100','browsergameradar')),
 check(not enabled or provider in ('vote4us','webgamejp','browsergamestop','browsermmorpg','arena_top100','browsergameradar')),
 cooldown_seconds integer check(cooldown_seconds between 3600 and 31536000),
 utc_period_hours integer check(utc_period_hours in (12,24)),
 check(not enabled or ((cooldown_seconds is not null) <> (utc_period_hours is not null)))
);
insert into public.community_vote_providers(provider,cooldown_seconds,utc_period_hours) values
 ('vote4us',null,24),('webgamejp',null,24),('browsergamestop',86400,null),
 ('webgamecharts',43200,null),('browsermmorpg',null,24),('arena_top100',null,12),('browsergameradar',null,24),('onlinesportmanagers',null,null);
create table public.community_vote_intents (
 token uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 provider text not null references public.community_vote_providers(provider),
 created_at timestamptz not null default now(),
 expires_at timestamptz not null default now()+interval '30 minutes'
);
create table public.community_vote_balances (
 user_id uuid primary key references auth.users(id) on delete cascade,
 accepted_at timestamptz not null default now(), suspended boolean not null default false,
 last_completed date, cycle_day integer not null default 0 check(cycle_day between 0 and 6),
 streak integer not null default 0 check(streak between 0 and 29), pending_coins integer not null default 0 check(pending_coins between 0 and 6), monthly_paid integer not null default 0 check(monthly_paid between 0 and 40)
);
create table public.community_vote_events (
 provider text not null references public.community_vote_providers(provider),
 event_id text not null check(length(event_id) between 1 and 128),
 token uuid not null unique references public.community_vote_intents(token),
 user_id uuid not null references auth.users(id) on delete cascade,
 received_at timestamptz not null,
 confirmation_method text not null check(confirmation_method in ('verified','self_confirmed')),
 credited_coins integer not null default 0 check(credited_coins between 0 and 10),
 primary key(provider,event_id)
);
-- Entitlement is recorded for fulfillment through the existing Premium service; not itself an active subscription.
create table public.community_vote_premium_entitlements (
 user_id uuid not null references auth.users(id) on delete cascade,
 completed_day date not null, days integer not null default 10 check(days=10),
 fulfilled_at timestamptz, primary key(user_id,completed_day)
);
alter table public.community_vote_premium_entitlements enable row level security;
revoke all on public.community_vote_premium_entitlements from public,anon,authenticated;
grant select,insert,update on public.community_vote_premium_entitlements to service_role;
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
 today date;
 cycle integer; streak_n integer; held integer; monthly integer;
 last_vote timestamptz;
 paid integer := 0;
begin
 if current_user <> 'service_role' then raise exception 'service role required'; end if;
 if p_event_id is null or length(p_event_id) not between 1 and 128 or p_token is null then raise exception 'invalid event'; end if;
 select * into cfg from public.community_vote_providers where provider=p_provider for share;
 if not found or not cfg.enabled then return jsonb_build_object('status','disabled'); end if;
 select * into intent from public.community_vote_intents where token=p_token and provider=p_provider for update;
 if not found then return jsonb_build_object('status','unknown_token'); end if;
 if p_claim_user is not null and (not cfg.self_claim_allowed or intent.user_id<>p_claim_user) then return jsonb_build_object('status','not_allowed'); end if;
 -- Global per-account serialization also covers concurrent callbacks from different providers.
 select * into bal from public.community_vote_balances where user_id=intent.user_id for update;
 if not found or bal.suspended then return jsonb_build_object('status','not_enrolled_or_suspended'); end if;
 select * into prev from public.community_vote_events where (provider=p_provider and event_id=p_event_id) or token=p_token limit 1;
 if found then
   if prev.user_id<>intent.user_id or prev.token<>p_token then raise exception 'event ownership mismatch'; end if;
   return jsonb_build_object('status','duplicate','coin_delta',0);
 end if;
 t:=clock_timestamp(); today:=(t at time zone 'UTC')::date;
 if (intent.created_at at time zone 'UTC')::date<>today then return jsonb_build_object('status','expired'); end if;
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
 -- Require the full configured daily set. Disabled sites never count.
 -- Activation must be reviewed separately; all providers are disabled by default.
 insert into public.community_vote_events(provider,event_id,token,user_id,received_at,confirmation_method)
 values(p_provider,p_event_id,p_token,intent.user_id,t,case when p_claim_user is null then 'verified' else 'self_confirmed' end);
 if bal.last_completed<today-1 then
   bal.cycle_day:=0; bal.streak:=0; bal.pending_coins:=0; bal.monthly_paid:=0; bal.last_completed:=null;
   update public.community_vote_balances set cycle_day=0,streak=0,pending_coins=0,monthly_paid=0,last_completed=null where user_id=intent.user_id;
 end if;
 if bal.last_completed is distinct from today and (select count(*) from public.community_vote_providers where enabled and provider in ('vote4us','webgamejp','browsergamestop','browsermmorpg','arena_top100','browsergameradar'))=6 and not exists(
   select 1 from public.community_vote_providers p where p.enabled and not exists(
     select 1 from public.community_vote_events e where e.provider=p.provider and e.user_id=intent.user_id and (e.received_at at time zone 'UTC')::date=today
   )
 ) then
   cycle:=bal.cycle_day+1; streak_n:=bal.streak+1; monthly:=bal.monthly_paid;
   held:=bal.pending_coins+case when cycle in (2,4) then 3 when cycle=7 then 4 else 0 end;
   if cycle=7 then paid:=held; held:=0; cycle:=0; end if;
   if streak_n=30 then
     paid:=45-monthly; held:=0; cycle:=0; streak_n:=0;
     insert into public.community_vote_premium_entitlements(user_id,completed_day) values(intent.user_id,today);
     monthly:=0;
   else monthly:=monthly+paid; end if;
   if paid>0 then
     perform public.apply_coin_delta(intent.user_id,paid,'community_vote_reward',
       jsonb_build_object('system_key','community_challenge_'||today::text,'category','community_vote','completed_day',today));
   end if;
   update public.community_vote_events set credited_coins=paid where token=p_token;
   update public.community_vote_balances set last_completed=today,cycle_day=cycle,streak=streak_n,pending_coins=held,monthly_paid=monthly where user_id=intent.user_id;
 end if;
 return jsonb_build_object('status',case when p_claim_user is null then 'verified' else 'self_confirmed' end,'coin_delta',paid);
end $$;
revoke all on function public.apply_verified_community_vote_v1(text,text,uuid,uuid) from public,anon,authenticated;
grant execute on function public.apply_verified_community_vote_v1(text,text,uuid,uuid) to service_role;
-- Authenticated edge function supplies the user ID from a validated session, never from client input.
create function public.start_community_vote_claim_v1(p_user uuid,p_provider text)
returns jsonb language plpgsql security invoker set search_path=public,pg_temp as $$
declare cfg public.community_vote_providers%rowtype; i public.community_vote_intents%rowtype;
begin
 if current_user <> 'service_role' then raise exception 'service role required'; end if;
 select * into cfg from public.community_vote_providers where provider=p_provider for share;
 if not found or not cfg.enabled then return jsonb_build_object('status','disabled'); end if;
 if not exists(select 1 from auth.users where id=p_user and not is_anonymous and email_confirmed_at is not null and deleted_at is null) then return jsonb_build_object('status','ineligible'); end if;
 if not exists(select 1 from public.community_vote_balances where user_id=p_user and not suspended) then return jsonb_build_object('status','not_enrolled_or_suspended'); end if;
 perform pg_advisory_xact_lock(hashtextextended(p_user::text||':'||p_provider,0));
 select * into i from public.community_vote_intents where user_id=p_user and provider=p_provider and expires_at>now() and (created_at at time zone 'UTC')::date=(now() at time zone 'UTC')::date and not exists(select 1 from public.community_vote_events e where e.token=community_vote_intents.token) order by created_at desc limit 1;
 if not found then insert into public.community_vote_intents(user_id,provider) values(p_user,p_provider) returning * into i; end if;
 return jsonb_build_object('status','started','token',i.token,'claim_after',i.created_at+interval '30 seconds','expires_at',i.expires_at);
end $$;
revoke all on function public.start_community_vote_claim_v1(uuid,text) from public,anon,authenticated;
grant execute on function public.start_community_vote_claim_v1(uuid,text) to service_role;
-- Only the trusted session-validating endpoint may enroll an account after explicit consent.
create function public.enroll_community_vote_v1(p_user uuid)
returns void language plpgsql security invoker set search_path=public,pg_temp as $$
begin
 if current_user <> 'service_role' then raise exception 'service role required'; end if;
 if not exists(select 1 from auth.users where id=p_user and not is_anonymous and email_confirmed_at is not null and deleted_at is null) then raise exception 'ineligible'; end if;
 insert into public.community_vote_balances(user_id) values(p_user) on conflict do nothing;
end $$;
revoke all on function public.enroll_community_vote_v1(uuid) from public,anon,authenticated;
grant execute on function public.enroll_community_vote_v1(uuid) to service_role;
commit;
