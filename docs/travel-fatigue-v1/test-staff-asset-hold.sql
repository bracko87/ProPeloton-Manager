\set ON_ERROR_STOP on
begin;
do $$ begin
 if exists(select 1 from public.clubs) or exists(select 1 from public.races) or exists(select 1 from public.riders) then raise exception 'Disposable empty database required'; end if;
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false then raise exception 'Expected disabled engine'; end if;
end $$;
-- Seed reference data inside the rollback-only fixture.
insert into public.month_definitions(month_number,month_name,days_in_month) values
(1,'January',31),(2,'February',28),(3,'March',31),(4,'April',30),(5,'May',31),(6,'June',30),(7,'July',31),(8,'August',31),(9,'September',30),(10,'October',31),(11,'November',30),(12,'December',31)
on conflict (month_number) do nothing;
insert into public.game_state(id,season_number,month_number,day_number,hour_number,minute_number,is_paused)
values (true,1,2,15,8,0,true);
do $$ begin
 if public.get_current_game_date_date() is distinct from date '2000-02-15' or public._get_current_game_clock_ts() is distinct from timestamp '2000-02-15 08:00' then
 raise exception 'Fixture game clock mismatch';
 end if;
end $$;
insert into public.countries(code,name) values ('DE','Germany') on conflict (code) do nothing;
-- Synthetic starter catalogue; normal club provisioning remains enabled.
insert into public.sponsor_companies(name,sponsor_kind,country_code,is_test)
select n,'technical','DE',true from unnest(array['Cannondalea','Fulcram','Spacialized','Campagnola','Skott']) n;
insert into public.equipment_catalog(item_key,display_name,equipment_kind,equipment_category,brand_company_id)
select 'travel_fixture_'||v.category,v.model,'durable',v.category,s.id
from (values ('frame','Cannondalea','Meridian Core'),('wheelset','Fulcram','NeraCore F40'),('tires','Spacialized','BaseWay Road'),('groupset','Campagnola','Axiom Gearset 120'),('helmet','Skott','CityRace Comp'),('shoes','Spacialized','BaseLock Road')) v(category,brand,model)
join public.sponsor_companies s on s.name=v.brand;
-- Synthetic roster reference data, not production balancing values.
insert into public.first_names_master(country_code,first_name)
select 'DE',n from unnest(array['Paul','Max','Felix','Jonas','Lukas','Leon','Jan','Tim','Erik','David']) n;
insert into public.last_names_master(country_code,last_name)
select 'DE',n from unnest(array['Weber','Fischer','Wagner','Becker','Hoffmann','Schulz','Koch','Bauer','Richter','Wolf']) n;
insert into public.team_tier_balance_profiles(tier_key,avg_overall_min,avg_overall_target,avg_overall_max,rider_min_overall,rider_max_overall,rare_cap_overall,normal_salary_min,normal_salary_max,leader_salary_min,leader_salary_max,squad_market_value_min,squad_market_value_max)
select k,50,60,70,40,75,80,1000,2000,2000,4000,1000000,2000000 from unnest(array['worldteam','amateur','proteam','continental']) k;
insert into public.starting_roster_role_profiles(slot_no,role_group_key,rider_role,role_label,skill_profile,is_leader,is_young_talent) values
(1,'leader','Leader','Leader','leader',true,false),
(2,'sprinter','Sprinter','Sprinter','sprinter',false,false),
(3,'climber','Climber','Climber','climber',false,false),
(4,'rouleur','All-rounder','Rouleur','rouleur',false,false),
(5,'rouleur','All-rounder','Rouleur','rouleur',false,false),
(6,'young_talent','All-rounder','Young talent','young_talent',false,true),
(7,'domestique','Domestique','Domestique','domestique',false,false),
(8,'domestique','Domestique','Domestique','domestique',false,false),
(9,'domestique','Domestique','Domestique','domestique',false,false),
(10,'breakaway','Breakaway','Breakaway','breakaway',false,false);
insert into public.clubs(id,name,country_code,primary_color,secondary_color,is_ai,club_tier,logo_path)
values ('10000000-0000-0000-0000-000000000001','Travel Fixture Club','DE','#112233','#FFFFFF',true,'worldteam','fixtures/travel-test.png');
insert into public.riders(id,country_code,first_name,last_name,role,sprint,climbing,time_trial,endurance,flat,recovery,resistance,race_iq,teamwork,potential,birth_date)
values ('20000000-0000-0000-0000-000000000001','DE','Fixture','Rider','Domestique',60,60,60,60,60,60,60,60,60,70,'1975-01-01');
insert into public.club_riders(club_id,rider_id,assigned_role)
values ('10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','Domestique');
insert into public.races(id,name,country_code,category,race_type,status,start_date,end_date,planned_start_hour_number,planned_start_minute)
values ('30000000-0000-0000-0000-000000000001','Travel Fixture Race','DE','1.2','one_day','scheduled','2000-02-20','2000-02-20',12,0);
insert into public.race_category_rules(race_class_code,display_name,race_format,min_teams,target_teams,max_teams,min_riders_per_team,max_riders_per_team,prize_fund_min_cash,prize_fund_max_cash,ranking_points_enabled,application_open_days_before,application_close_days_before)
values ('1.2','Class 1.2 One-Day Race','one_day',8,14,18,4,6,15000,45000,true,90,3)
on conflict (race_class_code) do nothing;
-- Seed the already-finalized Registration V2 timeline for this synthetic race.
insert into public.race_entry_rules(race_id,race_class_code,min_teams,target_teams,max_teams,min_riders_per_team,max_riders_per_team,prize_fund_cash,applications_open_game_date,applications_close_game_date,applications_status,metadata)
values ('30000000-0000-0000-0000-000000000001','1.2',8,14,18,4,6,30000,'2000-01-21','2000-02-06','closed',
'{"registration_v2":{"version":2,"early_january":false,"application_open_game_at":"2000-01-21T00:00:00","application_close_game_at":"2000-02-06T00:00:00","preliminary_game_at":"2000-01-30T00:00:00","final_team_list_game_at":"2000-02-06T00:00:00","rider_lock_game_at":"2000-02-19T12:00:00","stage1_start_game_at":"2000-02-20T12:00:00","grandfathered_final":false}}'::jsonb)
on conflict (race_id) do update set metadata=excluded.metadata,applications_status=excluded.applications_status;
do $test$ begin
 if public.get_exact_rider_submission_deadline_game_at_v1('30000000-0000-0000-0000-000000000001') is distinct from timestamp '2000-02-19 12:00' then raise exception 'Fixture Registration V2 deadline mismatch'; end if;
