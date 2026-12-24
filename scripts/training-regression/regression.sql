\set ON_ERROR_STOP on
-- Run only against a disposable PostgreSQL database. No game connection is required.
create table public.trn_test_progress (rider_id uuid not null, attribute_code text not null, delta numeric not null);
create function public.add_rider_attribute_progress_delta(p_rider_id uuid,p_attribute_code text,p_delta numeric) returns void language sql as $$
  insert into public.trn_test_progress values ($1,$2,$3);
$$;
\ir production-baseline.sql

-- Compile the exact activity decision block from each installed function, not a JS reimplementation.
-- The surrounding database queries are intentionally excluded: this is an isolated logic regression.
create function public.trn_test_install_decisions() returns void language plpgsql as $$
declare
  fn text;
  src text;
  segment text;
  start_at int;
  end_at int;
begin
  foreach fn in array array['process_daily_regular_training_base_head_coach_v1()', 'process_daily_coach_regular_training_v1(date)'] loop
    src := replace(pg_get_functiondef(('public.'||fn)::regprocedure),chr(13),'');
    start_at := strpos(src,'    v_activity_type := ''training'';');
    if strpos(src,'    -- TRN-001:') > 0 then start_at := strpos(src,'    -- TRN-001:'); end if;
    end_at := strpos(substring(src from start_at), E'\n    begin\n');
    if start_at <= 0 or end_at <= 0 then raise exception 'cannot extract decision block %',fn; end if;
    segment := substring(src from start_at for end_at-1);
    segment := replace(segment,'r.availability_status','p_status');
    execute format($definition$
      create or replace function public.%I(p_focus text,p_intensity text,p_status text)
      returns jsonb language plpgsql as $body$
      declare
        v_focus_code text := p_focus;
        v_resolved_intensity text := p_intensity;
        v_activity_type text;
        v_development_eligible boolean;
        v_recovery_bonus int;
        v_fatigue_load int;
        v_development_value_base numeric;
      begin
        %s
        return jsonb_build_object('focus',v_focus_code,'intensity',v_resolved_intensity,'activity',v_activity_type,'eligible',v_development_eligible,'load',v_fatigue_load,'bonus',v_recovery_bonus,'gain',v_development_value_base);
      end;
      $body$;
    $definition$,case when fn like '%base_head%' then 'trn_test_manual' else 'trn_test_coach' end,segment);
  end loop;
end;
$$;
select public.trn_test_install_decisions();
create table public.trn_before as
select mode, focus, intensity, health,
       case when mode='manual' then public.trn_test_manual(focus,intensity,health) else public.trn_test_coach(focus,intensity,health) end outcome
from unnest(array['manual','coach']) mode
cross join unnest(array['general','sprint','climbing','flat','time_trial','endurance','resistance','race_iq','teamwork','recovery','day_off']) focus
cross join unnest(array['recovery','light','normal','hard']) intensity
cross join unnest(array['fit','not_fully_fit']) health;
do $$
begin
  if (select count(*) from public.trn_before where focus not in ('day_off','recovery') and intensity='recovery' and outcome->>'load'='14' and outcome->>'eligible'='true') <> 36 then
    raise exception 'TRN-001 baseline not reproduced';
  end if;
end $$;

create table public.trn_before_focus (focus text, attribute_code text, delta numeric);
do $$
declare f text;
begin
  foreach f in array array['general','sprint','climbing','flat','time_trial','endurance','resistance','race_iq','teamwork'] loop
    truncate public.trn_test_progress;
    perform public.apply_focus_progress('00000000-0000-0000-0000-000000000001',f,1);
    insert into public.trn_before_focus select f,attribute_code,delta from public.trn_test_progress;
  end loop;
  if (select count(*) from public.trn_before_focus where focus in ('endurance','resistance','race_iq','teamwork') and abs(delta-1::numeric/9)<0.00000001) <> 36 then
    raise exception 'TRN-002 baseline not reproduced';
  end if;
end $$;
\echo Baseline reproduced: 36 recovery-intensity cases and 36 generic specialist allocations.
-- Execute the actual live fatigue legacy-load decision, before and after the patch.
create function public.trn_test_install_fatigue() returns void language plpgsql as $$
declare src text; start_at int; end_at int; segment text;
begin
  src := replace(pg_get_functiondef('public.process_daily_fatigue()'::regprocedure),chr(13),'');
  start_at := strpos(src,'    v_explicit_load := coalesce(r.fatigue_load, 0);');
  end_at := strpos(substring(src from start_at),'    -- Universal/authoritative race finalization');
  if start_at<=0 or end_at<=0 then raise exception 'fatigue segment missing'; end if;
  segment := substring(src from start_at for end_at-1);
  segment := replace(replace(replace(replace(segment,'r.fatigue_load','p_load'),'r.participated','p_participated'),'r.activity_source','p_source'),'r.activity_type','p_type');
  execute format($definition$
    create or replace function public.trn_test_fatigue(p_source text,p_type text,p_participated boolean,p_load integer)
    returns integer language plpgsql as $body$
    declare v_explicit_load integer; v_implicit_legacy_load integer; v_total_load integer;
    begin
      %s
      return v_total_load;
    end;
    $body$;
  $definition$,segment);
