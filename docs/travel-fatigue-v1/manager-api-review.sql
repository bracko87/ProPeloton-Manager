begin;
create or replace function public.get_race_travel_option_v1(p_race_id uuid,p_club_id uuid)
returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $$
declare p_id uuid; p_status text; t record; v_start timestamp; v_lock timestamp; v_enabled boolean; v_fatigue integer;
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid()) then raise exception 'Not authorized' using errcode='42501'; end if;
 select enabled into v_enabled from private.ppm_travel_engine_config_v1 where singleton;
 select id,status into p_id,p_status from public.race_preparations where race_id=p_race_id and club_id=p_club_id;
 select * into t from private.ppm_race_travel_plans_v1 where preparation_id=p_id;
 v_start:=private.registration_v2_stage1_at(p_race_id);
 v_lock:=private.ppm_effective_composition_deadline_v1(p_id,public.get_exact_rider_submission_deadline_game_at_v1(p_race_id));
 if v_enabled then
 select f.net_travel_fatigue into v_fatigue from public.races r cross join lateral public.get_team_travel_fatigue_profile_v1(p_club_id,coalesce(to_jsonb(r)->>'country_code',to_jsonb(r)->>'host_country_code')) f where r.id=p_race_id;
 end if;
 return jsonb_build_object('estimated_travel_fatigue',v_fatigue,'potential_extra_recovery_two',private.ppm_early_arrival_recovery_v1(2,v_fatigue,1),'potential_extra_recovery_three',private.ppm_early_arrival_recovery_v1(3,v_fatigue,1)+private.ppm_early_arrival_recovery_v1(3,v_fatigue,2),'enabled',coalesce(v_enabled,false),'preparation_id',p_id,'travel_days',coalesce(t.travel_days,1),'departure_game_at',coalesce(t.departure_game_at,v_start-interval '1 day'),'actual_departure_game_at',t.actual_departure_game_at,'composition_lock_game_at',v_lock,'editable',coalesce(v_enabled and p_status='draft' and private.registration_v2_enabled(p_race_id) and public._get_current_game_clock_ts()<v_lock and exists(select 1 from public.race_team_entries where race_id=p_race_id and club_id=p_club_id and status='accepted'),false));
end $$;
create or replace function public.set_race_travel_option_v1(p_race_id uuid,p_club_id uuid,p_days integer)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare p_id uuid;
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid()) then raise exception 'Not authorized' using errcode='42501'; end if;
 if p_days is null or p_days not in (1,2,3) then raise exception 'Invalid travel option'; end if;
 select id into strict p_id from public.race_preparations where race_id=p_race_id and club_id=p_club_id;
 perform private.ppm_set_travel_option_v1(p_id,p_days);
 return public.get_race_travel_option_v1(p_race_id,p_club_id);
end $$;
revoke all on function public.get_race_travel_option_v1(uuid,uuid),public.set_race_travel_option_v1(uuid,uuid,integer) from public,anon,authenticated;
grant execute on function public.get_race_travel_option_v1(uuid,uuid),public.set_race_travel_option_v1(uuid,uuid,integer) to authenticated;
commit;
-- Owner-only first release; requires existing draft. Verify permissions, clock
-- equivalence, category eligibility and API behavior with fixtures before activation.
