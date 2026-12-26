BEGIN;
SET LOCAL lock_timeout='3s';
-- 13-departure-reservation-window.sql

set local lock_timeout='3s';
do $patch$
declare d text; a text:='t.composition_lock_game_at::date';
begin
 d:=pg_get_functiondef('private.ppm_travel_reservation_start_v1(uuid,uuid,date)'::regprocedure);
 if md5(d)<>'6c97fa7d4b8e8b41a1cbfdda33766212' then raise exception 'Unexpected reservation baseline'; end if;
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected reservation anchor'; end if;
 execute replace(d,a,'t.departure_game_at::date');
end $patch$;

-- 14-future-vehicle-eligibility.sql

create or replace function private.ppm_can_defer_vehicle_assignment_v1(
 p_target_preparation uuid, p_current_preparation uuid, p_asset uuid
) returns boolean
language sql stable set search_path to 'pg_catalog'
as $function$
 select coalesce(exists(
  select 1
  from public.race_preparations target
  join private.ppm_race_travel_plans_v1 t on t.preparation_id=target.id
  join public.race_preparations prior on prior.id=p_current_preparation
  join public.races r on r.id=prior.race_id
  join public.race_preparation_assets a on a.race_preparation_id=prior.id and a.asset_id=p_asset
  where target.id=p_target_preparation
    and prior.id<>target.id
    and prior.club_id=target.club_id
    and private.ppm_travel_pilot_club_v1(target.club_id)
    and t.actual_departure_game_at is null
    and t.departure_game_at>(public.get_current_game_timestamp() at time zone 'UTC')
    and r.status in ('scheduled','active')
    and private.ppm_travel_reservation_end_v1(prior.race_id,prior.club_id,r.end_date::date)<t.departure_game_at::date
    and not exists(
      select 1 from public.get_race_preparation_blocked_resources_v1(target.club_id,target.race_id,target.id) b
      where b.resource_type='asset' and b.resource_id=p_asset
    )
 ),false)
$function$;
revoke all on function private.ppm_can_defer_vehicle_assignment_v1(uuid,uuid,uuid) from public,anon,authenticated;

-- 15-lineup-deferred-vehicle-review.sql
-- Review component only. Do not install independently of submission/departure integration.

set local lock_timeout='3s';
do $patch$
declare d text; a text:='c.current_assignment_id=$2)) AND NOT EXISTS';
begin
 d:=pg_get_functiondef('private.complete_regular_race_lineup_v1(uuid)'::regprocedure);
 if md5(d)<>'63d918683ea76a085eea957584a57f53' then raise exception 'Unexpected lineup baseline'; end if;
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected lineup anchor'; end if;
 execute replace(d,a,'(c.current_assignment_id=$2 OR private.ppm_can_defer_vehicle_assignment_v1($2,c.current_assignment_id,c.id)))) AND NOT EXISTS');
end $patch$;

-- 16-submission-deferred-vehicle-review.sql
-- Review only: install together with departure integration.

set local lock_timeout='3s';
create or replace function private.ppm_selected_vehicle_can_defer_v1(p_preparation uuid,p_club uuid,p_key text,p_asset uuid)
returns boolean language plpgsql set search_path to 'pg_catalog' as $fn$
declare tab text; eligible boolean;
begin
 tab:=case p_key when 'team_car' then 'club_team_cars' when 'team_bus' then 'club_team_buses' when 'equipment_van' then 'club_equipment_vans' when 'medical_van' then 'club_medical_vans' when 'mobile_workshop' then 'club_mobile_workshops' end;
 if tab is null then return false; end if;
 execute format('select private.ppm_can_defer_vehicle_assignment_v1($1,c.current_assignment_id,c.id) from public.%I c where c.id=$2 and c.club_id=$3 and c.condition_percent>=30 and c.status=''assigned'' and c.current_assignment_type=''race_preparation'' for update of c',tab)
 into eligible using p_preparation,p_asset,p_club;
 return coalesce(eligible,false);
end $fn$;
revoke all on function private.ppm_selected_vehicle_can_defer_v1(uuid,uuid,text,uuid) from public,anon,authenticated;
do $patch$
declare d text; oid_target oid; a text:='    v_update_count := 0;';
begin
 select p.oid into strict oid_target from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='submit_race_preparation_v1' and md5(pg_get_functiondef(p.oid))='4a66a56624ce27ec8e6f83d9035c3a44';
 d:=pg_get_functiondef(oid_target);
 -- Restrict replacement to the asset loop, not other update counters.
 a:='  loop'||chr(10)||a||chr(10)||chr(10)||'    if v_asset.asset_key = ''team_bus'' then';
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected submission anchor'; end if;
 execute replace(d,a,replace(a,'    v_update_count := 0;','    if private.ppm_selected_vehicle_can_defer_v1(v_rp.id,p_club_id,v_asset.asset_key,v_asset.asset_id) then continue; end if;'||chr(10)||'    v_update_count := 0;'));
end $patch$;

-- 17-departure-vehicle-claim-review.sql
-- Review only. Caller must hold club lock and reconcile optional failures before departure.

