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
-- Exercise the real status transition and deferred reservation trigger.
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
insert into public.team_policy_option_catalog(policy_key,option_code,label,base_cost,effect_json) values
('hotel_level','premium','Premium',400,'{}'),('staff_accommodation_level','shared','Shared',100,'{}')
on conflict(policy_key,option_code) do update set base_cost=excluded.base_cost,is_active=true;
update public.club_team_policies set hotel_level='premium',staff_accommodation_level='shared' where club_id='10000000-0000-0000-0000-000000000001';
create temporary table cost_comparison as select 0::integer as travel_days,e.* from public.get_team_policy_trip_cost_estimate('10000000-0000-0000-0000-000000000001','AU','',1,6,3) e where false;
do $test$
declare d integer; extra integer; c uuid:='10000000-0000-0000-0000-000000000001'; r uuid:='30000000-0000-0000-0000-000000000001'; p uuid:='40000000-0000-0000-0000-000000000001';
begin
 insert into private.ppm_travel_pilot_clubs_v1(club_id) values ('10000000-0000-0000-0000-000000000001') on conflict do nothing;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
 for d in 1..3 loop
 if d>1 then
 insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values(p,d,'2000-02-20 12:00') on conflict(preparation_id) do update set travel_days=excluded.travel_days;
 end if;
 extra:=private.ppm_race_extra_lodging_days_v1(r,c);
 if extra<>d-1 then raise exception 'Wrong lodging duration'; end if;
 insert into cost_comparison select d,e.* from public.get_team_policy_trip_cost_estimate(c,'AU','',1+extra,6,3) e;
 end loop;
 update private.ppm_travel_engine_config_v1 set enabled=false where singleton;
 if private.ppm_race_extra_lodging_days_v1(r,c)<>0 then raise exception 'Disabled engine changed cost'; end if;
 if exists(select 1 from cost_comparison x cross join cost_comparison b where b.travel_days=1 and (x.travel_cost_total<>b.travel_cost_total or x.logistics_cost_total<>b.logistics_cost_total or x.accommodation_cost_total-b.accommodation_cost_total<>(x.travel_days-1)*2400 or x.staff_accommodation_cost_total-b.staff_accommodation_cost_total<>(x.travel_days-1)*300 or x.total_cost-b.total_cost<>(x.travel_days-1)*2700)) then raise exception 'Lodging cost mismatch'; end if;
end $test$;
select travel_days,travel_cost_total,accommodation_cost_total,staff_accommodation_cost_total,logistics_cost_total,total_cost from cost_comparison order by travel_days;
rollback;
select 'EARLY TRAVEL LODGING COST MATRIX PASSED; ROLLED BACK' as result;
