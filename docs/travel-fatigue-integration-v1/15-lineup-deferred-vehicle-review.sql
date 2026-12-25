-- Review component only. Do not install independently of submission/departure integration.
begin;
set local lock_timeout='3s';
do $patch$
declare d text; a text:='c.current_assignment_id=$2)) AND NOT EXISTS';
begin
 d:=pg_get_functiondef('private.complete_regular_race_lineup_v1(uuid)'::regprocedure);
 if md5(d)<>'63d918683ea76a085eea957584a57f53' then raise exception 'Unexpected lineup baseline'; end if;
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected lineup anchor'; end if;
 execute replace(d,a,'(c.current_assignment_id=$2 OR private.ppm_can_defer_vehicle_assignment_v1($2,c.current_assignment_id,c.id)))) AND NOT EXISTS');
end $patch$;
commit;
