-- Local review only; fixed recovery API, no reservation changes.
begin;

create or replace function public.get_race_travel_option_v1(p_race_id uuid,p_club_id uuid)
returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $$
declare p_id uuid; p_status text; t record; v_start timestamp; v_lock timestamp; v_enabled boolean; v_fatigue integer; v_points integer;
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid()) then raise exception 'Not authorized' using errcode='42501'; end if;
 select enabled into v_enabled from private.ppm_travel_engine_config_v1 where singleton;
 select id,status into p_id,p_status from public.race_preparations where race_id=p_race_id and club_id=p_club_id;
 select * into t from private.ppm_race_travel_plans_v1 where preparation_id=p_id;
 v_start:=private.registration_v2_stage1_at(p_race_id);
 v_lock:=private.ppm_effective_composition_deadline_v1(p_id,public.get_exact_rider_submission_deadline_game_at_v1(p_race_id));
 if v_enabled then
 select f.net_travel_fatigue,private.ppm_arrival_recovery_points_v1(f.flight_class,f.hotel_level) into v_fatigue,v_points from public.races r cross join lateral public.get_team_travel_fatigue_profile_v1(p_club_id,coalesce(to_jsonb(r)->>'country_code',to_jsonb(r)->>'host_country_code')) f where r.id=p_race_id;
 select coalesce(max(l.daily_recovery_points),v_points) into v_points from private.ppm_travel_fatigue_ledger_v1 l where l.preparation_id=p_id;
 end if;
 return jsonb_build_object('estimated_travel_fatigue',v_fatigue,'potential_extra_recovery_two',v_points,'potential_extra_recovery_three',2*v_points,'enabled',coalesce(v_enabled,false),'preparation_id',p_id,'travel_days',coalesce(t.travel_days,1),'departure_game_at',coalesce(t.departure_game_at,v_start-interval '1 day'),'actual_departure_game_at',t.actual_departure_game_at,'composition_lock_game_at',v_lock,'editable',coalesce(v_enabled and p_status='draft' and t.actual_departure_game_at is null and exists(select 1 from public.race_preparations p where p.id=p_id and p.startlist_status='draft' and p.finance_transaction_id is null) and private.registration_v2_enabled(p_race_id) and public._get_current_game_clock_ts()<v_lock and exists(select 1 from public.race_team_entries where race_id=p_race_id and club_id=p_club_id and status='accepted'),false));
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

-- Owner-only first release; requires existing draft. Verify permissions, clock
-- equivalence, category eligibility and API behavior with fixtures before activation.


create or replace function public.get_club_travel_calendar_v1(p_club_id uuid,p_from date,p_to date)
returns table(race_id uuid,race_name text,travel_days smallint,departure_game_at timestamp,composition_lock_game_at timestamp,actual_departure_game_at timestamp)
language plpgsql stable security definer set search_path=pg_catalog as $$
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid()) then raise exception 'Not authorized' using errcode='42501'; end if;
 if p_from is null or p_to is null or p_to<p_from or p_to-p_from>62 then raise exception 'Invalid calendar period'; end if;
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return; end if;
 return query select r.id,r.name::text,t.travel_days,t.departure_game_at,private.ppm_effective_composition_deadline_v1(p.id,public.get_exact_rider_submission_deadline_game_at_v1(r.id)),t.actual_departure_game_at
 from private.ppm_race_travel_plans_v1 t join public.race_preparations p on p.id=t.preparation_id join public.races r on r.id=p.race_id
 where p.club_id=p_club_id and r.status in ('scheduled','active','completed')
 and t.composition_lock_game_at::date<=p_to and r.start_date::date>=p_from
 order by t.departure_game_at,r.id;
end $$;
revoke all on function public.get_club_travel_calendar_v1(uuid,date,date) from public,anon,authenticated;
grant execute on function public.get_club_travel_calendar_v1(uuid,date,date) to authenticated;

commit;