create or replace function private.ppm_claim_departure_vehicle_v1(p_preparation uuid,p_key text,p_asset uuid,p_at timestamp without time zone)
returns boolean language plpgsql set search_path to 'pg_catalog' as $fn$
declare tab text; n integer;
begin
 tab:=case p_key when 'team_car' then 'club_team_cars' when 'team_bus' then 'club_team_buses' when 'equipment_van' then 'club_equipment_vans' when 'medical_van' then 'club_medical_vans' when 'mobile_workshop' then 'club_mobile_workshops' end;
 if tab is null or not private.ppm_travel_pilot_preparation_v1(p_preparation) then return false; end if;
 execute format($q$
 update public.%I c set status='assigned',current_assignment_type='race_preparation',
 current_assignment_id=p.id,current_assignment_label=r.name,assignment_locked=true,
 assignment_start_game_date=$3::date,assignment_end_game_date=r.end_date::date,updated_at=now()
 from public.race_preparations p join public.races r on r.id=p.race_id
 join private.ppm_race_travel_plans_v1 t on t.preparation_id=p.id
 where p.id=$1 and c.id=$2 and c.club_id=p.club_id and c.condition_percent>=30
 and p.status in ('submitted','locked','sent_to_engine') and r.status in ('scheduled','active')
 and t.actual_departure_game_at is null and t.finalized_game_at<=$3
 and $3>=t.departure_game_at and $3<t.race_start_game_at
 and exists(select 1 from public.race_preparation_assets a where a.race_preparation_id=p.id and a.asset_id=c.id and a.asset_key=$4)
 and ((c.status='available' and not coalesce(c.assignment_locked,false))
 or (c.status='assigned' and c.current_assignment_type='race_preparation' and
 (c.current_assignment_id=p.id or (c.assignment_end_game_date<$3::date and exists(
 select 1 from public.race_preparations prior join public.races old on old.id=prior.race_id
 where prior.id=c.current_assignment_id and prior.club_id=p.club_id and old.status='completed')))))
 and not exists(select 1 from public.get_race_preparation_blocked_resources_v1(p.club_id,p.race_id,p.id) b where b.resource_type='asset' and b.resource_id=c.id)
 $q$,tab) using p_preparation,p_asset,p_at,p_key;
 get diagnostics n=row_count;
 return n=1;
end $fn$;
revoke all on function private.ppm_claim_departure_vehicle_v1(uuid,text,uuid,timestamp without time zone) from public,anon,authenticated;

-- 18-departure-orchestration-review.sql
-- Local review only. Optional resource reconciliation must precede production release.

set local lock_timeout='3s';
do $patch$
begin
 if md5(pg_get_functiondef('private.ppm_record_departure_v1(uuid,timestamp without time zone)'::regprocedure))<>'155b61bd8071ead355e2af18bff9a60e' then raise exception 'Unexpected departure baseline'; end if;
end $patch$;
create or replace function private.ppm_record_departure_v1(p_preparation uuid,p_at timestamp without time zone)
returns boolean language plpgsql set search_path to 'pg_catalog' as $fn$
declare v_club uuid; a record;
begin
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then return false; end if;
 select p.club_id into v_club from public.race_preparations p where p.id=p_preparation;
 if v_club is null then return false; end if;
 if not pg_try_advisory_xact_lock(hashtextextended('regular-auto-lineup:'||v_club::text,0)) then return false; end if;
 perform 1 from public.race_preparations p where p.id=p_preparation for update nowait;
 perform 1 from private.ppm_race_travel_plans_v1 t
 join public.race_preparations p on p.id=t.preparation_id join public.races r on r.id=p.race_id
 where t.preparation_id=p_preparation and t.actual_departure_game_at is null and t.finalized_game_at<=p_at
 and p_at>=t.departure_game_at and p_at<t.race_start_game_at
 and p.status in ('submitted','locked','sent_to_engine') and r.status in ('scheduled','active')
 and exists(select 1 from public.race_preparation_riders s where s.race_preparation_id=p_preparation)
 for update of t nowait;
 if not found then return false; end if;
 begin
  for a in select asset_key,asset_id from public.race_preparation_assets where race_preparation_id=p_preparation order by asset_key,asset_id loop
   if not private.ppm_claim_departure_vehicle_v1(p_preparation,a.asset_key,a.asset_id,p_at) then
    raise exception using errcode='PZ001',message='Departure vehicle unavailable: '||a.asset_id::text;
   end if;
  end loop;
  update private.ppm_race_travel_plans_v1 set actual_departure_game_at=p_at where preparation_id=p_preparation and actual_departure_game_at is null;
  if not found then raise exception using errcode='PZ001',message='Departure already recorded'; end if;
 exception when sqlstate 'PZ001' then
  raise warning 'Pilot departure deferred: %',sqlerrm;
  return false;
 end;
 return true;
end $fn$;

-- 19-departure-bonus-reconciliation-review.sql
-- Local review only. Caller holds club and preparation locks.

