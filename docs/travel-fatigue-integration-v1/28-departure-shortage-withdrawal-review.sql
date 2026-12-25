begin;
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
commit;
