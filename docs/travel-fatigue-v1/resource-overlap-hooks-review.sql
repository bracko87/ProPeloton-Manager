-- Disposable review only. No activation.
begin;
do $patch$
declare d text; needle text; replacement text;
begin
 d:=pg_get_functiondef('public.get_race_preparation_blocked_resources_v1(uuid,uuid,uuid)'::regprocedure);
 if md5(d) is distinct from 'ebd532a4c197a8c571c6b29d59d2748e' then raise exception 'Resource baseline changed'; end if;
 needle:='r.start_date::date start_date';
 replacement:='case when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then least(r.start_date::date,(select min(t.composition_lock_game_at::date) from private.ppm_race_travel_plans_v1 t join public.race_preparations p on p.id=t.preparation_id where p.race_id=r.id and p.club_id=p_club_id)) else r.start_date::date end start_date';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>2 then raise exception 'Unexpected resource window count'; end if;
 d:=replace(d,needle,replacement);
 needle:='and r.start_date::date<=tr.end_date';
 replacement:='and (case when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then least(r.start_date::date,(select t.composition_lock_game_at::date from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id)) else r.start_date::date end)<=tr.end_date';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected overlap predicate count'; end if;
 execute replace(d,needle,replacement);
end
$patch$;
commit;
-- Extends existing same-club overlap and national duty lookup conservatively
-- at calendar-day precision. Does not provide transactional exclusion by itself.
-- Before activation: validate squad identity, reverse national duty writers,
-- slot-only assets, concurrent submissions, actual completion and cancellation.