end $test$;
insert into public.race_preparations(id,race_id,club_id,participating_club_id,status,startlist_status)
values ('40000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','draft','draft');
insert into public.race_preparation_riders(race_preparation_id,rider_id)
values ('40000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001');
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at)
values ('40000000-0000-0000-0000-000000000001',3,'2000-02-20 12:00');
do $test$ begin
 if private.ppm_effective_composition_deadline_v1('40000000-0000-0000-0000-000000000001',timestamp '2000-02-19 12:00') is distinct from timestamp '2000-02-16 12:00' then raise exception 'Early lock mismatch'; end if;
end $test$;
update public.game_state set day_number=16,hour_number=12 where id=true;
-- Exercise the real status transition and deferred reservation trigger.
-- Use the generated roster as well as the designated fixture rider.
insert into public.race_preparation_riders(race_preparation_id,rider_id)
select '40000000-0000-0000-0000-000000000001',cr.rider_id
from public.club_riders cr where cr.club_id='10000000-0000-0000-0000-000000000001'
and cr.rider_id<>'20000000-0000-0000-0000-000000000001'
order by cr.rider_id limit 5;
insert into public.staff_role_catalog(role_type,display_name,role_group,max_absolute,facility_key,requires_developing_team,gameplay_status,is_market_role,description)
values ('mechanic','Mechanic','technical',5,'mechanics_workshop_level',false,'live_gameplay',true,'Fixture mechanic') on conflict(role_type) do nothing;
insert into public.club_infrastructure(club_id,hq_level,mechanics_workshop_level)
values ('10000000-0000-0000-0000-000000000001',1,1)
on conflict(club_id) do update set hq_level=greatest(public.club_infrastructure.hq_level,1),mechanics_workshop_level=greatest(public.club_infrastructure.mechanics_workshop_level,1);
insert into public.club_staff(id,club_id,role_type,staff_name)
values ('50000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','mechanic','Fixture Mechanic'),
('50000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001','mechanic','Unassigned Mechanic');
insert into public.race_preparation_staff(race_preparation_id,staff_id,role_type)
values ('40000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000001','mechanic');
-- Synthetic assignment identity; tests reservation layer, not vehicle purchasing.
insert into public.race_preparation_assets(race_preparation_id,asset_key,asset_id,asset_slot_key)
values ('40000000-0000-0000-0000-000000000001','team_car','60000000-0000-0000-0000-000000000001','team_car_1');
update public.race_preparations set status='submitted',startlist_status='submitted'
where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
do $test$ begin
 if (select count(*) from private.ppm_travel_resource_reservations_v1 where preparation_id='40000000-0000-0000-0000-000000000001' and resource_type='rider')<>6 then raise exception 'Expected six automatically reserved riders'; end if;
 if not private.ppm_travel_resource_held_v1('rider','20000000-0000-0000-0000-000000000001',null,'2000-02-17 12:00') then raise exception 'Expected active reservation'; end if;
