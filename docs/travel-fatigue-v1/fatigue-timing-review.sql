-- Disposable review only. Do not enable feature.
begin;
do $patch$
declare d text; needle text; replacement text;
begin
 d:=pg_get_functiondef('public.get_rider_travel_fatigue_impacts_for_date_v1(date)'::regprocedure);
 if md5(d) is distinct from 'bd54087a555ba8beb3c583d9dc279387' then raise exception 'Travel fatigue baseline changed'; end if;
 needle:='r.start_date = p_travel_date + 1';
 replacement:='(case when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then coalesce((select t.departure_game_at::date from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id),r.start_date::date-1) else r.start_date::date-1 end) = p_travel_date';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected travel date predicate'; end if;
 execute replace(d,needle,replacement);
end
$patch$;
commit;
-- Retains existing fatigue profile, daily recovery, aggregation and cap.
-- Before activation: verify missed departure, scheduler ordering, reschedules,
-- historical replay and exactly-once processing. Moving fatigue earlier alone
-- does not guarantee a benefit under linear recovery; balance separately.
