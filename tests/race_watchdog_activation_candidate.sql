-- Review candidate. Apply only in isolated validation until ownership integration passes.
do $patch$
declare src text; name text; anchor text;
begin
 foreach name in array array['universal_race_safe_mode_watchdog_v1','universal_race_stage_fast_safe_guard_v1'] loop
  select pg_get_functiondef(to_regprocedure('public.'||name||'()')) into src;
  if src is null then raise exception 'Missing watchdog %',name; end if;
  if strpos(src,'confirmed_activation_v1')>0 then continue; end if;
  anchor:='    perform public.universal_race_stage_enable_safe_mode_v1(';
  if (length(src)-length(replace(src,anchor,'')))/length(anchor)<>1 then raise exception 'Unexpected activation anchor %',name; end if;
  src:=replace(src,'  v_switched integer := 0;','  v_switched integer := 0;'||chr(10)||'  v_activation jsonb;');
  src:=replace(src,anchor,'    v_activation := public.universal_race_stage_enable_safe_mode_v1(');
  anchor:='    insert into public.race_engine_calculation_survival_audit_v1(';
  if (length(src)-length(replace(src,anchor,'')))/length(anchor)<>1 then raise exception 'Unexpected audit anchor %',name; end if;
  src:=replace(src,anchor,$guard$
    -- confirmed_activation_v1
    if v_activation->>'status' is distinct from 'safe_mode_enabled' then continue; end if;
$guard$||anchor);
  if name='universal_race_safe_mode_watchdog_v1' then
    -- Include failed payload-loaded runs, not healthy running payload loads.
    anchor:='''pass1_started'',''pass1_payload_loading'',''pass1_resume_failed'',';
    if strpos(src,anchor)=0 then raise exception 'Missing failed phase anchor'; end if;
    src:=replace(src,anchor,anchor||'''payload_loaded'',');
  end if;
  execute src;
 end loop;
end;
$patch$;