create or replace function private.ppm_reconcile_departure_bonuses_v1(p_preparation uuid)
returns void language plpgsql set search_path to 'pg_catalog' as $fn$
declare p record; staff uuid[]; assets jsonb; q jsonb;
begin
 select * into strict p from public.race_preparations where id=p_preparation for update;
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then raise exception 'Not a pilot preparation'; end if;
 perform 1 from public.race_stage_plans where race_preparation_id=p_preparation order by id for update nowait;
 if exists(select 1 from public.race_stage_plans where race_preparation_id=p_preparation and (status is distinct from 'draft' or coalesce(engine_stage_payload_json,'{}'::jsonb)<>'{}'::jsonb)) then
 raise exception 'Cannot reconcile finalized stage snapshots';
 end if;
 select coalesce(array_agg(staff_id order by role_type),'{}'::uuid[]) into staff from public.race_preparation_staff where race_preparation_id=p_preparation;
 select coalesce(jsonb_agg(jsonb_build_object('asset_key',asset_key,'asset_slot_key',coalesce(nullif(asset_slot_key,''),asset_key),'asset_id',asset_id) order by asset_slot_key,asset_id),'[]'::jsonb) into assets from public.race_preparation_assets where race_preparation_id=p_preparation;
 q:=public.race_quote_attach_standardized_bonus_v1(jsonb_build_object('bonus_preview',public.get_race_plan_bonus_preview_v2(p.club_id,staff,assets)));
 update public.race_preparations set validation_snapshot_json=coalesce(validation_snapshot_json,'{}'::jsonb)||jsonb_build_object('bonus_preview',q->'bonus_preview','standardized_bonus',q->'standardized_bonus','standardized_bonus_totals',q->'standardized_bonus_totals'),updated_at=now() where id=p_preparation;
end $fn$;
revoke all on function private.ppm_reconcile_departure_bonuses_v1(uuid) from public,anon,authenticated;

-- 20-optional-departure-vehicles-review.sql
-- Local review only; apply after 18 and 19.

set local lock_timeout='3s';
do $guard$ begin if strpos(pg_get_functiondef('private.ppm_record_departure_v1(uuid,timestamp without time zone)'::regprocedure),'Departure vehicle unavailable:')=0 then raise exception 'Unexpected departure baseline'; end if; end $guard$;
create or replace function private.ppm_record_departure_v1(p_preparation uuid,p_at timestamp without time zone)
returns boolean language plpgsql set search_path to 'pg_catalog' as $fn$
declare v_club uuid; a record; v_removed boolean:=false;
begin
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then return false; end if;
 select p.club_id into v_club from public.race_preparations p where p.id=p_preparation;
 if v_club is null then return false; end if;
 if not pg_try_advisory_xact_lock(hashtextextended('regular-auto-lineup:'||v_club::text,0)) then return false; end if;
 perform 1 from public.race_preparations p where p.id=p_preparation for update nowait;
 perform 1 from private.ppm_race_travel_plans_v1 t
 join public.race_preparations p on p.id=t.preparation_id join public.races r on r.id=p.race_id
 where t.preparation_id=p_preparation and t.actual_departure_game_at is null and t.finalized_game_at<=p_at
 and p_at>=t.departure_game_at and p_at<t.race_start_game_at
 and p.status in ('submitted','locked','sent_to_engine') and r.status in ('scheduled','active')
 and exists(select 1 from public.race_preparation_riders s where s.race_preparation_id=p_preparation)
 for update of t nowait;
 if not found then return false; end if;
 begin
  for a in select asset_key,asset_id from public.race_preparation_assets where race_preparation_id=p_preparation order by asset_key,asset_id loop
   if not private.ppm_claim_departure_vehicle_v1(p_preparation,a.asset_key,a.asset_id,p_at) then
    if exists(select 1 from public.race_stage_plan_assets x join public.race_stage_plans sp on sp.id=x.race_stage_plan_id where sp.race_preparation_id=p_preparation and x.asset_id=a.asset_id) then
     raise exception using errcode='PZ001',message='Stage-level vehicle assignment requires reconciliation';
    end if;
    delete from public.race_preparation_assets where race_preparation_id=p_preparation and asset_key=a.asset_key and asset_id=a.asset_id;
    v_removed:=true;
   end if;
  end loop;
  if v_removed then perform private.ppm_reconcile_departure_bonuses_v1(p_preparation); end if;
  update private.ppm_race_travel_plans_v1 set actual_departure_game_at=p_at where preparation_id=p_preparation and actual_departure_game_at is null;
  if not found then raise exception using errcode='PZ001',message='Departure already recorded'; end if;
 exception when sqlstate 'PZ001' then
  raise warning 'Pilot departure deferred: %',sqlerrm;
  return false;
 end;
 return true;
end $fn$;

-- 21-completed-vehicle-release-review.sql

set local lock_timeout='3s';
do $patch$
declare d text; n text;
begin
 d:=pg_get_functiondef('private.ppm_release_completed_race_vehicles_v1(boolean)'::regprocedure);
 if md5(d)<>'4e0c80e1345cf2d87b05289071b57ca9' then raise exception 'Unexpected release baseline'; end if;
 n:=regexp_replace(d, ' and not exists\(select 1 from public\.race_preparation_assets x.*?r\.status not in \(''completed'',''cancelled''\)\)\$q\$', '$q$', 'g');
 if n=d or strpos(n,'from public.race_preparation_assets x')>0 or strpos(n,'from public.race_stage_plan_assets x')>0 then raise exception 'Release guard replacement failed'; end if;
 execute n;
end $patch$;

-- 22-immediate-completed-vehicle-release-review.sql

set local lock_timeout='3s';
create or replace function private.ppm_release_vehicles_on_race_completion_v1()
returns trigger language plpgsql security definer set search_path to 'pg_catalog' as $fn$
declare t text;
begin
 if new.status='completed' and old.status is distinct from new.status then
  foreach t in array array['club_team_cars','club_team_buses','club_equipment_vans','club_medical_vans','club_mobile_workshops'] loop
   execute format('update public.%I a set status=''available'',current_assignment_type=null,current_assignment_id=null,current_assignment_label=null,assignment_locked=false,assignment_start_game_date=null,assignment_end_game_date=null,updated_at=now() where a.status=''assigned'' and a.current_assignment_type=''race_preparation'' and exists(select 1 from public.race_preparations p where p.id=a.current_assignment_id and p.race_id=$1 and p.club_id=a.club_id)',t) using new.id;
  end loop;
 end if;
 return new;
