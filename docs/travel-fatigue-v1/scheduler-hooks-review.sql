-- Disposable review only. Feature must remain disabled.
begin;
do $patch$
declare d text; needle text; replacement text;
begin
 d:=pg_get_functiondef('private.complete_regular_race_lineup_v1(uuid)'::regprocedure);
 if md5(d) is distinct from '773555c4fed0752c8f15c4498f535300' then raise exception 'Lineup baseline changed'; end if;
 needle:='>= rr.rider_submission_deadline_game_at';
 replacement:='>= private.ppm_team_composition_deadline_v1(e.race_id,e.club_id,rr.rider_submission_deadline_game_at)';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected lineup deadline count'; end if;
 execute replace(d,needle,replacement);
 d:=pg_get_functiondef('public.process_due_race_startlist_deadlines_v1()'::regprocedure);
 if md5(d) is distinct from '12ecfca1294bf9a7bc2c80370ff87193' then raise exception 'Scheduler baseline changed'; end if;
 needle:='coalesce(rr.rider_submission_deadline_game_at,rr.rider_submission_deadline::date::timestamp)';
 replacement:='private.ppm_team_composition_deadline_v1(e.race_id,e.club_id,'||needle||')';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>3 then raise exception 'Unexpected reminder deadline count'; end if;
 d:=replace(d,needle,replacement);
 needle:='rer.rider_submission_deadline_game_at as rider_deadline_game_at';
 replacement:='private.ppm_team_composition_deadline_v1(rte.race_id,rte.club_id,rer.rider_submission_deadline_game_at) as rider_deadline_game_at';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected scheduler deadline count'; end if;
 execute replace(d,needle,replacement);
end
$patch$;
commit;
-- Existing automatic lineup eligibility and financial idempotency retained.
-- Before activation: enforce eligible early-plan writers, atomic reservations,
-- recheck deadline under entry lock, handle missed departure and postponement,
-- verify reminder deduplication and normal/early mixed-race fixtures.
