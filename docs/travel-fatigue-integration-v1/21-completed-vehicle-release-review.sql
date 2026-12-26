begin;
set local lock_timeout='3s';
do $patch$
declare d text; n text;
begin
 d:=pg_get_functiondef('private.ppm_release_completed_race_vehicles_v1(boolean)'::regprocedure);
 if md5(d)<>'4e0c80e1345cf2d87b05289071b57ca9' then raise exception 'Unexpected release baseline'; end if;
 n:=regexp_replace(d, ' and not exists\(select 1 from public\.race_preparation_assets x.*?r\.status not in \(''completed'',''cancelled''\)\)\$q\$', '$q$', 'g');
 if n=d or strpos(n,'from public.race_preparation_assets x')>0 or strpos(n,'from public.race_stage_plan_assets x')>0 then raise exception 'Release guard replacement failed'; end if;
 execute n;
end $patch$;
commit;
