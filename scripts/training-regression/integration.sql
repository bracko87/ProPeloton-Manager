\set ON_ERROR_STOP on
-- Disposable fixture database only. These are synthetic riders and representative tables.
-- Actual daily/weekly/fatigue/attribute functions and training triggers are loaded below.
create schema private;
create table public.clubs(id uuid primary key,country_code text default 'DE',club_type text default 'main',deleted_at timestamptz);
create table public.riders(id uuid primary key,birth_date date default '1978-01-01',availability_status text default 'fit',fatigue integer default 50,fatigue_updated_on date,consecutive_heavy_days int default 0,unavailable_until date,unavailable_reason text,morale int default 50,overall int default 50,potential int default 90,sprint int default 50,climbing int default 50,time_trial int default 50,endurance int default 50,flat int default 50,recovery int default 50,resistance int default 50,race_iq int default 50,teamwork int default 50);
create table public.club_riders(club_id uuid,rider_id uuid);
create table public.rider_regular_training_plans(rider_id uuid,club_id uuid,focus_code text,intensity text,auto_when_free boolean default true,preferred_days int[],is_active boolean default true,updated_at timestamptz default now(),created_at timestamptz default now());
create table public.club_regular_training_defaults(club_id uuid,team_scope text default 'first_team',focus_code text,intensity text,auto_when_free boolean default true,updated_at timestamptz default now(),created_at timestamptz default now());
create table public.rider_regular_training_daily_plans(id uuid primary key default gen_random_uuid(),club_id uuid,rider_id uuid,plan_date date,focus_code text,intensity text,source_type text,source_staff_id uuid,decision_quality_score numeric,coach_availability_factor numeric,fatigue_snapshot int,projected_fatigue_after int,decision_reason_json jsonb,status text default 'planned',updated_at timestamptz,consumed_at timestamptz);
create table public.rider_regular_training_management(club_id uuid,rider_id uuid,management_mode text);
create table public.club_regular_training_automation(club_id uuid,is_enabled boolean,manager_role text,manager_staff_id uuid);
create table public.rider_daily_activity(rider_id uuid,activity_date date,participated boolean,source text,source_id uuid,activity_type text,intensity text,fatigue_load int,recovery_bonus int,metadata jsonb,primary key(rider_id,activity_date));
create table public.rider_health_cases(id uuid primary key default gen_random_uuid(),rider_id uuid,status text,training_blocked boolean,created_at timestamptz default now(),case_type text,severity text,started_on date,case_code text);
create table public.training_camp_bookings(id uuid primary key,status text,start_date date,end_date date);
create table public.training_camp_participants(booking_id uuid,rider_id uuid);
create table public.races(id uuid primary key,start_date date,end_date date);
create table public.race_preparations(id uuid primary key,race_id uuid,participating_club_id uuid,status text);
create table public.race_preparation_riders(race_preparation_id uuid,rider_id uuid);
create table public.race_stages(race_id uuid,stage_date date,weather_cancelled boolean);
create table public.race_stage_authoritative_runs(simulation_run_id uuid,stage_id uuid);
create table public.race_stage_rider_states(simulation_run_id uuid,rider_id uuid,stage_status text);
create table public.rider_attribute_progress_bank(rider_id uuid,attribute_code text,progress_points numeric,updated_at timestamptz,created_at timestamptz,primary key(rider_id,attribute_code));
create table public.weekly_rider_development_log(week_start_date date,week_end_date date,processed_at timestamptz,primary key(week_start_date,week_end_date));
create table public.rider_weekly_skill_changes(week_start_date date,week_end_date date,rider_id uuid,attribute_code text,old_value smallint,new_value smallint,delta_value smallint,processed_at timestamptz,primary_source text,source_summary jsonb,changed_attributes jsonb,positive_changes int,negative_changes int,total_net_change int,overall_delta int);
-- Neutral deterministic peripheral effects; no external APIs or real club state.
create function public.get_current_game_date_date() returns date language sql stable as $$ select '2000-01-10'::date $$;
create function public.get_regular_training_weather_state(text,date) returns table(weather_state text,weather_modifier numeric) language sql as $$ select 'normal'::text,1::numeric $$;
create function public.get_head_coach_effects(uuid) returns table(training_efficiency_multiplier numeric,development_multiplier numeric,youth_dev_multiplier numeric,overload_risk_multiplier numeric) language sql as $$ select 1::numeric,1::numeric,1::numeric,1::numeric $$;
create function public.get_team_doctor_effects(uuid) returns table(risk_multiplier numeric,recovery_duration_multiplier numeric,daily_recovery_bonus int,fatigue_floor_reduction int) language sql as $$ select 1::numeric,1::numeric,0,0 $$;
create function public.get_rider_travel_fatigue_impacts_for_date_v1(date) returns table(rider_id uuid,travel_fatigue_delta int) language sql as $$ select null::uuid,0 where false $$;
create function public.team_residential_campus_active_v1(uuid) returns boolean language sql as $$ select false $$;
create function public.health_get_medical_center_risk_multiplier_v1(uuid) returns numeric language sql as $$ select 1::numeric $$;
create function public.training_center_training_risk_multiplier_v1(uuid) returns numeric language sql as $$ select 1::numeric $$;
create function private.race_night_recovery_for_date_v2(date,integer,integer,integer) returns integer language sql as $$ select 11 $$;
create function public.create_rider_health_case(uuid,text,text,text,text,date,int,int,smallint) returns void language plpgsql as $$ begin raise exception 'unexpected random medical case in neutral fixture'; end $$;
create function public.get_youth_academy_effects(uuid) returns table(is_developing_team boolean,youth_off_focus_decay_reduction_bps int,youth_regular_training_development_bonus_bps int) language sql as $$ select false,0,0 $$;
create function public.specialist_training_bonus_bps_v1(uuid,text) returns integer language sql as $$ select 0 $$;
create function public.get_training_center_effects(uuid) returns table(training_center_level int,coaching_effectiveness_bonus_bps int,training_development_bonus_bps int,training_fatigue_reduction_points int,training_risk_reduction_bps int) language sql as $$ select 0,0,0,0,0 $$;
\ir production-baseline.sql
\ir integration-functions.sql
create trigger trn_staff before insert on public.rider_daily_activity for each row execute function public.trg_apply_regular_training_staff_boosts();
create trigger trn_specialist before insert on public.rider_daily_activity for each row execute function public.trg_apply_specialist_facility_regular_training_v1();
create trigger trn_center before insert on public.rider_daily_activity for each row execute function public.trg_apply_training_center_regular_training_v1();
create trigger trn_youth before insert on public.rider_daily_activity for each row execute function public.trg_apply_youth_academy_regular_training_v1();
\ir ../../supabase/patches/trn-001-002.sql

