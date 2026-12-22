-- Local review only; apply after resource-overlap-hooks-review.sql.
begin;
do $patch$
declare d text; needle text; replacement text;
begin
 d:=pg_get_functiondef('public.get_race_preparation_blocked_resources_v1(uuid,uuid,uuid)'::regprocedure);
 if position('private.ppm_race_travel_plans_v1' in d)=0 then raise exception 'Prior travel overlap patch missing'; end if;
 needle:='      is distinct from p_race_id;';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected overlap anchor'; end if;
 replacement:='      is distinct from p_race_id
 union all
 select s.resource_type,s.resource_id,a.asset_key,a.asset_slot_key,
        p.id,p.race_id,r.name,lower(s.reserved_during)::date,
        greatest(coalesce(r.end_date::date,r.start_date::date),tr.end_date)
 from private.ppm_travel_resource_reservations_v1 s
 join public.race_preparations p on p.id=s.preparation_id
 join public.races r on r.id=p.race_id
 cross join target_race tr
 left join public.race_preparation_assets a on s.resource_type=''asset'' and a.race_preparation_id=p.id and a.asset_id=s.resource_id
 where coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
   and p.id is distinct from p_exclude_race_preparation_id
   and p.race_id<>p_race_id
   and r.status not in (''completed'',''cancelled'',''weather_cancelled'')
   and lower(s.reserved_during)::date<=tr.end_date
   and (p.club_id=p_club_id or (s.resource_type=''rider'' and exists(select 1 from public.club_riders cr where cr.club_id=p_club_id and cr.rider_id=s.resource_id)));';
 execute replace(d,needle,replacement);
end
$patch$;
commit;
-- Conservative hold until terminal status; can block future assignments even
-- when the expected finish precedes them. Review before enabling.
-- Reverse national duty writes and concurrent assignment paths remain pending.