end $fn$;
revoke all on function private.ppm_release_vehicles_on_race_completion_v1() from public,anon,authenticated;
create trigger ppm_release_vehicles_on_race_completion_v1 after update of status on public.races for each row when (new.status='completed' and old.status is distinct from new.status) execute function private.ppm_release_vehicles_on_race_completion_v1();

-- 23-departure-rider-eligibility-review.sql

create or replace function private.ppm_departure_eligible_riders_v1(p_preparation uuid)
returns uuid[] language sql stable set search_path to 'pg_catalog' as $fn$
 select coalesce(array_agg(distinct r.id),'{}'::uuid[])
 from public.race_preparations p
 join public.races race on race.id=p.race_id
 join private.ppm_race_travel_plans_v1 t on t.preparation_id=p.id
 join public.club_riders cr on cr.club_id=coalesce(p.participating_club_id,p.club_id)
 join public.riders r on r.id=cr.rider_id
 where p.id=p_preparation
 and lower(coalesce(r.availability_status,'fit')) in ('fit','available','not_fully_fit')
 and (r.unavailable_until is null or r.unavailable_until<t.departure_game_at::date)
 and public.is_developing_rider_race_eligible_v1(r.id,cr.club_id,race.start_date::date)
 and not exists(select 1 from public.rider_health_cases h where h.rider_id=r.id and h.status in ('active','recovering') and h.selection_blocked)
 and not exists(select 1 from public.get_race_preparation_blocked_resources_v1(p.club_id,p.race_id,p.id) b where b.resource_type='rider' and b.resource_id=r.id)
 and not exists(select 1 from public.race_participant_riders pr join public.races other on other.id=pr.race_id where pr.rider_id=r.id and pr.race_id<>p.race_id and other.status not in ('completed','cancelled','canceled') and other.start_date::date<=coalesce(race.end_date::date,race.start_date::date) and coalesce(other.end_date::date,other.start_date::date)>=t.departure_game_at::date);
$fn$;
revoke all on function private.ppm_departure_eligible_riders_v1(uuid) from public,anon,authenticated;

-- 24-departure-lineup-selection-review.sql

create or replace function private.ppm_departure_lineup_preview_v1(p_preparation uuid)
returns jsonb language plpgsql volatile set search_path to 'pg_catalog' as $fn$
declare eligible uuid[]; retained uuid[]; removed uuid[]; added uuid[]; minimum integer; maximum integer;
begin
 select rr.min_riders_per_team,rr.max_riders_per_team into strict minimum,maximum
 from public.race_preparations p join public.race_entry_rules rr on rr.race_id=p.race_id where p.id=p_preparation;
 if minimum is null or minimum<1 or maximum is null or maximum<minimum then raise exception 'Invalid race lineup limits'; end if;
 eligible:=private.ppm_departure_eligible_riders_v1(p_preparation);
 select coalesce(array_agg(rider_id order by start_number nulls last,rider_id) filter(where rider_id=any(eligible)),'{}'::uuid[]),
 coalesce(array_agg(rider_id) filter(where not rider_id=any(eligible)),'{}'::uuid[])
 into retained,removed from public.race_preparation_riders where race_preparation_id=p_preparation;
 if cardinality(retained)>maximum then raise exception 'Retained lineup exceeds maximum'; end if;
 if cardinality(eligible)<minimum then
 return jsonb_build_object('success',false,'mode','insufficient_eligible_riders','eligible_count',cardinality(eligible),'minimum',minimum);
 end if;
 added:=array(select id from unnest(eligible) x(id) where not id=any(retained) order by random() limit greatest(0,minimum-cardinality(retained)));
 return jsonb_build_object('success',true,'retained',retained,'removed',removed,'added',added,'minimum',minimum,'rider_count',cardinality(retained)+cardinality(added));
end $fn$;
revoke all on function private.ppm_departure_lineup_preview_v1(uuid) from public,anon,authenticated;

-- 25-apply-departure-lineup-review.sql

