begin;
create or replace function private.ppm_apply_travel_recovery_v1(p_rider uuid,p_day date,p_before integer,p_delta integer,p_rest boolean)
returns integer language plpgsql set search_path = pg_catalog as $$
declare
  t record;
  n integer;
begin
  if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return p_before; end if;
  -- Only finalized, reserved early departures qualify.
  select p.preparation_id,p.travel_days into t
  from private.ppm_race_travel_plans_v1 p
  join private.ppm_travel_resource_reservations_v1 s on s.preparation_id=p.preparation_id and s.resource_type='rider' and s.resource_id=p_rider
  join public.race_preparations rp on rp.id=p.preparation_id
  join public.races r on r.id=rp.race_id
  where p.departure_game_at::date=p_day
    and rp.status in ('submitted','locked','sent_to_engine')
    and r.status not in ('cancelled','weather_cancelled')
  order by p.preparation_id limit 1;
  if found then
    insert into private.ppm_travel_fatigue_ledger_v1(preparation_id,rider_id,departure_date,travel_days,actual_fatigue)
    values(t.preparation_id,p_rider,p_day,t.travel_days,greatest(0,least(10,p_delta)))
    on conflict do nothing;
    return p_before;
  end if;
  if not coalesce(p_rest,false) or p_delta<>0 then return p_before; end if;
  select l.* into t from private.ppm_travel_fatigue_ledger_v1 l
  join private.ppm_race_travel_plans_v1 p on p.preparation_id=l.preparation_id
  join private.ppm_travel_resource_reservations_v1 s on s.preparation_id=l.preparation_id and s.resource_type='rider' and s.resource_id=p_rider
  join public.race_preparations rp on rp.id=p.preparation_id
  join public.races r on r.id=rp.race_id
  where l.rider_id=p_rider and p_day>l.departure_date and p_day<l.departure_date+l.travel_days
    and p_day<p.race_start_game_at::date and r.status not in ('cancelled','weather_cancelled')
  order by l.departure_date desc limit 1;
  if not found then return p_before; end if;
  n:=least(greatest(0,p_before),private.ppm_early_arrival_recovery_v1(t.travel_days::integer,t.actual_fatigue::integer,p_day-t.departure_date));
  insert into private.ppm_travel_recovery_ledger_v1(preparation_id,rider_id,recovery_date,actual_recovery)
  values(t.preparation_id,p_rider,p_day,n) on conflict do nothing;
  if found then return p_before-n; end if;
  return p_before;
end $$;
revoke all on function private.ppm_apply_travel_recovery_v1(uuid,date,integer,integer,boolean) from public,anon,authenticated;
do $$
declare d text; needle text := '    v_outcome := ''none'';'; replacement text;
begin
  select pg_get_functiondef('public.process_daily_fatigue()'::regprocedure) into d;
  if md5(d)<>'7bed556c59758ce1af2f1a90c4077e51' then raise exception 'daily fatigue definition changed'; end if;
  if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'unexpected integration anchor'; end if;
  replacement := '    v_new_fatigue := private.ppm_apply_travel_recovery_v1(r.id,v_processed_date,v_new_fatigue,least(v_travel_fatigue_delta, greatest(0,100-v_fatigue_before_travel)),v_rested and not coalesce(r.participated,false) and r.activity_source is distinct from ''race'' and v_travel_fatigue_delta=0);' || chr(10) || needle;
  d:=replace(d,needle,replacement);
  d:=replace(d,'  v_new_fatigue integer;','  v_new_fatigue integer;'||chr(10)||'  v_fatigue_before_travel integer;');
  d:=replace(d,'    if v_travel_fatigue_delta > 0 then','    v_fatigue_before_travel := v_new_fatigue;'||chr(10)||'    if v_travel_fatigue_delta > 0 then');
  execute d;
end $$;
commit;
-- Review only: reservation lifecycle, zero-load travel conflicts, concurrency and
-- actual departure confirmation must be validated before enabling the feature.
