begin;
create or replace function private.ppm_race_extra_lodging_days_v1(p_race uuid,p_club uuid)
returns integer language sql stable set search_path=pg_catalog as $$
 select case when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
 then coalesce((select t.travel_days-1 from private.ppm_race_travel_plans_v1 t join public.race_preparations p on p.id=t.preparation_id where p.race_id=p_race and p.club_id=p_club),0)
 else 0 end
$$;
revoke all on function private.ppm_race_extra_lodging_days_v1(uuid,uuid) from public,anon,authenticated;
do $patch$
declare d text; a text := '    v_race_days,'||chr(10)||'    v_rider_count,'||chr(10)||'    v_staff_count'||chr(10)||'  );';
begin
 select pg_get_functiondef('public.quote_race_preparation_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)'::regprocedure) into d;
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected race quote lodging anchor'; end if;
 d:=replace(d,a,replace(a,'v_race_days,','v_race_days + private.ppm_race_extra_lodging_days_v1(p_race_id,p_club_id),'));
 execute d;
end $patch$;
commit;
select 'EARLY TRAVEL LODGING QUOTE INSTALLED' as result;