create or replace function private.ppm_apply_departure_lineup_v1(p_preparation uuid)
returns jsonb language plpgsql set search_path to 'pg_catalog' as $fn$
declare p public.race_preparations%rowtype; plan jsonb; removed uuid[]; added uuid[]; v uuid; n integer;
begin
 select * into strict p from public.race_preparations where id=p_preparation for update nowait;
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then raise exception 'Not a pilot preparation'; end if;
 if not exists(select 1 from public.races where id=p.race_id and status='scheduled') then raise exception 'Race no longer scheduled'; end if;
 plan:=private.ppm_departure_lineup_preview_v1(p_preparation);
 if not (plan->>'success')::boolean then return plan; end if;
 removed:=array(select value::uuid from jsonb_array_elements_text(plan->'removed'));
 added:=array(select value::uuid from jsonb_array_elements_text(plan->'added'));
 if cardinality(removed)+cardinality(added)=0 then return plan; end if;
 perform 1 from public.race_stage_plans where race_preparation_id=p_preparation order by id for update nowait;
 if exists(select 1 from public.race_stage_plans where race_preparation_id=p_preparation and (status is distinct from 'draft' or coalesce(engine_stage_payload_json,'{}'::jsonb)<>'{}'::jsonb)) then raise exception 'Stage plan already finalized'; end if;
 -- Fail closed until stage-level reconciliation is installed.
 if exists(select 1 from public.race_stage_plans s where s.race_preparation_id=p_preparation and (exists(select 1 from public.race_stage_plan_riders x where x.race_stage_plan_id=s.id) or coalesce(s.rider_equipment_json,'{}')<>'{}' or coalesce(s.rider_roles_json,'{}')<>'{}' or coalesce(s.rider_supplies_json,'{}')<>'{}' or coalesce(s.rider_individual_tactics_json,'{}')<>'{}' or coalesce(s.team_tactic_json,'{}')<>'{}')) then raise exception 'Stage instructions require reconciliation'; end if;
 delete from public.race_preparation_riders where race_preparation_id=p_preparation and rider_id=any(removed);
 foreach v in array added loop
 select min(x) into n from generate_series(1,1000) x where not exists(select 1 from public.race_preparation_riders a where a.race_preparation_id=p_preparation and a.start_number=x);
 insert into public.race_preparation_riders(race_preparation_id,rider_id,start_number,race_role,default_equipment_setup_id,availability_snapshot_json,rider_snapshot_json,metadata)
 select p.id,r.id,n,'selected',p.default_equipment_setup_id,jsonb_build_object('availability_status',r.availability_status,'fatigue',r.fatigue,'unavailable_until',r.unavailable_until,'unavailable_reason',r.unavailable_reason),to_jsonb(r),jsonb_build_object('automatic_departure_replacement',true) from public.riders r where r.id=v;
 end loop;
 if not exists(select 1 from public.race_preparation_riders where race_preparation_id=p_preparation and public.race_role_is_captain_v1(race_role)) then
 update public.race_preparation_riders set race_role='team_leader' where id=(select id from public.race_preparation_riders where race_preparation_id=p_preparation order by (rider_id=any(added)) desc,start_number nulls last,id limit 1);
 end if;
 update public.race_preparations set rider_count=(plan->>'rider_count')::integer,metadata=coalesce(metadata,'{}')||jsonb_build_object('departure_lineup_validation',plan) where id=p_preparation;
 perform public.sync_submitted_race_preparation_to_participants_v1(p_preparation);
 return plan;
end $fn$;
revoke all on function private.ppm_apply_departure_lineup_v1(uuid) from public,anon,authenticated;

-- 26-departure-stage-reconciliation-review.sql

create or replace function private.ppm_apply_departure_lineup_v1(p_preparation uuid)
returns jsonb language plpgsql set search_path to 'pg_catalog' as $fn$
declare p public.race_preparations%rowtype; plan jsonb; removed uuid[]; added uuid[]; v uuid; n integer;
begin
 select * into strict p from public.race_preparations where id=p_preparation for update nowait;
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then raise exception 'Not a pilot preparation'; end if;
 if not exists(select 1 from public.races where id=p.race_id and status='scheduled') then raise exception 'Race no longer scheduled'; end if;
 plan:=private.ppm_departure_lineup_preview_v1(p_preparation);
 if not (plan->>'success')::boolean then return plan; end if;
 removed:=array(select value::uuid from jsonb_array_elements_text(plan->'removed'));
 added:=array(select value::uuid from jsonb_array_elements_text(plan->'added'));
 if cardinality(removed)+cardinality(added)=0 then return plan; end if;
 perform 1 from public.race_stage_plans where race_preparation_id=p_preparation order by id for update nowait;
 if exists(select 1 from public.race_stage_plans where race_preparation_id=p_preparation and (status is distinct from 'draft' or coalesce(engine_stage_payload_json,'{}'::jsonb)<>'{}'::jsonb)) then raise exception 'Stage plan already finalized'; end if;
 -- Preserve team strategy and all retained rider entries.
 delete from public.race_stage_plan_riders x using public.race_stage_plans sp where x.race_stage_plan_id=sp.id and sp.race_preparation_id=p_preparation and x.rider_id=any(removed);
 update public.race_stage_plans set
 rider_equipment_json=coalesce(rider_equipment_json,'{}')-removed::text[],
 rider_roles_json=coalesce(rider_roles_json,'{}')-removed::text[],
 rider_supplies_json=coalesce(rider_supplies_json,'{}')-removed::text[],
 rider_individual_tactics_json=coalesce(rider_individual_tactics_json,'{}')-removed::text[]
 where race_preparation_id=p_preparation;
 delete from public.race_preparation_riders where race_preparation_id=p_preparation and rider_id=any(removed);
 foreach v in array added loop
 select min(x) into n from generate_series(1,1000) x where not exists(select 1 from public.race_preparation_riders a where a.race_preparation_id=p_preparation and a.start_number=x);
 insert into public.race_preparation_riders(race_preparation_id,rider_id,start_number,race_role,default_equipment_setup_id,availability_snapshot_json,rider_snapshot_json,metadata)
 select p.id,r.id,n,'selected',p.default_equipment_setup_id,jsonb_build_object('availability_status',r.availability_status,'fatigue',r.fatigue,'unavailable_until',r.unavailable_until,'unavailable_reason',r.unavailable_reason),to_jsonb(r),jsonb_build_object('automatic_departure_replacement',true) from public.riders r where r.id=v;
 end loop;
 if not exists(select 1 from public.race_preparation_riders where race_preparation_id=p_preparation and public.race_role_is_captain_v1(race_role)) then
 update public.race_preparation_riders set race_role='team_leader' where id=(select id from public.race_preparation_riders where race_preparation_id=p_preparation order by (rider_id=any(added)) desc,start_number nulls last,id limit 1);
 end if;
 update public.race_preparations set rider_count=(plan->>'rider_count')::integer,metadata=coalesce(metadata,'{}')||jsonb_build_object('departure_lineup_validation',plan) where id=p_preparation;
 perform public.sync_submitted_race_preparation_to_participants_v1(p_preparation);
 return plan;
