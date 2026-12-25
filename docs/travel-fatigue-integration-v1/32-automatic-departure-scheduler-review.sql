-- Local review only. Preserve existing scheduler and its callers.
begin;
set local lock_timeout='3s';
do $patch$
declare d text; needle text:='  return jsonb_build_object(''success'',true,''version'',''automatic_minimum_lineup_v1''';
begin
 d:=pg_get_functiondef('public.process_due_race_startlist_deadlines_v1()'::regprocedure);
 if strpos(d,'automatic-race-lineup-deadline-processor')=0 or strpos(d,'private.ppm_team_composition_deadline_v1')=0 or strpos(d,'private.ppm_record_due_departures_v1')>0 then raise exception 'Unexpected scheduler baseline'; end if;
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected scheduler return anchor'; end if;
 execute replace(d,needle,'  perform private.ppm_record_due_departures_v1(public.get_current_game_date_date());'||chr(10)||needle);
end $patch$;
commit;
