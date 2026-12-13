begin;
-- Optional self-confirmation only: never write challenge events, balances or rewards.
create table public.community_vote_optional_rating (
 user_id uuid primary key references auth.users(id) on delete cascade,
 confirmed_at timestamptz not null
);
alter table public.community_vote_optional_rating enable row level security;
revoke all on public.community_vote_optional_rating from public,anon,authenticated;
grant select,insert,update on public.community_vote_optional_rating to service_role;
create function public.community_vote_optional_rating_v1(p_user uuid,p_action text,p_token uuid default null)
returns jsonb language plpgsql security invoker set search_path='' as $body$
declare i public.community_vote_intents%rowtype; last_rating timestamptz; t timestamptz;
begin
 if current_user<>'service_role' then raise exception 'service role required';end if;
 if not exists(select 1 from auth.users where id=p_user and not is_anonymous and email_confirmed_at is not null and deleted_at is null) then return jsonb_build_object('status','ineligible');end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('optional-rating:'||p_user::text,0));
 t:=clock_timestamp();
 select confirmed_at into last_rating from public.community_vote_optional_rating where user_id=p_user;
 -- Five-day in-game display interval, not a statement of external voting eligibility.
 if last_rating is not null and t<last_rating+interval '120 hours' then
   return jsonb_build_object('status','completed','confirmed_at',last_rating,'next_at',last_rating+interval '120 hours');
 end if;
 if p_action='claim' then
   select * into i from public.community_vote_intents where token=p_token and user_id=p_user and provider='onlinesportmanagers';
   if not found or i.expires_at<=t or (last_rating is not null and i.created_at<=last_rating) then return jsonb_build_object('status','expired'); end if;
   if t<i.created_at+interval '30 seconds' then return jsonb_build_object('status','too_early');end if;
   insert into public.community_vote_optional_rating(user_id,confirmed_at) values(p_user,t)
   on conflict(user_id) do update set confirmed_at=excluded.confirmed_at;
   return jsonb_build_object('status','completed','confirmed_at',t,'next_at',t+interval '120 hours');
 end if;
 if p_action not in ('status','start') then return jsonb_build_object('status','invalid_action');end if;
 select * into i from public.community_vote_intents where user_id=p_user and provider='onlinesportmanagers' and expires_at>t and (last_rating is null or created_at>last_rating) order by created_at desc limit 1;
 if not found then
   if p_action='status' then return jsonb_build_object('status','available','confirmed_at',last_rating);end if;
   insert into public.community_vote_intents(user_id,provider,created_at,expires_at) values(p_user,'onlinesportmanagers',t,t+interval '30 minutes') returning * into i;
 end if;
 return jsonb_build_object('status','started','token',i.token,'claim_after',i.created_at+interval '30 seconds','expires_at',i.expires_at,'confirmed_at',last_rating);
end $body$;
revoke all on function public.community_vote_optional_rating_v1(uuid,text,uuid) from public,anon,authenticated;
grant execute on function public.community_vote_optional_rating_v1(uuid,text,uuid) to service_role;
commit;