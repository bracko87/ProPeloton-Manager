-- Review candidate only. Preserve existing hidden/authoritative result guards.
do $patch$
declare src text; anchor text:='  update public.race_stage_simulation_runs'||chr(10)||'  set status = ''failed'',';
begin
 select pg_get_functiondef('public.universal_race_stage_fail_calculation_v1(uuid,uuid,text,jsonb)'::regprocedure) into src;
 if strpos(src,'late_primary_safe_owner_guard_v2')>0 then return; end if;
 src := replace(src,chr(13)||chr(10),chr(10));
 if strpos(src,anchor)=0 or strpos(substring(src from strpos(src,anchor)+length(anchor)),anchor)>0 then raise exception 'Unexpected failure handler definition; anchor=%, source=%',anchor,src; end if;
 execute replace(src,anchor,$guard$
  -- late_primary_safe_owner_guard_v2
  if exists(select 1 from public.race_stage_safe_calculation_v1 sf
      where sf.stage_id=p_stage_id and sf.simulation_run_id=p_simulation_run_id
        and sf.status in ('pending','running'))
  then
    return jsonb_build_object('status','ignored_safe_mode_owned','stage_id',p_stage_id,'simulation_run_id',p_simulation_run_id);
  end if;
$guard$||anchor);
end;
$patch$;
