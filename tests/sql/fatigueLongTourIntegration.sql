-- Run on the disposable fixture after applying the candidate migration.
-- The cutover is January 9; the January 9 racing night is processed January 10.
insert into public.clubs values(md5('club')::uuid,'main');
insert into public.riders
select md5(k)::uuid,'1975-01-01',f,'2000-01-08',0,null,null,70,80,65,'fit'
from (values('race-low',10),('race-travel',2),('race-high',60),('train',20),('rest',40)) v(k,f);
insert into public.club_riders select id,md5('club')::uuid from public.riders;
insert into public.race_stages values
(md5('stage-1')::uuid,md5('tour')::uuid,'2000-01-09',1,false),
(md5('stage-2')::uuid,md5('tour')::uuid,'2000-01-10',2,false),
(md5('stage-3')::uuid,md5('tour')::uuid,'2000-01-11',3,false);
insert into public.race_stage_simulation_runs values(md5('run')::uuid,'completed','2026-12-14 02:00:00+00');
insert into public.race_stage_authoritative_runs values(md5('stage-1')::uuid,md5('run')::uuid,'2026-12-14 02:00:00+00');
insert into public.race_stage_rider_states
select md5('run')::uuid,id,'finished',fatigue,'2026-12-14 02:00:00+00' from public.riders
where id in(md5('race-low')::uuid,md5('race-travel')::uuid,md5('race-high')::uuid);
insert into public.rider_daily_activity
select id,'2000-01-09',true,'race',md5('stage-1')::uuid,'race','normal',16,0
from public.riders where id in(md5('race-low')::uuid,md5('race-travel')::uuid,md5('race-high')::uuid);
insert into public.rider_daily_activity values(md5('train')::uuid,'2000-01-09',true,'regular_training',null,'training','normal',10,0);
insert into private.fbt_travel values(md5('race-travel')::uuid,'2000-01-09',4);
insert into public.game_daily_tick_log values(1,1,10,'2026-12-14 01:00:00+00'),(1,1,11,'2026-12-14 03:00:00+00');
update private.fbt_clock set day='2000-01-10';
do $test$
declare payload jsonb; late jsonb; after_first jsonb; after_second jsonb; actual integer; rec record;
begin
 if private.race_night_recovery_for_date_v2('2000-01-08',10,70,65)<>9
 or private.race_night_recovery_for_date_v2('2000-01-09',10,70,65)<>5 then
  raise exception 'Cutover changed historical rule or did not activate candidate';
 end if;
 select jsonb_build_object('rider_inputs',jsonb_agg(jsonb_build_object('rider_id',id,'fatigue',99,'fatigue_before_stage',99,'start_stamina',50,'recovery',70,'morale',65))) into payload
 from public.riders where id in(md5('race-low')::uuid,md5('race-travel')::uuid,md5('race-high')::uuid);
 late:=private.recover_late_stage_fatigue_payload_v1(md5('stage-2')::uuid,payload);
 if late#>>'{late_stage_recovery_audit,recovery_curve}'<>'fatigue_sensitive_v2' then raise exception 'No candidate late recovery evidence'; end if;
 perform public.process_daily_fatigue();
 for rec in select * from (values('race-low',4,1),('race-travel',4,1),('race-high',47,1),('train',16,0),('rest',24,0)) v(k,f,heavy) loop
  select fatigue into actual from public.riders where id=md5(rec.k)::uuid and consecutive_heavy_days=rec.heavy and fatigue_updated_on='2000-01-09';
  if actual is distinct from rec.f then raise exception 'Daily result %, actual %, expected %',rec.k,actual,rec.f; end if;
 end loop;
 for rec in select x.value from jsonb_array_elements(late->'rider_inputs') x loop
  select fatigue into actual from public.riders where id=(rec.value->>'rider_id')::uuid;
  if (rec.value->>'fatigue_before_stage')::integer is distinct from actual then raise exception 'Late seed disagrees with daily fatigue'; end if;
 end loop;
 select jsonb_agg(to_jsonb(r) order by id) into after_first from public.riders r;
 perform public.process_daily_fatigue();
 select jsonb_agg(to_jsonb(r) order by id) into after_second from public.riders r;
 if after_first is distinct from after_second then raise exception 'Duplicate day changed rider state'; end if;
 update public.race_stage_authoritative_runs set created_at='2026-12-14 00:00:00+00';
 update public.race_stage_simulation_runs set completed_at='2026-12-14 00:00:00+00';
 if private.recover_late_stage_fatigue_payload_v1(md5('stage-2')::uuid,payload) is distinct from payload then raise exception 'Timely stage should not recover twice'; end if;
 -- An ordinary two-day gap is not blocked; only unresolved delayed recovery is.
 if private.recover_late_stage_fatigue_payload_v1(md5('stage-3')::uuid,payload) is distinct from payload then raise exception 'Timely multi-day gap should preserve already processed fatigue'; end if;
 raise notice 'FBT SQL integration: cutover, actual daily path, travel, rest, training, late parity, repeated tick and timely rest gap passed';
end $test$;