create function public.trn_id(n integer) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid $$;
insert into public.clubs(id) values (trn_id(100)),(trn_id(101));
insert into public.riders(id) select trn_id(n) from generate_series(1,16) n;
insert into public.club_riders select trn_id(case when n=1 then 100 else 101 end),trn_id(n) from generate_series(1,16) n;
insert into public.club_regular_training_defaults(club_id,focus_code,intensity) values(trn_id(100),'general','recovery');
insert into public.rider_regular_training_plans(rider_id,club_id,focus_code,intensity)
select trn_id(n),trn_id(101),focus,intensity from (values (2,'sprint','recovery'),(3,'recovery','normal'),(4,'day_off','hard'),(5,'endurance','normal'),(6,'resistance','normal'),(7,'race_iq','normal'),(8,'teamwork','normal'),(9,'general','normal'),(10,'climbing','hard'),(11,'climbing','hard'),(12,'climbing','hard')) p(n,focus,intensity);
update public.riders set availability_status='injured',unavailable_until='2000-01-15',unavailable_reason='injury' where id=trn_id(10);
insert into public.rider_health_cases(rider_id,status,training_blocked,case_type,severity,started_on) values(trn_id(11),'active',true,'injury','minor','2000-01-08');
insert into public.rider_daily_activity(rider_id,activity_date,participated,source,activity_type,intensity,fatigue_load,recovery_bonus,metadata) values (trn_id(12),'2000-01-09',true,'race','race','normal',10,0,'{}');
insert into public.club_regular_training_automation values(trn_id(101),true,'head_coach',trn_id(500));
insert into public.rider_regular_training_daily_plans(club_id,rider_id,plan_date,focus_code,intensity,source_type,source_staff_id)
values(trn_id(101),trn_id(13),'2000-01-09','climbing','recovery','head_coach',trn_id(500)),
(trn_id(101),trn_id(14),'2000-01-09','flat','recovery','manual_override',null),
(trn_id(101),trn_id(15),'2000-01-09','sprint','hard','head_coach',trn_id(500)),
(trn_id(101),trn_id(16),'2000-01-09','sprint','hard','head_coach',trn_id(500));
insert into public.training_camp_bookings values(trn_id(600),'active','2000-01-08','2000-01-11');
insert into public.training_camp_participants values(trn_id(600),trn_id(15));
insert into public.races values(trn_id(601),'2000-01-09','2000-01-09');
insert into public.race_preparations values(trn_id(602),trn_id(601),trn_id(101),'submitted');
insert into public.race_preparation_riders values(trn_id(602),trn_id(16));
insert into public.race_stages values(trn_id(601),'2000-01-09',false);
select public.process_daily_coach_regular_training_v1('2000-01-09');
select public.process_daily_regular_training_base_head_coach_v1();
do $$
begin
  if (select count(*) from public.rider_daily_activity where activity_type='recovery' and metadata->>'development_eligible'='false' and fatigue_load=0 and (metadata->>'development_value_base')::numeric=0) <> 6 then raise exception 'recovery activity rows incorrect'; end if;
  if (select count(*) from public.rider_daily_activity where rider_id in (trn_id(1),trn_id(2),trn_id(3),trn_id(13),trn_id(14)) and recovery_bonus=2) <> 5 then raise exception 'recovery bonus incorrect'; end if;
  if (select recovery_bonus from public.rider_daily_activity where rider_id=trn_id(4))<>3 then raise exception 'day off changed'; end if;
  if (select count(*) from public.rider_daily_activity where rider_id in(trn_id(10),trn_id(11),trn_id(15),trn_id(16)))<>0 then raise exception 'medical/race/camp skip failed'; end if;
  if (select count(*) from public.rider_daily_activity)<>12 then raise exception 'expected twelve activities'; end if;
  if (select count(*) from public.rider_regular_training_daily_plans where status='consumed')<>2 then raise exception 'coach/override not consumed'; end if;
  if (select count(*) from public.rider_regular_training_daily_plans where status='skipped')<>2 then raise exception 'coach skip wrong'; end if;
