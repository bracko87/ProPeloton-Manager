-- Local review only.
begin;
do $patch$
declare d text; needle text:='and p.race_id<>p_race_id'; replacement text;
begin
 d:=pg_get_functiondef('public.get_race_preparation_blocked_resources_v1(uuid,uuid,uuid)'::regprocedure);
 if position('TRAVEL_DEDUP_OVERLAP_V1' in d)>0 then return; end if;
 if position('private.ppm_travel_resource_reservations_v1' in d)=0 or (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected overlap definition'; end if;
 replacement:=needle||'
   -- TRAVEL_DEDUP_OVERLAP_V1
   and not exists(select 1 from overlapping_preps op where op.race_preparation_id=p.id)';
 execute replace(d,needle,replacement);
end
$patch$;
commit;
