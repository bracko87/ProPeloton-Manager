begin;
CREATE OR REPLACE FUNCTION public.get_race_travel_option_v1(p_race_id uuid, p_club_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p_id uuid; p_status text; t record; v_start timestamp; v_lock timestamp; v_enabled boolean; v_fatigue integer; v_points integer;
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid()) then raise exception 'Not authorized' using errcode='42501'; end if;
 v_enabled:=private.ppm_travel_pilot_club_v1(p_club_id);
 select id,status into p_id,p_status from public.race_preparations where race_id=p_race_id and club_id=p_club_id;
 select * into t from private.ppm_race_travel_plans_v1 where preparation_id=p_id;
 v_start:=private.registration_v2_stage1_at(p_race_id);
 v_lock:=private.ppm_effective_composition_deadline_v1(p_id,public.get_exact_rider_submission_deadline_game_at_v1(p_race_id));
 if v_enabled then
 select f.net_travel_fatigue,private.ppm_arrival_recovery_points_v1(f.flight_class,f.hotel_level) into v_fatigue,v_points from public.races r cross join lateral public.get_team_travel_fatigue_profile_v1(p_club_id,coalesce(to_jsonb(r)->>'country_code',to_jsonb(r)->>'host_country_code')) f where r.id=p_race_id;
 select coalesce(max(l.daily_recovery_points),v_points) into v_points from private.ppm_travel_fatigue_ledger_v1 l where l.preparation_id=p_id;
 end if;
 return jsonb_build_object('available_travel_days',coalesce((select jsonb_agg(g.days order by g.days) from generate_series(1,3) g(days) cross join lateral private.ppm_travel_schedule_v1(v_start,public.get_exact_rider_submission_deadline_game_at_v1(p_race_id),g.days) sc where (public.get_current_game_timestamp() at time zone 'UTC') < sc.composition_lock_game_at),'[]'::jsonb),'estimated_travel_fatigue',v_fatigue,'potential_extra_recovery_two',v_points,'potential_extra_recovery_three',2*v_points,'enabled',coalesce(v_enabled,false),'preparation_id',p_id,'travel_days',coalesce(t.travel_days,1),'departure_game_at',coalesce(t.departure_game_at,v_start-interval '1 day'),'actual_departure_game_at',t.actual_departure_game_at,'composition_lock_game_at',v_lock,'editable',coalesce(v_enabled and p_status='draft' and t.actual_departure_game_at is null and exists(select 1 from public.race_preparations p where p.id=p_id and p.startlist_status='draft' and p.finance_transaction_id is null) and private.registration_v2_enabled(p_race_id) and exists(select 1 from public.races where id=p_race_id and status='scheduled') and (public.get_current_game_timestamp() at time zone 'UTC')<v_lock and exists(select 1 from public.race_team_entries where race_id=p_race_id and club_id=p_club_id and status='accepted'),false));
end $function$
;
commit;
