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
-- All five required starter supply categories, using a synthetic catalogue.
insert into public.equipment_catalog(item_key,display_name,equipment_kind,equipment_category,brand_company_id)
select 'travel_fixture_'||v.category,v.label,'race_supply',v.category,s.id
from (values ('bidons_water_bottles','Water bottles'),('energy_gels','Energy gels'),('nutrition_packs','Nutrition packs'),('race_jersey_complete','Race jerseys'),('rain_jackets','Rain jackets')) v(category,label)
cross join public.sponsor_companies s where s.name='Spacialized';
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
insert into auth.users(id,email) values ('90000000-0000-0000-0000-000000000001','travel-fixture@example.invalid');
insert into public.notification_types(code,name,source,is_active) select 'WELCOME_MESSAGE','Welcome message','admin',true where not exists(select 1 from public.notification_types where code='WELCOME_MESSAGE');
insert into public.profiles(id,username,email) values ('90000000-0000-0000-0000-000000000001','travel_fixture_owner','travel-fixture@example.invalid') on conflict(id) do nothing;
-- Seed a competition slot using the normal AI provisioning path.
insert into public.clubs(id,name,country_code,primary_color,secondary_color,is_ai,club_tier,logo_path)
values ('10000000-0000-0000-0000-000000000002','Travel Fixture Reserve','DE','#223344','#EEEEEE',true,'worldteam','fixtures/travel-reserve.png');
insert into public.clubs(id,name,country_code,primary_color,secondary_color,is_ai,club_tier,logo_path,owner_user_id)
values ('10000000-0000-0000-0000-000000000001','Travel Fixture Club','DE','#112233','#FFFFFF',false,'worldteam','fixtures/travel-test.png','90000000-0000-0000-0000-000000000001');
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
-- Synthetic system account matching the production reference account shape.
insert into finance.accounts(system_code,currency,kind)
select 'SINK','CASH','main' where not exists(select 1 from finance.accounts where system_code='SINK' and currency='CASH' and kind='main');
insert into finance.account_balances(account_id,balance)
select id,0 from finance.accounts where system_code='SINK' and currency='CASH' and kind='main'
on conflict(account_id) do nothing;
select set_config('request.jwt.claim.role','service_role',true);
insert into public.race_team_entries(race_id,club_id,participating_club_id,status)
values ('30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','accepted');
insert into public.notification_types(code,name,source,is_active) values ('RACE_PLAN_FINALISED','Race plan finalised','admin',true),('RACE_PLAN_DEADLINE_REMINDER','Race plan deadline reminder','admin',true),('RACE_PLAN_NEEDS_ATTENTION','Race plan needs attention','admin',true) on conflict(code) do update set is_active=true; insert into private.ppm_travel_pilot_clubs_v1(club_id) values ('10000000-0000-0000-0000-000000000001') on conflict do nothing;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at)
values ('40000000-0000-0000-0000-000000000001',3,'2000-02-20 12:00');
update public.race_entry_rules set rider_submission_deadline_game_at=timestamp '2000-02-19 12:00'; update public.race_team_entries set entry_source='user',is_ai_filler=false; update public.race_preparations p set race_team_entry_id=e.id from public.race_team_entries e where e.race_id=p.race_id and e.club_id=p.club_id;
do $test$
declare c uuid:='10000000-0000-0000-0000-000000000001'; p uuid:='40000000-0000-0000-0000-000000000001'; k text:='auto-deadline-finalise-'||p; a uuid; paid bigint;
begin
 perform public.finance_get_or_create_club_account(c,'CASH','main');
 select id into strict a from finance.accounts where club_id=c and currency='CASH' and kind='main';
 insert into finance.account_balances(account_id,balance) values(a,1000000) on conflict(account_id) do update set balance=excluded.balance;
 update public.game_state set day_number=16,hour_number=11,minute_number=59 where id=true;
 raise notice 'Scheduler result: %',public.process_due_race_startlist_deadlines_v1();
 if not exists(select 1 from public.race_preparations where id=p and status='draft' and finance_transaction_id is null) then raise exception 'Premature finalization'; end if;
 update public.game_state set hour_number=12,minute_number=0 where id=true;
 raise notice 'Scheduler result: %',public.process_due_race_startlist_deadlines_v1();
 if not exists(select 1 from public.race_preparations where id=p and status in ('submitted','locked','sent_to_engine') and finance_transaction_id is not null) then raise exception 'Scheduler did not finalize: %',(select row_to_json(x) from public.race_preparations x where id=p); end if;
 select balance into paid from finance.account_balances where account_id=a;
 if paid>=1000000 or (select count(*) from finance.transactions where idempotency_key=k)<>1 then raise exception 'Scheduler payment missing'; end if;
 raise notice 'Scheduler result: %',public.process_due_race_startlist_deadlines_v1();
 if (select balance from finance.account_balances where account_id=a) is distinct from paid or (select count(*) from finance.transactions where idempotency_key=k)<>1 then raise exception 'Scheduler duplicate payment'; end if;
