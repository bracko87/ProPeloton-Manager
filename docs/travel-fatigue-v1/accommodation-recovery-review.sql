-- Review candidate only: not wired into daily fatigue until duplicate bonus audit.
begin;
create or replace function private.ppm_accommodation_recovery_v1(p_travel_days integer,p_actual_travel_fatigue integer,p_recovery_day integer,p_hotel_bonus integer)
returns integer language sql immutable strict set search_path=pg_catalog as $$
 select case when p_travel_days in (2,3) and p_recovery_day between 1 and p_travel_days-1 and p_actual_travel_fatigue>0
 then private.ppm_early_arrival_recovery_v1(p_travel_days,p_actual_travel_fatigue,p_recovery_day)+greatest(0,least(1,p_hotel_bonus))
 else 0 end
$$;
revoke all on function private.ppm_accommodation_recovery_v1(integer,integer,integer,integer) from public,anon,authenticated;
create or replace function private.ppm_hotel_recovery_bonus_v1(p_club uuid,p_country text)
returns integer language sql stable set search_path=pg_catalog as $$
 select coalesce((select greatest(0,least(1,coalesce((c.effect_json->>'recovery_bonus')::integer,0)))
 from public.get_team_travel_fatigue_profile_v1(p_club,p_country) f
 join public.team_policy_option_catalog c on c.policy_key='hotel_level' and c.option_code=f.hotel_level and c.is_active
 limit 1),0)
$$;
revoke all on function private.ppm_hotel_recovery_bonus_v1(uuid,text) from public,anon,authenticated;
do $test$
begin
 if private.ppm_accommodation_recovery_v1(3,8,1,1)<>3 or private.ppm_accommodation_recovery_v1(3,8,2,1)<>3
 or private.ppm_accommodation_recovery_v1(3,8,1,0)<>2 or private.ppm_accommodation_recovery_v1(1,8,1,1)<>0
 or private.ppm_accommodation_recovery_v1(3,0,1,1)<>0 or private.ppm_accommodation_recovery_v1(3,8,3,1)<>0
 or private.ppm_accommodation_recovery_v1(2,8,1,99)<>3 then raise exception 'Accommodation recovery bounds failed'; end if;
end $test$;
commit;
select 'ACCOMMODATION RECOVERY HELPER INSTALLED' as result;