end $fn$;
revoke all on function private.ppm_apply_departure_lineup_v1(uuid) from public,anon,authenticated;

-- 27-departure-staff-validation-review.sql

create or replace function private.ppm_validate_departure_staff_v1(p_preparation uuid)
returns integer language plpgsql set search_path to 'pg_catalog' as $fn$
declare p public.race_preparations%rowtype; removed uuid[]; n integer;
begin
 select * into strict p from public.race_preparations where id=p_preparation for update nowait;
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then raise exception 'Not a pilot preparation'; end if;
 select coalesce(array_agg(s.staff_id),'{}'::uuid[]) into removed from public.race_preparation_staff s
 where s.race_preparation_id=p.id and (not exists(select 1 from public.club_staff cs where cs.id=s.staff_id and cs.club_id=p.club_id and cs.is_active) or exists(select 1 from public.get_race_preparation_blocked_resources_v1(p.club_id,p.race_id,p.id) b where b.resource_type='staff' and b.resource_id=s.staff_id));
 if cardinality(removed)=0 then return 0; end if;
 perform 1 from public.race_stage_plans where race_preparation_id=p.id order by id for update nowait;
 if exists(select 1 from public.race_stage_plans where race_preparation_id=p.id and (status is distinct from 'draft' or coalesce(engine_stage_payload_json,'{}')<>'{}')) then raise exception 'Stage plan already finalized'; end if;
 delete from public.race_preparation_staff where race_preparation_id=p.id and staff_id=any(removed);
 get diagnostics n=row_count;
 update public.race_preparations set metadata=coalesce(metadata,'{}')||jsonb_build_object('departure_staff_removed',removed) where id=p.id;
 perform private.ppm_reconcile_departure_bonuses_v1(p.id);
 return n;
end $fn$;
revoke all on function private.ppm_validate_departure_staff_v1(uuid) from public,anon,authenticated;

-- 28-departure-shortage-withdrawal-review.sql

create or replace function private.ppm_withdraw_departure_shortage_v1(p_preparation uuid,p_at timestamp without time zone)
returns boolean language plpgsql set search_path to 'pg_catalog' as $fn$
declare p public.race_preparations%rowtype; t private.ppm_race_travel_plans_v1%rowtype; v_plan jsonb; v_table text; v_owner uuid;
begin
 select * into strict p from public.race_preparations where id=p_preparation;
 if not private.ppm_travel_pilot_preparation_v1(p.id) then return false; end if;
 if not pg_try_advisory_xact_lock(hashtextextended('regular-auto-lineup:'||p.club_id::text,0)) then return false; end if;
 select * into strict p from public.race_preparations where id=p_preparation for update nowait;
 select * into strict t from private.ppm_race_travel_plans_v1 where preparation_id=p.id for update nowait;
 if t.actual_departure_game_at is not null or p_at<t.departure_game_at or p_at>=t.race_start_game_at or p.status not in ('submitted','locked','sent_to_engine') then return false; end if;
 perform 1 from public.races where id=p.race_id and status='scheduled' for update nowait;
 if not found then return false; end if;
 v_plan:=private.ppm_departure_lineup_preview_v1(p.id);
 if v_plan->>'mode' is distinct from 'insufficient_eligible_riders' then return false; end if;
 perform 1 from public.race_stage_plans where race_preparation_id=p.id order by id for update nowait;
 if exists(select 1 from public.race_stage_plans where race_preparation_id=p.id and (status is distinct from 'draft' or coalesce(engine_stage_payload_json,'{}')<>'{}')) then raise exception 'Stage plan already finalized'; end if;
 update public.race_team_entries set status='withdrawn',withdrawn_at=now(),missed_startlist_at=now(),decision_reason='Departure lineup unavailable; withdrawn without penalty.',updated_at=now() where id=p.race_team_entry_id and status='accepted';
 if not found then raise exception 'Accepted entry unavailable'; end if;
 delete from public.race_participant_riders where race_id=p.race_id and team_id=p.club_id;
 delete from public.race_participant_teams where race_id=p.race_id and team_id=p.club_id;
 foreach v_table in array array['club_team_cars','club_team_buses','club_equipment_vans','club_medical_vans','club_mobile_workshops'] loop
 execute format('update public.%I set status=''available'',assignment_locked=false,current_assignment_type=null,current_assignment_id=null,current_assignment_label=null,assignment_start_game_date=null,assignment_end_game_date=null,updated_at=now() where club_id=$1 and current_assignment_type=''race_preparation'' and current_assignment_id=$2 and status=''assigned''',v_table) using p.club_id,p.id;
 end loop;
 update public.race_preparations set status='cancelled',startlist_status='missed_startlist',metadata=coalesce(metadata,'{}')||jsonb_build_object('automatic_lineup_withdrawn',true,'departure_shortage',v_plan),updated_at=now() where id=p.id;
 select owner_user_id into v_owner from public.clubs where id=p.club_id;
 if v_owner is not null then
 perform public.create_user_game_notification_v1(v_owner,'RACE_PLAN_NEEDS_ATTENTION','Race departure unavailable','Your team could not field the minimum eligible riders at departure and was withdrawn without an additional penalty.','/dashboard/race-preparation?tab=acceptedRaces',jsonb_build_object('event_type','automatic_lineup_withdrawn','race_id',p.race_id),'automatic-lineup-withdrawn-'||p.race_team_entry_id::text,null);
 end if;
 return true;
