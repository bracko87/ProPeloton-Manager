\set ON_ERROR_STOP on
begin;
do $$ begin
 if exists(select 1 from public.clubs) or exists(select 1 from public.races) or exists(select 1 from public.riders) then raise exception 'Disposable empty database required'; end if;
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false then raise exception 'Expected disabled engine'; end if;
end $$;
-- Seed reference data inside the rollback-only fixture.
insert into public.countries(code,name) values ('DE','Germany') on conflict (code) do nothing;
-- Synthetic starter catalogue; normal club provisioning remains enabled.
insert into public.sponsor_companies(name,sponsor_kind,country_code,is_test)
select n,'technical','DE',true from unnest(array['Cannondalea','Fulcram','Spacialized','Campagnola','Skott']) n;
insert into public.equipment_catalog(item_key,display_name,equipment_kind,equipment_category,brand_company_id)
select 'travel_fixture_'||v.category,v.model,'durable',v.category,s.id
from (values ('frame','Cannondalea','Meridian Core'),('wheelset','Fulcram','NeraCore F40'),('tires','Spacialized','BaseWay Road'),('groupset','Campagnola','Axiom Gearset 120'),('helmet','Skott','CityRace Comp'),('shoes','Spacialized','BaseLock Road')) v(category,brand,model)
join public.sponsor_companies s on s.name=v.brand;
insert into public.clubs(id,name,country_code,primary_color,secondary_color,is_ai,club_tier,logo_path)
values ('10000000-0000-0000-0000-000000000001','Travel Fixture Club','DE','#112233','#FFFFFF',true,'worldteam','fixtures/travel-test.png');
insert into public.riders(id,country_code,first_name,last_name,role,sprint,climbing,time_trial,endurance,flat,recovery,resistance,race_iq,teamwork,potential,birth_date)
values ('20000000-0000-0000-0000-000000000001','DE','Fixture','Rider','Domestique',60,60,60,60,60,60,60,60,60,70,'1975-01-01');
insert into public.club_riders(club_id,rider_id,assigned_role)
values ('10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','Domestique');
insert into public.races(id,name,country_code,category,race_type,status,start_date,end_date,planned_start_hour_number,planned_start_minute)
values ('30000000-0000-0000-0000-000000000001','Travel Fixture Race','DE','1.2','one_day','scheduled','2000-02-20','2000-02-20',12,0);
insert into public.race_preparations(id,race_id,club_id,participating_club_id,status,startlist_status)
values ('40000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','draft','draft');
insert into public.race_preparation_riders(race_preparation_id,rider_id)
values ('40000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001');
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at)
values ('40000000-0000-0000-0000-000000000001',3,'2000-02-20 12:00');
-- Test reservation storage and terminal trigger independently of lineup submission.
insert into private.ppm_travel_resource_reservations_v1(preparation_id,resource_type,resource_id,reserved_during)
values ('40000000-0000-0000-0000-000000000001','rider','20000000-0000-0000-0000-000000000001',tsrange('2000-02-16 12:00','2000-02-21 00:00','[)'));
do $$ begin
 if not private.ppm_travel_resource_held_v1('rider','20000000-0000-0000-0000-000000000001',null,'2000-02-17 12:00') then raise exception 'Expected active reservation'; end if;
end $$;
update public.races set status='cancelled' where id='30000000-0000-0000-0000-000000000001';
set constraints all immediate;
do $$ begin
 if exists(select 1 from private.ppm_travel_resource_reservations_v1) then raise exception 'Cancellation did not release reservation'; end if;
end $$;
rollback;
select 'RESERVATION STORAGE AND CANCELLATION PASSED; ROLLED BACK' as result;
