\set ON_ERROR_STOP on
do $$ begin
 if current_database() <> 'ppm_weekly_training_test' or inet_server_port() is distinct from 55432 then raise exception 'Isolated test database required'; end if;
end $$;
begin;
create schema auth;
create role anon nologin;
create role authenticated nologin;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid',true),'')::uuid $$;
create table public.clubs(id uuid,owner_user_id uuid,deleted_at timestamptz);
create table public.club_riders(club_id uuid,rider_id uuid);
create table public.rider_weekly_skill_changes(rider_id uuid,attribute_code text,week_start_date date,week_end_date date,source_summary jsonb,processed_at timestamptz);
create table public.rider_daily_activity(rider_id uuid,activity_date date,source text,activity_type text,metadata jsonb);
create function public.get_current_game_date_date() returns date language sql stable as $$ select date '2000-02-07' $$;
commit;
\ir read-api-candidate.sql
begin;
insert into public.clubs values('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002',null);
insert into public.club_riders values('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000003');
insert into public.rider_weekly_skill_changes values('00000000-0000-0000-0000-000000000003','__summary__','2000-01-31','2000-02-06','{"training_only_progress_v1":["sprint","endurance"],"race_days":2}',now());
insert into public.rider_daily_activity values
('00000000-0000-0000-0000-000000000003','2000-01-31','regular_training','training','{}'),
('00000000-0000-0000-0000-000000000003','2000-01-31','regular_training','training','{}'),
('00000000-0000-0000-0000-000000000003','2000-02-01','camp','training_camp','{}'),
('00000000-0000-0000-0000-000000000003','2000-02-02','camp','training_camp','{"missed_day":true}'),
('00000000-0000-0000-0000-000000000003','2000-02-03','race','race','{}');
set local role authenticated;
do $$
declare c uuid:='00000000-0000-0000-0000-000000000001'; r uuid:='00000000-0000-0000-0000-000000000003'; j jsonb;
begin
 perform set_config('test.uid','00000000-0000-0000-0000-000000000002',true);
 j:=public.get_rider_weekly_training_report_v1(c,r);
 if j is distinct from '{"week_start":"2000-01-31","week_end":"2000-02-06","regular_training_days":1,"camp_days":1,"skills":["sprint","endurance"]}'::jsonb then raise exception 'Unexpected report: %',j; end if;
 raise notice 'PASS: owner report, distinct days, missed camp and race exclusion, sanitized skills';
 perform set_config('test.uid','00000000-0000-0000-0000-000000000004',true);
 begin
 perform public.get_rider_weekly_training_report_v1(c,r);
 raise exception 'Unauthorized access accepted';
 exception when insufficient_privilege then raise notice 'PASS: non-owner denied'; end;
end $$;
reset role;
rollback;
begin;
drop function public.get_rider_weekly_training_report_v1(uuid,uuid);
drop function public.get_current_game_date_date();
drop table public.rider_daily_activity,public.rider_weekly_skill_changes,public.club_riders,public.clubs;
drop schema auth cascade;
drop role authenticated;
drop role anon;
commit;
