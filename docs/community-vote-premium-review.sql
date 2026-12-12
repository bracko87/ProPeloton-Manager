-- Apply only after the challenge schema. Preserve the welcome-trial and paid subscription contracts.
begin;
alter table public.community_vote_premium_entitlements add column starts_at timestamptz, add column ends_at timestamptz,
 add constraint community_vote_premium_window check ((starts_at is null and ends_at is null) or (starts_at is not null and ends_at=starts_at+interval '240 hours'));
-- Claim earned vouchers only when paid access is inactive. Serialize concurrent claims.
create function public.redeem_community_vote_premium_v1(p_user uuid)
returns jsonb language plpgsql security definer set search_path='' as $grant$
declare v_day date; v_start timestamptz; v_end timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'service role required'; end if;
 if not exists(select 1 from auth.users where id=p_user and not is_anonymous and email_confirmed_at is not null and deleted_at is null) then return jsonb_build_object('status','ineligible'); end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('community-premium:'||p_user::text,0));
 if public.user_has_paid_premium_access_v1(p_user) then return jsonb_build_object('status','stored_until_paid_access_ends'); end if;
 select completed_day into v_day from public.community_vote_premium_entitlements where user_id=p_user and starts_at is null order by completed_day limit 1 for update;
 if not found then return jsonb_build_object('status','no_voucher'); end if;
 select greatest(now(),coalesce((select max(expires_at) from public.premium_welcome_trials_v1 where user_id=p_user),now()),coalesce((select max(ends_at) from public.community_vote_premium_entitlements where user_id=p_user),now())) into v_start;
 v_end:=v_start+interval '240 hours';
 update public.community_vote_premium_entitlements set starts_at=v_start,ends_at=v_end,fulfilled_at=now() where user_id=p_user and completed_day=v_day;
 return jsonb_build_object('status','redeemed','starts_at',v_start,'ends_at',v_end);
end $grant$;
revoke all on function public.redeem_community_vote_premium_v1(uuid) from public,anon,authenticated;
grant execute on function public.redeem_community_vote_premium_v1(uuid) to service_role;
create or replace function public.user_has_premium_access_v1(p_user_id uuid)
returns boolean language sql stable security definer set search_path='' as $access$
 select public.user_has_paid_premium_access_v1(p_user_id)
 or exists(select 1 from public.premium_welcome_trials_v1 t where t.user_id=p_user_id and t.expires_at>now())
 or exists(select 1 from public.community_vote_premium_entitlements e where e.user_id=p_user_id and e.starts_at<=now() and e.ends_at>now());
$access$;
create or replace function public.get_my_premium_status()
returns table(access_tier text,is_premium boolean,plan_code text,plan_name text,stripe_status text,access_until timestamptz,cancel_at_period_end boolean,current_period_end timestamptz,coins_per_paid_invoice integer)
language sql stable security definer set search_path='' as $status$
select case when public.user_has_premium_access_v1(auth.uid()) then 'premium' else 'free' end,
public.user_has_premium_access_v1(auth.uid()),s.plan_code,p.name,
case when public.user_has_paid_premium_access_v1(auth.uid()) then coalesce(s.stripe_status,'free') when greatest(t.expires_at,e.ends_at)>now() then 'free_trial' else coalesce(s.stripe_status,'free') end,
case when public.user_has_paid_premium_access_v1(auth.uid()) then s.access_until when greatest(t.expires_at,e.ends_at)>now() then greatest(t.expires_at,e.ends_at) else s.access_until end,
coalesce(s.cancel_at_period_end,false),s.current_period_end,
case when public.user_has_paid_premium_access_v1(auth.uid()) then coalesce(p.coins_per_paid_invoice,0) else 0 end
from (select auth.uid() user_id) me
left join public.user_premium_subscriptions s on s.user_id=me.user_id
left join public.premium_plans p on p.code=s.plan_code
left join public.premium_welcome_trials_v1 t on t.user_id=me.user_id
left join lateral (select max(ends_at) ends_at from public.community_vote_premium_entitlements where user_id=me.user_id and starts_at<=now() and ends_at>now()) e on true;
$status$;
commit;
