-- Local review only; apply after 18 and 19.
begin;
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
commit;
