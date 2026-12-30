-- Review candidate: no scheduler or persistent data changes.
create or replace function public.get_rider_comparison_options_v1()
returns table(rider_id uuid, display_name text, is_own boolean, is_scouted boolean, is_shortlisted boolean)
language sql stable security definer set search_path = ''
as $$
with scope as (select public.get_my_primary_club_id() as id where auth.uid() is not null),
own as (select distinct cr.rider_id from public.club_riders cr join public.clubs c on c.id=cr.club_id where c.owner_user_id=auth.uid() and auth.uid() is not null),
scouted as (select distinct s.rider_id from public.rider_scout_reports s join scope on scope.id=s.club_id),
shortlisted as (select distinct s.target_id as rider_id from public.transfer_shortlist s join scope on scope.id=s.club_id where s.target_type='rider' and s.removed_at is null),
eligible as (select rider_id from own union select rider_id from scouted union select rider_id from shortlisted)
select r.id, coalesce(nullif(trim(concat_ws(' ',r.first_name,r.last_name)),''),r.display_name), o.rider_id is not null, s.rider_id is not null, l.rider_id is not null
from eligible e join public.riders r on r.id=e.rider_id
left join own o on o.rider_id=e.rider_id left join scouted s on s.rider_id=e.rider_id left join shortlisted l on l.rider_id=e.rider_id
order by 2,1
$$;
revoke all on function public.get_rider_comparison_options_v1() from public, anon;
grant execute on function public.get_rider_comparison_options_v1() to authenticated;

create or replace function public.get_rider_comparison_profile_v1(p_rider_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  eligibility record;
  payload jsonb;
  safe_profile jsonb;
begin
  if auth.uid() is null then raise exception 'Not authenticated'; end if;
  select * into eligibility from public.get_rider_comparison_options_v1() e where e.rider_id=p_rider_id;
  if not found then raise exception 'Rider not eligible for comparison' using errcode='42501'; end if;
  payload := public.get_external_rider_profile(p_rider_id);
  if eligibility.is_own then
    return jsonb_build_object('profile',payload->'profile','metrics',payload->'publicView','source','own');
  elsif eligibility.is_scouted and jsonb_typeof(payload->'scoutReport'->'report') = 'object' then
    return jsonb_build_object('profile',payload->'profile','metrics',payload->'scoutReport'->'report','source','scouted');
  end if;
  select coalesce(jsonb_object_agg(k,v),'{}'::jsonb) into safe_profile
  from jsonb_each(payload->'profile') as fields(k,v)
  where k in ('id','firstName','lastName','displayName','countryCode','role','birthDate','ageYears','imageUrl');
  return jsonb_build_object('profile',safe_profile,'metrics','{}'::jsonb,'source','shortlist');
end;
$$;
revoke all on function public.get_rider_comparison_profile_v1(uuid) from public, anon;
grant execute on function public.get_rider_comparison_profile_v1(uuid) to authenticated;
