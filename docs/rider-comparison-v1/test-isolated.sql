\set ON_ERROR_STOP on
begin;
create schema auth;
create role anon;
create role authenticated;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid',true),'')::uuid $$;
create table public.clubs(id uuid primary key,owner_user_id uuid);
create table public.riders(id uuid primary key,display_name text,first_name text,last_name text);
create table public.club_riders(club_id uuid,rider_id uuid);
create table public.rider_scout_reports(club_id uuid,rider_id uuid);
create table public.transfer_shortlist(club_id uuid,target_id uuid,target_type text,removed_at timestamptz);
create function public.get_my_primary_club_id() returns uuid language sql stable as $$ select id from public.clubs where owner_user_id=auth.uid() order by id limit 1 $$;
create function public.get_external_rider_profile(p_rider_id uuid) returns jsonb language sql stable as $$
select jsonb_build_object('profile',jsonb_build_object('id',p_rider_id,'salary',99999,'marketValue',999999,'displayName','Test rider'),'publicView',jsonb_build_object('overall',jsonb_build_object('exact',99)), 'scoutReport',case when p_rider_id='00000000-0000-0000-0000-000000000012' then jsonb_build_object('report',jsonb_build_object('overall',jsonb_build_object('label','70–80'))) else null end)
$$;
\ir secure-comparison-candidate.sql
insert into clubs values ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000100'),('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000200');
insert into riders select ('00000000-0000-0000-0000-0000000000'||n)::uuid,'Rider '||n,null,null from generate_series(11,16) n;
insert into club_riders values ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011');
insert into rider_scout_reports values ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000012'),('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000015');
insert into transfer_shortlist values ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000013','rider',null),('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000014','rider',now());
grant usage on schema auth to authenticated;
set local role authenticated;
select set_config('test.uid','00000000-0000-0000-0000-000000000100',true);
do $$
declare p jsonb; n int; rid uuid;
begin
 select count(*) into n from public.get_rider_comparison_options_v1();
 if n<>3 then raise exception 'Eligible count mismatch: %',n; end if;
 p:=public.get_rider_comparison_profile_v1('00000000-0000-0000-0000-000000000011');
 if p#>>'{metrics,overall,exact}' is distinct from '99' then raise exception 'Own metrics missing'; end if;
 p:=public.get_rider_comparison_profile_v1('00000000-0000-0000-0000-000000000012');
 if p#>>'{metrics,overall,label}' is distinct from '70–80' or p#>>'{metrics,overall,exact}' is not null then raise exception 'Scout precision failure'; end if;
 p:=public.get_rider_comparison_profile_v1('00000000-0000-0000-0000-000000000013');
 if p->'metrics' is distinct from '{}'::jsonb then raise exception 'Shortlist leak'; end if;
 if p->'profile' ? 'salary' or p->'profile' ? 'marketValue' or p#>>'{profile,displayName}' is distinct from 'Test rider' then raise exception 'Shortlist profile allowlist failure'; end if;
 foreach rid in array array['00000000-0000-0000-0000-000000000014'::uuid,'00000000-0000-0000-0000-000000000015'::uuid,'00000000-0000-0000-0000-000000000016'::uuid] loop
 begin perform public.get_rider_comparison_profile_v1(rid); raise exception 'Unauthorized rider accepted'; exception when insufficient_privilege then null; end;
 end loop;
 raise notice 'PASS: eligibility, own metrics, scouting precision, shortlist masking, removed shortlist, other club report, unrelated rider';
end $$;
rollback;
