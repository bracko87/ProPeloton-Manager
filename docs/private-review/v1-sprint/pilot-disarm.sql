-- Before the first claim only. Restore workers after this succeeds.
begin;
set local lock_timeout='2s';
do $body$
declare s constant uuid:='d5c73ef5-1124-4a32-ba71-464f9a98b608';
begin
  perform pg_advisory_xact_lock(hashtextextended('phase11b_circuit_breaker:'||s::text,0));
  perform pg_advisory_xact_lock(hashtextextended('phase11b_claim:'||s::text,0));
  perform 1 from private.v1_line_pilot where stage_id=s for update;
  if exists(select from public.race_stage_simulation_runs where stage_id=s)
     or exists(select from private.mountain_route_v1 where stage_id=s)
     or exists(select from private.mountain_run_v1 where stage_id=s)
     or exists(select from public.race_stage_safe_calculation_v1 where stage_id=s)
     or exists(select from public.race_stage_authoritative_runs where stage_id=s)
  then raise exception 'Claim history exists. Keep the pinned worker and investigate.'; end if;
  delete from private.v1_line_pilot where stage_id=s;
end;
$body$;
commit;
