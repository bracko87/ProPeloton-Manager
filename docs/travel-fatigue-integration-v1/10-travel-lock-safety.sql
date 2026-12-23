-- Local candidate: fail fast on concurrent race preparation changes.
begin;
do $patch$
declare d text;
 a text:='perform pg_advisory_xact_lock(hashtextextended(''regular-auto-lineup:'' || p.club_id::text,0));';
 b text:='if not pg_try_advisory_xact_lock(hashtextextended(''regular-auto-lineup:'' || p.club_id::text,0)) then raise exception using errcode=''55P03'',message=''Race preparation busy; please retry''; end if;';
begin
 d:=pg_get_functiondef('private.ppm_set_travel_option_v1(uuid,integer)'::regprocedure);
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected club lock baseline'; end if;
 d:=replace(d,a,b);
 a:='and status=''accepted'' for update;';
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected entry lock baseline'; end if;
 d:=replace(d,a,'and status=''accepted'' for update nowait;');
 a:='where id=p_preparation_id for update;';
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected preparation lock baseline'; end if;
 d:=replace(d,a,'where id=p_preparation_id for update nowait;');
 execute d;
end $patch$;
commit;