end $fn$;
revoke all on function private.ppm_withdraw_departure_shortage_v1(uuid,timestamp without time zone) from public,anon,authenticated;

-- 29-unified-departure-review.sql
-- Local review only; apply after 18 and 19.

set local lock_timeout='3s';
do $guard$ begin if strpos(pg_get_functiondef('private.ppm_record_departure_v1(uuid,timestamp without time zone)'::regprocedure),'Stage-level vehicle assignment requires reconciliation')=0 then raise exception 'Unexpected departure baseline'; end if; end $guard$;
create or replace function private.ppm_record_departure_v1(p_preparation uuid,p_at timestamp without time zone)
returns boolean language plpgsql set search_path to 'pg_catalog' as $fn$
declare v_club uuid; a record; v_removed boolean:=false; v_lineup jsonb;
begin
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then return false; end if;
 select p.club_id into v_club from public.race_preparations p where p.id=p_preparation;
 if v_club is null then return false; end if;
 if not pg_try_advisory_xact_lock(hashtextextended('regular-auto-lineup:'||v_club::text,0)) then return false; end if;
 perform 1 from public.race_preparations p where p.id=p_preparation for update nowait;
 perform 1 from private.ppm_race_travel_plans_v1 t
 join public.race_preparations p on p.id=t.preparation_id join public.races r on r.id=p.race_id
 where t.preparation_id=p_preparation and t.actual_departure_game_at is null and t.finalized_game_at<=p_at
 and p_at>=t.departure_game_at and p_at<t.race_start_game_at
 and p.status in ('submitted','locked','sent_to_engine') and r.status in ('scheduled','active')

 for update of t nowait;
 if not found then return false; end if;
 begin
  v_lineup:=private.ppm_apply_departure_lineup_v1(p_preparation);
  if v_lineup->>'mode'='insufficient_eligible_riders' then
   perform private.ppm_withdraw_departure_shortage_v1(p_preparation,p_at);
   return false;
  end if;
  if not coalesce((v_lineup->>'success')::boolean,false) then raise exception 'Departure lineup validation failed'; end if;
  perform private.ppm_validate_departure_staff_v1(p_preparation);
  for a in select asset_key,asset_id from public.race_preparation_assets where race_preparation_id=p_preparation order by asset_key,asset_id loop
   if not private.ppm_claim_departure_vehicle_v1(p_preparation,a.asset_key,a.asset_id,p_at) then
    if exists(select 1 from public.race_stage_plan_assets x join public.race_stage_plans sp on sp.id=x.race_stage_plan_id where sp.race_preparation_id=p_preparation and x.asset_id=a.asset_id) then
     raise exception using errcode='PZ001',message='Stage-level vehicle assignment requires reconciliation';
    end if;
    delete from public.race_preparation_assets where race_preparation_id=p_preparation and asset_key=a.asset_key and asset_id=a.asset_id;
    v_removed:=true;
   end if;
  end loop;
  if v_removed then perform private.ppm_reconcile_departure_bonuses_v1(p_preparation); end if;
  update private.ppm_race_travel_plans_v1 set actual_departure_game_at=p_at where preparation_id=p_preparation and actual_departure_game_at is null;
  if not found then raise exception using errcode='PZ001',message='Departure already recorded'; end if;
 exception when sqlstate 'PZ001' then
  raise warning 'Pilot departure deferred: %',sqlerrm;
  return false;
 end;
 return true;
end $fn$;

-- 30-physical-vehicle-departure-review.sql

set local lock_timeout='3s';
create or replace function private.ppm_selected_vehicle_can_defer_v1(p_preparation uuid,p_club uuid,p_key text,p_asset uuid)
returns boolean language plpgsql set search_path to 'pg_catalog' as $fn$
declare tab text; eligible boolean;
begin
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then return false; end if;
 if not exists(select 1 from private.ppm_race_travel_plans_v1 t join public.race_preparations p on p.id=t.preparation_id where p.id=p_preparation and p.club_id=p_club and t.actual_departure_game_at is null and t.departure_game_at>public.get_current_game_timestamp()::timestamp) then return false; end if;
 tab:=case p_key when 'team_car' then 'club_team_cars' when 'team_bus' then 'club_team_buses' when 'equipment_van' then 'club_equipment_vans' when 'medical_van' then 'club_medical_vans' when 'mobile_workshop' then 'club_mobile_workshops' end;
 if tab is null then return false; end if;
 execute format('select ((c.status=''available'' and not coalesce(c.assignment_locked,false)) or (c.status=''assigned'' and c.current_assignment_type=''race_preparation'' and private.ppm_can_defer_vehicle_assignment_v1($1,c.current_assignment_id,c.id))) from public.%I c where c.id=$2 and c.club_id=$3 and c.condition_percent>=30 and not exists(select 1 from public.race_preparations p cross join lateral public.get_race_preparation_blocked_resources_v1(p.club_id,p.race_id,p.id) b where p.id=$1 and b.resource_type=''asset'' and b.resource_id=c.id) for update of c',tab)
 into eligible using p_preparation,p_asset,p_club;
 return coalesce(eligible,false);