end $test$;
-- A second ordinary race overlaps the early travel window but not the first race itself.
insert into public.races(id,name,country_code,category,race_type,status,start_date,end_date,planned_start_hour_number,planned_start_minute)
values ('30000000-0000-0000-0000-000000000002','Conflicting Fixture Race','DE','1.2','one_day','scheduled','2000-02-23','2000-02-23',12,0);
-- Before the original race ends, the future non-overlapping race is not blocked.
do $test$ begin
 if exists(select 1 from public.get_race_preparation_blocked_resources_v1('10000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002',null) where resource_type='rider' and resource_id='20000000-0000-0000-0000-000000000001') then raise exception 'Future non-overlapping race incorrectly blocked'; end if;
end $test$;
-- Advance the clock only. The first race has not reached terminal status.
update public.game_state set day_number=22,hour_number=12 where id=true;
do $test$ begin
 if not exists(select 1 from public.get_race_preparation_blocked_resources_v1('10000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002',null) where resource_type='rider' and resource_id='20000000-0000-0000-0000-000000000001') then raise exception 'Early travel rider not blocked for overlapping race'; end if;
 if exists(select 1 from public.get_race_preparation_blocked_resources_v1('10000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002',null) b where b.resource_type='rider' and not exists(select 1 from private.ppm_travel_resource_reservations_v1 s where s.resource_id=b.resource_id and s.resource_type='rider')) then raise exception 'Unreserved teammate incorrectly blocked'; end if;
end $test$;
do $test$ begin
 if (select count(*) from private.ppm_travel_resource_reservations_v1 where resource_type in ('staff','asset'))<>2 then raise exception 'Missing staff or asset reservation'; end if;
 if (select count(*) from public.get_race_preparation_blocked_resources_v1('10000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002',null) where (resource_type='staff' and resource_id='50000000-0000-0000-0000-000000000001') or (resource_type='asset' and resource_id='60000000-0000-0000-0000-000000000001'))<>2 then raise exception 'Overdue staff or asset not blocked'; end if;
 if exists(select 1 from public.get_race_preparation_blocked_resources_v1('10000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002',null) where resource_id='50000000-0000-0000-0000-000000000002') then raise exception 'Unassigned mechanic blocked'; end if;
end $test$;
update public.races set status='cancelled' where id='30000000-0000-0000-0000-000000000001';
do $test$ begin
 if exists(select 1 from private.ppm_travel_resource_reservations_v1) then raise exception 'Cancellation did not release reservations'; end if;
 if exists(select 1 from public.get_race_preparation_blocked_resources_v1('10000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002',null) where resource_type='rider' and resource_id='20000000-0000-0000-0000-000000000001') then raise exception 'Cancelled race still blocks rider'; end if;
end $test$;
rollback;
select 'STAFF AND ASSET TECHNICAL DELAY HOLD PASSED; ROLLED BACK' as result;