end $test$;
-- Exercise a real provisioned team car, available at departure.
insert into public.notification_types(code,name,source,is_active) values ('INFRASTRUCTURE_ASSET_CONDITION_LOW','Low asset condition','admin',true) on conflict(code) do update set is_active=true;
do $vehicle$
declare p uuid:='40000000-0000-0000-0000-000000000001'; c uuid:='10000000-0000-0000-0000-000000000001'; v uuid;
begin
 select id into v from public.club_team_cars where club_id=c order by id limit 1;
 if v is null then
  insert into public.club_team_cars(club_id,garage_slot,asset_level,display_name,purchase_cost_cash,support_value)
  values(c,1,1,'Fixture Team Car',10000,1) returning id into v;
 end if;
 if not exists(select 1 from public.race_preparation_assets where race_preparation_id=p and asset_id=v) then
  delete from public.race_preparation_assets where race_preparation_id=p and asset_key='team_car';
  insert into public.race_preparation_assets(race_preparation_id,asset_key,asset_id,asset_slot_key) values(p,'team_car',v,'team_car_1');
 end if;
 insert into public.races(id,name,country_code,category,race_type,status,start_date,end_date,planned_start_hour_number,planned_start_minute)
 values('30000000-0000-0000-0000-000000000002','Previous Fixture Race','DE','1.2','one_day','active','2000-02-16','2000-02-16',8,0);
 insert into public.race_preparations(id,race_id,club_id,participating_club_id,status,startlist_status)
 values('40000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000002',c,c,'draft','draft');
 update public.club_team_cars set condition_percent=100,status='assigned',current_assignment_type='race_preparation',current_assignment_id='40000000-0000-0000-0000-000000000002',current_assignment_label='Previous Fixture Race',assignment_locked=true,assignment_start_game_date='2000-02-16',assignment_end_game_date='2000-02-16' where id=v;
 if not exists(select 1 from public.club_team_cars where id=v and assignment_locked) then raise exception 'Active assignment lost'; end if;
 update public.game_state set day_number=17,hour_number=10,minute_number=0 where id=true;
 perform private.ppm_release_completed_race_vehicles_v1(false);
 if not exists(select 1 from public.club_team_cars where id=v and assignment_locked) then raise exception 'Active race released by cleanup'; end if;
 update public.races set status='completed' where id='30000000-0000-0000-0000-000000000002';
 if not exists(select 1 from public.club_team_cars where id=v and status='available' and current_assignment_id is null and not assignment_locked) then raise exception 'Immediate release failed'; end if;
 if not exists(select 1 from public.race_preparation_assets where race_preparation_id=p and asset_id=v) then raise exception 'Future reservation lost'; end if;
 update public.races set status='completed' where id='30000000-0000-0000-0000-000000000002';
end $vehicle$;
do $departure$
declare p uuid:='40000000-0000-0000-0000-000000000001'; paid uuid; original_quote jsonb;
begin
 select finance_transaction_id,validation_snapshot_json->'submitted_quote' into paid,original_quote from public.race_preparations where id=p;
 update public.game_state set day_number=17,hour_number=11,minute_number=59 where id=true;
 if private.ppm_record_departure_v1(p,timestamp '2000-02-17 11:59') then raise exception 'Premature departure'; end if;
 update public.game_state set hour_number=12,minute_number=0 where id=true;
 if not private.ppm_record_departure_v1(p,timestamp '2000-02-17 12:00') then raise exception 'Departure failed'; end if;
 if private.ppm_record_departure_v1(p,timestamp '2000-02-17 12:00') then raise exception 'Duplicate departure'; end if;
 if (select actual_departure_game_at from private.ppm_race_travel_plans_v1 where preparation_id=p) is distinct from timestamp '2000-02-17 12:00' then raise exception 'Departure timestamp mismatch'; end if;
 if not exists(select 1 from public.race_preparations where id=p and finance_transaction_id=paid and validation_snapshot_json->'submitted_quote' is not distinct from original_quote) then raise exception 'Original payment or quote changed'; end if;
 if not exists(select 1 from public.race_preparation_assets a join public.club_team_cars c on c.id=a.asset_id where a.race_preparation_id=p and c.current_assignment_id=p and c.assignment_locked and c.assignment_start_game_date=date '2000-02-17') then raise exception 'Healthy car not claimed at departure'; end if;
end $departure$;
set constraints all immediate;
rollback;
select 'OVERDUE ACTIVE VEHICLE RELEASE PASSED; ROLLED BACK' as result;