end $$;
select public.process_daily_coach_regular_training_v1('2000-01-09');
select public.process_daily_regular_training_base_head_coach_v1();
select public.process_daily_fatigue();
do $$ begin
  if (select count(*) from public.riders where id in(trn_id(1),trn_id(2),trn_id(3),trn_id(13),trn_id(14)) and fatigue=35)<>5 then raise exception 'recovery net fatigue expected 35'; end if;
  if (select fatigue from public.riders where id=trn_id(4))<>34 then raise exception 'day off net fatigue expected 34'; end if;
  if (select count(*) from public.rider_daily_activity)<>12 then raise exception 'duplicate daily activity'; end if;
end $$;
create table public.trn_fatigue_snapshot as select id,fatigue from public.riders;
select public.process_daily_fatigue();
do $$ begin
  if exists(select id,fatigue from public.riders except select id,fatigue from public.trn_fatigue_snapshot) then raise exception 'fatigue processing not idempotent'; end if;
end $$;
select public.process_weekly_rider_development_for_window('2000-01-03','2000-01-09');
do $$
declare n int; f text; expected numeric; actual numeric; target numeric;
begin
  for n,f in select * from (values (5,'endurance'),(6,'resistance'),(7,'race_iq'),(8,'teamwork')) x(n,f) loop
    select (metadata->>'development_value_base')::numeric into expected from public.rider_daily_activity where rider_id=trn_id(n);
    select sum(progress_points),max(progress_points) filter(where attribute_code=f) into actual,target from public.rider_attribute_progress_bank where rider_id=trn_id(n);
    if abs(actual-expected)>0.00000001 or abs(target-expected*0.4)>0.00000001 then raise exception 'weekly allocation incorrect: % % % %',f,expected,actual,target; end if;
  end loop;
  if exists(select 1 from public.rider_attribute_progress_bank where rider_id in(trn_id(1),trn_id(2),trn_id(3),trn_id(4),trn_id(13),trn_id(14)) and progress_points>0) then raise exception 'recovery earned skill progress'; end if;
end $$;
create table public.trn_bank_snapshot as select rider_id,attribute_code,progress_points from public.rider_attribute_progress_bank;
select public.process_weekly_rider_development_for_window('2000-01-03','2000-01-09');
do $$ begin
  if exists(select rider_id,attribute_code,progress_points from public.rider_attribute_progress_bank except select * from public.trn_bank_snapshot) then raise exception 'weekly progression applied twice'; end if;
end $$;
\echo PASS: full daily processors, four live boost triggers, daily fatigue settlement and weekly progression functions on synthetic fixture; repeat processing safe.
