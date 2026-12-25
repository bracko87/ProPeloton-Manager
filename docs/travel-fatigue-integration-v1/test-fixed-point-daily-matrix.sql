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
insert into public.countries(code,name) values ('DE','Germany'),('AU','Australia') on conflict (code) do nothing;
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
-- Exercise the real status transition with the current shared reservation guard.
-- Use the generated roster as well as the designated fixture rider.
insert into public.race_preparation_riders(race_preparation_id,rider_id)
select '40000000-0000-0000-0000-000000000001',cr.rider_id
from public.club_riders cr where cr.club_id='10000000-0000-0000-0000-000000000001'
and cr.rider_id<>'20000000-0000-0000-0000-000000000001'
order by cr.rider_id limit 5;
insert into public.travel_country_geography_v1(country_code,latitude,longitude,source_label) values ('DE',51,9,'country_reference_centroid_v1'),('AU',-27,133,'country_reference_centroid_v1');
update public.races set country_code='AU' where id='30000000-0000-0000-0000-000000000001';
insert into public.team_policy_option_catalog(policy_key,option_code,label,effect_json) values ('hotel_level','premium','Premium','{"recovery_bonus":1,"travel_fatigue_reduction":2}') on conflict(policy_key,option_code) do update set effect_json=excluded.effect_json,is_active=true;
insert into public.club_team_policies(club_id,hotel_level) values ('10000000-0000-0000-0000-000000000001','premium') on conflict(club_id) do update set hotel_level=excluded.hotel_level;
update public.riders set fatigue=60,fatigue_updated_on='2000-02-16',morale=50 where id='20000000-0000-0000-0000-000000000001';
create temporary table comparison(quality text,starting_fatigue integer,travel_days integer,race_day_fatigue integer,travel_load integer,extra_recovery integer);
insert into public.team_policy_option_catalog(policy_key,option_code,label,effect_json) values ('flight_class','economy','Fixture','{"travel_fatigue_reduction":0}'),('hotel_level','budget','Fixture','{"travel_fatigue_reduction":0}') on conflict(policy_key,option_code) do update set effect_json=excluded.effect_json,is_active=true;
update public.club_team_policies set flight_class='economy',hotel_level='budget' where club_id='10000000-0000-0000-0000-000000000001';
update public.riders set fatigue=60 where id='20000000-0000-0000-0000-000000000001';
insert into private.ppm_travel_pilot_clubs_v1(club_id) values ('10000000-0000-0000-0000-000000000001') on conflict do nothing;
select set_config('request.jwt.claim.role','service_role',true);
savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;

update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('budget',60,1,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',2,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('budget',60,2,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',3,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('budget',60,3,:result_fatigue,:result_load,:result_recovery);
update public.riders set fatigue=100 where id='20000000-0000-0000-0000-000000000001';
savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;

update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('budget',100,1,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',2,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('budget',100,2,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',3,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('budget',100,3,:result_fatigue,:result_load,:result_recovery);
insert into public.team_policy_option_catalog(policy_key,option_code,label,effect_json) values ('flight_class','premium_economy','Fixture','{"travel_fatigue_reduction":0}'),('hotel_level','standard','Fixture','{"travel_fatigue_reduction":0}') on conflict(policy_key,option_code) do update set effect_json=excluded.effect_json,is_active=true;
update public.club_team_policies set flight_class='premium_economy',hotel_level='standard' where club_id='10000000-0000-0000-0000-000000000001';
update public.riders set fatigue=60 where id='20000000-0000-0000-0000-000000000001';
savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;

update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('standard',60,1,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',2,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('standard',60,2,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',3,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('standard',60,3,:result_fatigue,:result_load,:result_recovery);
update public.riders set fatigue=100 where id='20000000-0000-0000-0000-000000000001';
savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;

update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('standard',100,1,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',2,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('standard',100,2,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',3,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('standard',100,3,:result_fatigue,:result_load,:result_recovery);
insert into public.team_policy_option_catalog(policy_key,option_code,label,effect_json) values ('flight_class','business','Fixture','{"travel_fatigue_reduction":0}'),('hotel_level','premium','Fixture','{"travel_fatigue_reduction":0}') on conflict(policy_key,option_code) do update set effect_json=excluded.effect_json,is_active=true;
update public.club_team_policies set flight_class='business',hotel_level='premium' where club_id='10000000-0000-0000-0000-000000000001';
update public.riders set fatigue=60 where id='20000000-0000-0000-0000-000000000001';
savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;

update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('high',60,1,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',2,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('high',60,2,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',3,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('high',60,3,:result_fatigue,:result_load,:result_recovery);
update public.riders set fatigue=100 where id='20000000-0000-0000-0000-000000000001';
savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;

update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('high',100,1,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',2,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('high',100,2,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',3,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('high',100,3,:result_fatigue,:result_load,:result_recovery);
insert into public.team_policy_option_catalog(policy_key,option_code,label,effect_json) values ('flight_class','first','Fixture','{"travel_fatigue_reduction":0}'),('hotel_level','premium','Fixture','{"travel_fatigue_reduction":0}') on conflict(policy_key,option_code) do update set effect_json=excluded.effect_json,is_active=true;
update public.club_team_policies set flight_class='first',hotel_level='premium' where club_id='10000000-0000-0000-0000-000000000001';
update public.riders set fatigue=60 where id='20000000-0000-0000-0000-000000000001';
savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;

update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('maximum',60,1,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',2,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('maximum',60,2,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',3,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('maximum',60,3,:result_fatigue,:result_load,:result_recovery);
update public.riders set fatigue=100 where id='20000000-0000-0000-0000-000000000001';
savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;

update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('maximum',100,1,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',2,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('maximum',100,2,:result_fatigue,:result_load,:result_recovery);

savepoint scenario;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values ('40000000-0000-0000-0000-000000000001',3,'2000-02-20 12:00');
update public.race_preparations set status='submitted',startlist_status='submitted' where id='40000000-0000-0000-0000-000000000001';
set constraints all immediate;
update public.game_state set day_number=17,hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-17');
update public.game_state set day_number=18,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set hour_number=12 where id=true;
select private.ppm_record_due_departures_v1(date '2000-02-18');
update public.game_state set day_number=19,hour_number=0 where id=true;
select public.process_daily_fatigue();
update public.game_state set day_number=20,hour_number=0 where id=true;
select public.process_daily_fatigue();
select fatigue as result_fatigue from public.riders where id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_fatigue),0) as result_load from private.ppm_travel_fatigue_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
select coalesce(sum(actual_recovery),0) as result_recovery from private.ppm_travel_recovery_ledger_v1 where rider_id='20000000-0000-0000-0000-000000000001' \gset
rollback to scenario;
insert into comparison values ('maximum',100,3,:result_fatigue,:result_load,:result_recovery);
select * from comparison order by quality,starting_fatigue,travel_days;
do $$ begin
 if (select count(*) from comparison)<>24 then raise exception 'Missing scenarios'; end if;
 if exists(select 1 from comparison where extra_recovery> (travel_days-1)*case quality when 'budget' then 6 when 'standard' then 8 when 'high' then 10 else 12 end or race_day_fatigue<0) then raise exception 'Recovery cap violated'; end if;
 if exists(select 1 from comparison where starting_fatigue=100 and extra_recovery<>(travel_days-1)*case quality when 'budget' then 6 when 'standard' then 8 when 'high' then 10 else 12 end) then raise exception 'Fixed allowance mismatch'; end if;
end $$;
rollback;
select 'FIXED POINT DAILY MATRIX PASSED; ROLLED BACK' as result;