end $fn$;
revoke all on function private.ppm_selected_vehicle_can_defer_v1(uuid,uuid,text,uuid) from public,anon,authenticated;

-- 31-clock-aware-departures-review.sql
-- Local review only. Preserve daily caller signature; never backdate departure.

set local lock_timeout='3s';
create or replace function private.ppm_record_due_departures_v1(p_day date)
returns integer language plpgsql set search_path=pg_catalog as $fn$
declare t record; n integer:=0; v_now timestamp;
begin
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return 0; end if;
 v_now:=public.get_current_game_timestamp() at time zone 'UTC';
 for t in select x.preparation_id from private.ppm_race_travel_plans_v1 x
 join public.race_preparations p on p.id=x.preparation_id
 join public.races r on r.id=p.race_id
 where x.actual_departure_game_at is null and x.departure_game_at<=v_now
 and x.finalized_game_at<=v_now and v_now<x.race_start_game_at
 and p.status in ('submitted','locked','sent_to_engine') and r.status='scheduled'
 and private.ppm_travel_pilot_preparation_v1(x.preparation_id)
 order by x.departure_game_at,x.preparation_id
 loop
 begin
 if private.ppm_record_departure_v1(t.preparation_id,v_now) then n:=n+1; end if;
 exception when others then
 raise warning 'Departure retry required for % [%]: %',t.preparation_id,sqlstate,sqlerrm;
 end;
 end loop;
 return n;
end $fn$;
revoke all on function private.ppm_record_due_departures_v1(date) from public,anon,authenticated;

-- 32-automatic-departure-scheduler-review.sql
-- Local review only. Preserve existing scheduler and its callers.

set local lock_timeout='3s';
do $patch$
declare d text; needle text:='  return jsonb_build_object(''success'',true,''version'',''automatic_minimum_lineup_v1''';
begin
 d:=pg_get_functiondef('public.process_due_race_startlist_deadlines_v1()'::regprocedure);
 if strpos(d,'automatic-race-lineup-deadline-processor')=0 or strpos(d,'private.ppm_team_composition_deadline_v1')=0 or strpos(d,'private.ppm_record_due_departures_v1')>0 then raise exception 'Unexpected scheduler baseline'; end if;
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected scheduler return anchor'; end if;
 execute replace(d,needle,'  perform private.ppm_record_due_departures_v1(public.get_current_game_date_date());'||chr(10)||needle);
end $patch$;

-- 33-minute-departure-dispatch-review.sql
-- Local review only. No cron installation or production activation.

set local lock_timeout='3s';
create or replace function private.ppm_dispatch_due_departures_v1()
returns integer language plpgsql set search_path=pg_catalog as $fn$
begin
 if not pg_try_advisory_xact_lock(hashtextextended('ppm-minute-departure-dispatch-v1',0)) then return 0; end if;
 if not exists(select 1 from public.game_state where id=true and not is_paused)
 or not exists(select 1 from public.game_clock_config where id=true and not is_paused and speed_multiplier>0)
 or not exists(select 1 from private.ppm_travel_engine_config_v1 where singleton and enabled)
 then return 0; end if;
 return private.ppm_record_due_departures_v1(public.get_current_game_date_date());
end $fn$;
revoke all on function private.ppm_dispatch_due_departures_v1() from public,anon,authenticated;

-- 34-shared-departure-pause-review.sql
-- Local review only. Preserve daily caller signature; never backdate departure.

set local lock_timeout='3s';
create or replace function private.ppm_record_due_departures_v1(p_day date)
returns integer language plpgsql set search_path=pg_catalog as $fn$
declare t record; n integer:=0; v_now timestamp;
begin
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return 0; end if;
 if not exists(select 1 from public.game_state where id=true and not is_paused)
 or not exists(select 1 from public.game_clock_config where id=true and not is_paused and speed_multiplier>0) then return 0; end if;
 v_now:=public.get_current_game_timestamp() at time zone 'UTC';
 for t in select x.preparation_id from private.ppm_race_travel_plans_v1 x
 join public.race_preparations p on p.id=x.preparation_id
 join public.races r on r.id=p.race_id
 where x.actual_departure_game_at is null and x.departure_game_at<=v_now
 and x.finalized_game_at<=v_now and v_now<x.race_start_game_at
 and p.status in ('submitted','locked','sent_to_engine') and r.status='scheduled'
 and private.ppm_travel_pilot_preparation_v1(x.preparation_id)
 order by x.departure_game_at,x.preparation_id
 loop
 begin
 if private.ppm_record_departure_v1(t.preparation_id,v_now) then n:=n+1; end if;
 exception when others then
 raise warning 'Departure retry required for % [%]: %',t.preparation_id,sqlstate,sqlerrm;
 end;
 end loop;
 return n;
end $fn$;
revoke all on function private.ppm_record_due_departures_v1(date) from public,anon,authenticated;

COMMIT;