end $$;
select public.trn_test_install_fatigue();
create table public.trn_fatigue_before as
select src,kind,participated,load,public.trn_test_fatigue(src,kind,participated,load) actual
from unnest(array['regular_training','race','training_camp',null]::text[]) src
cross join unnest(array['recovery','training','race','training_camp',null]::text[]) kind
cross join unnest(array[true,false,null]::boolean[]) participated
cross join unnest(array[0,6,14,null]::integer[]) load;
do $$ begin
  if public.trn_test_fatigue('regular_training','recovery',true,0) <> 12 then raise exception 'downstream recovery baseline not reproduced'; end if;
end $$;
\ir ../../supabase/patches/trn-001-002.sql
select public.trn_test_install_fatigue();
do $$
declare r record; actual int;
begin
  for r in select * from public.trn_fatigue_before loop
    actual:=public.trn_test_fatigue(r.src,r.kind,r.participated,r.load);
    if r.src='regular_training' and r.kind='recovery' and r.participated and coalesce(r.load,0)=0 then
      if actual<>0 then raise exception 'recovery legacy charge still present'; end if;
    elsif actual is distinct from r.actual then
      raise exception 'unrelated fatigue behavior changed: %',r;
    end if;
  end loop;
end $$;
\echo PASS: 240 downstream fatigue-load cases, explicit recovery exempt and legacy race/camp behavior unchanged.

select public.trn_test_install_decisions();

do $$
declare
  r record;
  actual jsonb;
  f text;
  target numeric;
  total numeric;
  others numeric;
begin
  for r in select * from public.trn_before loop
    actual := case when r.mode='manual' then public.trn_test_manual(r.focus,r.intensity,r.health) else public.trn_test_coach(r.focus,r.intensity,r.health) end;
    if r.intensity='recovery' and r.focus <> 'day_off' then
      if actual <> '{"focus":"recovery","intensity":"normal","activity":"recovery","eligible":false,"load":0,"bonus":2,"gain":0}'::jsonb then
        raise exception 'Recovery failed: % %',r,actual;
      end if;
    elsif actual <> r.outcome then
      raise exception 'Existing training changed: % %',r,actual;
    end if;
  end loop;

  foreach f in array array['general','sprint','climbing','flat','time_trial','endurance','resistance','race_iq','teamwork'] loop
    truncate public.trn_test_progress;
    perform public.apply_focus_progress('00000000-0000-0000-0000-000000000001',f,1);
    if (select count(*) from public.trn_test_progress) <> 9 then raise exception 'expected nine attributes for %',f; end if;
    select sum(delta) into total from public.trn_test_progress;
    if f in ('endurance','resistance','race_iq','teamwork') then
      select delta into target from public.trn_test_progress where attribute_code=f;
      select max(delta) into others from public.trn_test_progress where attribute_code<>f;
      if target <> 0.40 or target <= others or total <> 1 then raise exception 'Specialist allocation failed %',f; end if;
    else
      if exists (select attribute_code,delta from public.trn_test_progress except select attribute_code,delta from public.trn_before_focus where focus=f) then
        raise exception 'Original distribution changed %',f;
      end if;
    end if;
  end loop;
  truncate public.trn_test_progress;
  perform public.apply_focus_progress('00000000-0000-0000-0000-000000000001','endurance',0);
  perform public.apply_focus_progress('00000000-0000-0000-0000-000000000001','endurance',-1);
  perform public.apply_focus_progress('00000000-0000-0000-0000-000000000001','endurance',null);
  if exists(select 1 from public.trn_test_progress) then raise exception 'nonpositive progress applied'; end if;
end $$;
\echo PASS: 176 manual/coach activity cases; 9 focus distributions; null/zero/negative progress unchanged.

\ir ../../supabase/patches/trn-001-002-rollback.sql
DO $$ begin
  if md5(replace(pg_get_functiondef('public.apply_focus_progress(uuid,text,numeric)'::regprocedure),chr(13),'')) <> 'a7e5b745b48656ed7491e3ebdd8a3565' then raise exception 'rollback fingerprint mismatch'; end if;
  if md5(replace(pg_get_functiondef('public.process_daily_coach_regular_training_v1(date)'::regprocedure),chr(13),'')) <> 'cf1b948e0f983eae69c03acc85f0942b' then raise exception 'rollback fingerprint mismatch'; end if;
  if md5(replace(pg_get_functiondef('public.process_daily_regular_training_base_head_coach_v1()'::regprocedure),chr(13),'')) <> '19dadea590659b3c04dd02b1aa129d15' then raise exception 'rollback fingerprint mismatch'; end if;
  if md5(replace(pg_get_functiondef('public.process_daily_fatigue()'::regprocedure),chr(13),'')) <> '7bed556c59758ce1af2f1a90c4077e51' then raise exception 'rollback fingerprint mismatch'; end if;
end $$;
\echo PASS: guarded rollback restores all four original production fingerprints.
\ir ../../supabase/patches/trn-001-002.sql
\echo PASS: reviewed patch reapplies after rollback.
