begin;
create or replace function private.ppm_departure_lineup_preview_v1(p_preparation uuid)
returns jsonb language plpgsql volatile set search_path to 'pg_catalog' as $fn$
declare eligible uuid[]; retained uuid[]; removed uuid[]; added uuid[]; minimum integer; maximum integer;
begin
 select rr.min_riders_per_team,rr.max_riders_per_team into strict minimum,maximum
 from public.race_preparations p join public.race_entry_rules rr on rr.race_id=p.race_id where p.id=p_preparation;
 if minimum is null or minimum<1 or maximum is null or maximum<minimum then raise exception 'Invalid race lineup limits'; end if;
 eligible:=private.ppm_departure_eligible_riders_v1(p_preparation);
 select coalesce(array_agg(rider_id order by start_number nulls last,rider_id) filter(where rider_id=any(eligible)),'{}'::uuid[]),
 coalesce(array_agg(rider_id) filter(where not rider_id=any(eligible)),'{}'::uuid[])
 into retained,removed from public.race_preparation_riders where race_preparation_id=p_preparation;
 if cardinality(retained)>maximum then raise exception 'Retained lineup exceeds maximum'; end if;
 if cardinality(eligible)<minimum then
 return jsonb_build_object('success',false,'mode','insufficient_eligible_riders','eligible_count',cardinality(eligible),'minimum',minimum);
 end if;
 added:=array(select id from unnest(eligible) x(id) where not id=any(retained) order by random() limit greatest(0,minimum-cardinality(retained)));
 return jsonb_build_object('success',true,'retained',retained,'removed',removed,'added',added,'minimum',minimum,'rider_count',cardinality(retained)+cardinality(added));
end $fn$;
revoke all on function private.ppm_departure_lineup_preview_v1(uuid) from public,anon,authenticated;
commit;
