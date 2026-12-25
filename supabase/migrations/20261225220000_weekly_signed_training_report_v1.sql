-- Weekly signed training report; atomic installation, no historical replay.
BEGIN;
-- Weekly training report V4; atomic installation, no historical replay.

-- Forward safety only. Historical recovery is deliberately separate.
-- Preserve the existing development formula and current completion records.
do $migration$
declare
  src text;
  needle text := '  if exists (';
  replacement text;
begin
  select pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) into src;
  if src is null or strpos(src, needle)=0 then
    raise exception 'Unexpected weekly development baseline';
  end if;
  if strpos(src,'weekly_development_guard_v1')>0 then return; end if;
  replacement := '  -- weekly_development_guard_v1
  perform pg_advisory_xact_lock(hashtextextended(''weekly_rider_development'',0));
  if coalesce(p_force,false) then
    raise exception ''Unsafe forced weekly replay disabled; use audited recovery'';
  end if;
  if p_week_end >= public.get_current_game_date_date() then
    raise exception ''Cannot settle an incomplete development week'';
  end if;

  if exists (';
  if (length(src)-length(replace(src,needle,'')))/length(needle) <> 1 then
    raise exception 'Ambiguous weekly development baseline';
  end if;
  execute replace(src,needle,replacement);
end
$migration$;


-- No historical replay at installation. Archive stale markers only when
-- the ordinary weekly processor requests that exact completed window.
create table if not exists private.weekly_development_obsolete_log_v1 (
  timeline_id uuid not null,
  week_start_date date not null,
  week_end_date date not null,
  processed_at timestamptz not null,
  archived_at timestamptz not null default now(),
  primary key(timeline_id,week_start_date,week_end_date,processed_at)
);
revoke all on private.weekly_development_obsolete_log_v1 from public,anon,authenticated;

do $migration$
declare
  src text;
  needle text := '  if exists (';
  replacement text;
begin
  select pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) into src;
  if strpos(src,'weekly_development_timeline_guard_v1')>0 then return; end if;
  if src is null or strpos(src,'weekly_development_guard_v1')=0
     or (length(src)-length(replace(src,needle,'')))/length(needle)<>1 then
    raise exception 'Unexpected weekly development guard baseline';
  end if;
  replacement := '  -- weekly_development_timeline_guard_v1
  if exists (
    select 1 from public.season_transition_timeline_history_v1 t
    join public.weekly_rider_development_log l on l.processed_at<t.opened_at
    where t.closed_at is null and l.week_start_date=p_week_start
      and l.week_end_date=p_week_end
  ) then
    if (select count(*) from public.season_transition_timeline_history_v1 where closed_at is null)<>1
       or exists(select 1 from public.rider_weekly_skill_changes
                 where week_start_date=p_week_start and week_end_date=p_week_end) then
      raise exception ''Ambiguous obsolete weekly development marker; manual review required'';
    end if;
    insert into private.weekly_development_obsolete_log_v1
      (timeline_id,week_start_date,week_end_date,processed_at)
    select t.timeline_id,l.week_start_date,l.week_end_date,l.processed_at
    from public.weekly_rider_development_log l
    cross join public.season_transition_timeline_history_v1 t
    where t.closed_at is null and l.processed_at<t.opened_at
      and l.week_start_date=p_week_start and l.week_end_date=p_week_end
    on conflict do nothing;
    delete from public.weekly_rider_development_log l
    using public.season_transition_timeline_history_v1 t
    where t.closed_at is null and l.processed_at<t.opened_at
      and l.week_start_date=p_week_start and l.week_end_date=p_week_end;
  end if;

  if exists (';
  execute replace(src,needle,replacement);
end
$migration$;


-- Keep audited training-only recovery separate from normal weekly processing.
DO $migration$
DECLARE
  v_definition text;
  v_needle text := '-- weekly_development_timeline_guard_v1';
BEGIN
  SELECT pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) INTO v_definition;
  IF strpos(v_definition, '-- weekly_historical_replay_safety_v1') > 0 THEN RETURN; END IF;
  IF (length(v_definition)-length(replace(v_definition,v_needle,'')))/length(v_needle) <> 1 THEN
    RAISE EXCEPTION 'Unexpected weekly development function definition';
  END IF;
  EXECUTE replace(v_definition,v_needle,$patch$-- weekly_historical_replay_safety_v1
  if p_week_start in (date '2000-01-03',date '2000-01-10',date '2000-01-17')
     and exists (
       select 1 from public.season_transition_timeline_history_v1 t
       join public.weekly_rider_development_log l on l.processed_at < t.opened_at
       where t.closed_at is null
         and t.timeline_id = '6080c5c5-0ba2-4767-a5bd-3f0de7866135'::uuid
         and l.week_start_date = p_week_start and l.week_end_date = p_week_end
     ) then
    raise exception 'Historical training-only recovery required';
  end if;
  -- weekly_development_timeline_guard_v1$patch$);
END;
$migration$;


-- Consolidated reviewed component.

create or replace function private.training_bank_snapshot_v1(p_rider uuid)
returns jsonb language sql stable set search_path = '' as $$
 select coalesce(jsonb_object_agg(attribute_code,progress_points),'{}'::jsonb)
 from public.rider_attribute_progress_bank where rider_id=p_rider
$$;
revoke all on function private.training_bank_snapshot_v1(uuid) from public,anon,authenticated;

create or replace function private.training_bank_accumulate_v1(p_total jsonb,p_before jsonb,p_after jsonb)
returns jsonb language sql immutable set search_path = '' as $$
 select coalesce(jsonb_object_agg(k,coalesce((p_total->>k)::numeric,0)+greatest(0,coalesce((p_after->>k)::numeric,0)-coalesce((p_before->>k)::numeric,0))),'{}'::jsonb)
 from (select distinct k from jsonb_object_keys(p_total || p_before || p_after) as keys(k)) s
$$;
revoke all on function private.training_bank_accumulate_v1(jsonb,jsonb,jsonb) from public,anon,authenticated;

create or replace function private.training_report_rank_v1(p_total jsonb)
returns jsonb language sql immutable set search_path = '' as $rank$
 select coalesce(jsonb_agg(k order by points desc,k),'[]'::jsonb)
 from (select key as k,(value #>> '{}')::numeric as points from jsonb_each(p_total)
 where key in ('sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork')
 and jsonb_typeof(value)='number' and (value #>> '{}')::numeric>0 order by points desc,k limit 4) ranked
$rank$;
revoke all on function private.training_report_rank_v1(jsonb) from public,anon,authenticated;

do $patch$
declare
 src text;
 needle text;
 replacement text;
 i integer;
 needles text[] := array[
 '  v_age_years integer;',
 '    v_meaningful_days := 0;',
 '      perform public.apply_focus_progress(r.id, rt.focus_code, rt.total_value);',
 '      perform public.apply_focus_progress(r.id, cp.focus_code, cp.total_value);',
 '''regular_training_days'', v_regular_days,'
 ];
 replacements text[] := array[
 '  v_training_before jsonb; v_training_total jsonb;
  v_age_years integer;',
 '    v_training_total := ''{}''::jsonb;
    v_meaningful_days := 0;',
 '      v_training_before := private.training_bank_snapshot_v1(r.id);
      perform public.apply_focus_progress(r.id, rt.focus_code, rt.total_value);
      v_training_total := private.training_bank_accumulate_v1(v_training_total,v_training_before,private.training_bank_snapshot_v1(r.id));',
 '      v_training_before := private.training_bank_snapshot_v1(r.id);
      perform public.apply_focus_progress(r.id, cp.focus_code, cp.total_value);
      v_training_total := private.training_bank_accumulate_v1(v_training_total,v_training_before,private.training_bank_snapshot_v1(r.id));',
 '''training_only_progress_v1'', private.training_report_rank_v1(v_training_total),
        ''regular_training_days'', v_regular_days,'
 ];
begin
 select replace(pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure),chr(13),'') into src;
 if strpos(src,'training_only_progress_v1')>0 then return; end if;
 if strpos(src,'weekly_development_guard_v1')=0 or strpos(src,'weekly_development_timeline_guard_v1')=0 or strpos(src,'weekly_historical_replay_safety_v1')=0 then
   raise exception 'Missing weekly safety guards; reconcile baseline first';
 end if;
 for i in 1..array_length(needles,1) loop
   needle:=needles[i]; replacement:=replacements[i];
   if (length(src)-length(replace(src,needle,'')))/length(needle)<>1 then
     raise exception 'Unexpected weekly function patch anchor %',i;
   end if;
   src:=replace(src,needle,replacement);
 end loop;
 execute src;
end
$patch$;

-- Only ranked skill codes are persisted; exact fractions are transient.


-- Consolidated reviewed component.

do $build$
declare s text; n text; matches int;
begin
 select replace(pg_get_functiondef('public.add_rider_attribute_progress_delta(uuid,text,numeric)'::regprocedure),chr(13),'') into s;
 if strpos(s,'v_delta numeric;')=0 or strpos(s,'+ excluded.progress_points')=0 then raise exception 'Unexpected writer'; end if;
 s:=replace(s,'FUNCTION public.add_rider_attribute_progress_delta(','FUNCTION private.training_apply_delta_v3(');
 s:=replace(s,'RETURNS void','RETURNS numeric');
 s:=replace(s,'return;','return 0;');
 n:=chr(10)||'end;'||chr(10);
 if (length(s)-length(replace(s,n,'')))/length(n)<>1 then raise exception 'Unexpected writer end'; end if;
 s:=replace(s,n,chr(10)||'return v_delta::numeric(10,3);'||chr(10)||'end;'||chr(10));
 execute s;
 select replace(pg_get_functiondef('public.apply_focus_progress(uuid,text,numeric)'::regprocedure),chr(13),'') into s;
 s:=replace(s,'FUNCTION public.apply_focus_progress(','FUNCTION private.training_apply_focus_v3(');
 s:=replace(s,'RETURNS void','RETURNS numeric[]');
 n:='begin';
 if (length(s)-length(replace(s,n,'')))/length(n)<>1 then raise exception 'Unexpected focus begin'; end if;
 s:=replace(s,n,'declare v_result numeric[] := array_fill(0::numeric,array[9]);'||chr(10)||'begin');
 s:=replace(s,'return;','return v_result;');
 -- Capture each actual writer result in the corresponding skill slot.
 for i in 1..9 loop
  n:=(array['sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork'])[i];
  s:=replace(s,'perform public.add_rider_attribute_progress_delta(p_rider_id, '||quote_literal(n)||',','v_result['||i||'] := private.training_apply_delta_v3(p_rider_id, '||quote_literal(n)||',');
 end loop;
 if strpos(s,'perform public.add_rider_attribute_progress_delta')>0 then raise exception 'Uncaptured writer call'; end if;
 select count(*) into matches from regexp_matches(s,'v_result\[[1-9]\] := private.training_apply_delta_v3','g');
 if matches<>45 then raise exception 'Unexpected allocation count %',matches; end if;
 s:=replace(s,'end case;'||chr(10)||'end;','end case;'||chr(10)||'return v_result;'||chr(10)||'end;');
 if strpos(s,'return v_result;'||chr(10)||'end;')=0 then raise exception 'Unexpected focus end'; end if;
 execute s;
end
$build$;
revoke all on function private.training_apply_delta_v3(uuid,text,numeric) from public,anon,authenticated;
revoke all on function private.training_apply_focus_v3(uuid,text,numeric) from public,anon,authenticated;
-- Requires the guarded v1 report candidate, not the experimental array patch.
do $patch$
declare s text; n text; replacement text;
begin
 select pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) into s;
 if strpos(s,'private.training_apply_focus_v3')>0 then return; end if;
 if strpos(s,'weekly_development_guard_v1')=0 or strpos(s,'weekly_development_timeline_guard_v1')=0 or strpos(s,'weekly_historical_replay_safety_v1')=0 then raise exception 'Missing guards'; end if;
 s:=replace(s,'v_training_before jsonb; v_training_total jsonb;','v_training_delta numeric[]; v_training_total jsonb; v_training_i integer;');
 for i in 1..2 loop
  n:=case when i=1 then 'rt' else 'cp' end;
  replacement:='v_training_delta := private.training_apply_focus_v3(r.id, '||n||'.focus_code, '||n||'.total_value);';
  s:=replace(s,'perform public.apply_focus_progress(r.id, '||n||'.focus_code, '||n||'.total_value);',replacement);
 end loop;
 s:=replace(s,'v_training_before := private.training_bank_snapshot_v1(r.id);','');
 n:='v_training_total := private.training_bank_accumulate_v1(v_training_total,v_training_before,private.training_bank_snapshot_v1(r.id));';
 if (length(s)-length(replace(s,n,'')))/length(n)<>2 then raise exception 'Unexpected snapshot anchors'; end if;
 s:=replace(s,n,$capture$for v_training_i in 1..9 loop
        declare k text := (array['sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork'])[v_training_i];
        begin
          v_training_total := jsonb_set(v_training_total,array[k],to_jsonb(coalesce((v_training_total->>k)::numeric,0)+greatest(0,v_training_delta[v_training_i])));
        end;
      end loop;$capture$);
 execute s;
end
$patch$;


-- Consolidated reviewed component.

create or replace function private.training_rank_array_v2(p numeric[]) returns jsonb language sql immutable set search_path='' as $rank$
 select coalesce(jsonb_agg(k order by points desc,k),'[]'::jsonb) from (select k,points from unnest(array['sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork'],p) as u(k,points) where points>0 order by points desc,k limit 4) s
$rank$;
revoke all on function private.training_rank_array_v2(numeric[]) from public,anon,authenticated;
do $array$
declare s text; n text;
begin
 select pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) into s;
 if strpos(s,'private.training_apply_focus_v3')=0 then raise exception 'Direct capture required'; end if;
 s:=replace(s,'v_training_delta numeric[]; v_training_total jsonb;','v_training_delta numeric[]; v_training_total numeric[];');
 s:=replace(s,'v_training_total := ''{}''::jsonb;','v_training_total := array_fill(0::numeric,array[9]);');
 n:=$old$declare k text := (array['sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork'])[v_training_i];
        begin
          v_training_total := jsonb_set(v_training_total,array[k],to_jsonb(coalesce((v_training_total->>k)::numeric,0)+greatest(0,v_training_delta[v_training_i])));
        end;$old$;
 if (length(s)-length(replace(s,n,'')))/length(n)<>2 then raise exception 'Unexpected accumulator anchors'; end if;
 s:=replace(s,n,'v_training_total[v_training_i] := v_training_total[v_training_i]+greatest(0,v_training_delta[v_training_i]);');
 s:=replace(s,'private.training_report_rank_v1(v_training_total)','private.training_rank_array_v2(v_training_total)');
 execute s;
end
$array$;


-- Consolidated reviewed component.

create or replace function public.get_rider_weekly_training_report_v1(p_club_id uuid,p_rider_id uuid)
returns jsonb language plpgsql stable security definer set search_path=pg_catalog,public as $$
declare
 w record;
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid() and c.deleted_at is null)
 or not exists(select 1 from public.club_riders cr where cr.club_id=p_club_id and cr.rider_id=p_rider_id) then
   raise exception 'Access denied' using errcode='42501';
 end if;
 select s.week_start_date,s.week_end_date,s.source_summary into w
 from public.rider_weekly_skill_changes s
 where s.rider_id=p_rider_id and s.attribute_code='__summary__'
 and s.week_start_date=date_trunc('week',public.get_current_game_date_date()::timestamp)::date-7
 and s.week_end_date=date_trunc('week',public.get_current_game_date_date()::timestamp)::date-1
 and s.source_summary ? 'training_only_progress_v1'
 order by s.processed_at desc limit 1;
 if not found then return null; end if;
 return jsonb_build_object(
 'week_start',w.week_start_date,'week_end',w.week_end_date,
 'regular_training_days',(select count(distinct a.activity_date) from public.rider_daily_activity a where a.rider_id=p_rider_id and a.activity_date between w.week_start_date and w.week_end_date and a.source='regular_training' and a.activity_type='training' and coalesce((a.metadata->>'development_eligible')::boolean,true)),
 'camp_days',(select count(distinct a.activity_date) from public.rider_daily_activity a where a.rider_id=p_rider_id and a.activity_date between w.week_start_date and w.week_end_date and a.activity_type='training_camp' and coalesce((a.metadata->>'development_eligible')::boolean,true) and not coalesce((a.metadata->>'missed_day')::boolean,false)),
 'skills',case when jsonb_typeof(w.source_summary->'training_only_progress_v1')='array' then w.source_summary->'training_only_progress_v1' else '[]'::jsonb end);
end $$;
revoke all on function public.get_rider_weekly_training_report_v1(uuid,uuid) from public,anon;
grant execute on function public.get_rider_weekly_training_report_v1(uuid,uuid) to authenticated;

-- Stored report contains skill codes only; no raw fractional progress.



-- Signed training-only extension; requires tested V4 installer.

do $build$
declare s text; n text; matches int;
begin
 select replace(pg_get_functiondef('public.apply_regular_training_off_focus_decay(uuid,text,integer)'::regprocedure),chr(13),'') into s;
 s:=replace(s,'FUNCTION public.apply_regular_training_off_focus_decay(','FUNCTION private.training_apply_decay_v5(');
 s:=replace(s,'RETURNS void','RETURNS numeric[]');
 n:='declare'||chr(10);
 if (length(s)-length(replace(s,n,'')))/length(n)<>1 then raise exception 'Unexpected decay declaration'; end if;
 s:=replace(s,n,n||'  v_result numeric[] := array_fill(0::numeric,array[9]);'||chr(10));
 s:=replace(s,'return;','return v_result;');
 for i in 1..9 loop
  n:=(array['sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork'])[i];
  s:=replace(s,'perform public.add_rider_attribute_progress_delta(p_rider_id, '||quote_literal(n)||',','v_result['||i||'] := private.training_apply_delta_v3(p_rider_id, '||quote_literal(n)||',');
 end loop;
 select count(*) into matches from regexp_matches(s,'v_result\[[1-9]\] := private.training_apply_delta_v3','g');
 if matches<>8 or strpos(s,'perform public.add_rider_attribute_progress_delta')>0 then raise exception 'Unexpected decay allocation count %',matches; end if;
 n:='end case;'||chr(10)||'end;';
 if strpos(s,n)=0 then raise exception 'Unexpected decay end'; end if;
 s:=replace(s,n,'end case;'||chr(10)||'return v_result;'||chr(10)||'end;');
 execute s;
end
$build$;
revoke all on function private.training_apply_decay_v5(uuid,text,integer) from public,anon,authenticated;
create or replace function private.training_signed_array_v5(p numeric[]) returns jsonb language sql immutable set search_path='' as $signed$
 select coalesce(jsonb_agg(jsonb_build_object('skill',k,'change',round(points,3)) order by points desc,k),'[]'::jsonb)
 from unnest(array['sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork'],p) as u(k,points)
 where round(points,3)<>0
$signed$;
revoke all on function private.training_signed_array_v5(numeric[]) from public,anon,authenticated;
do $patch$
declare s text; n text;
begin
 select pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) into s;
 if strpos(s,'private.training_rank_array_v2(v_training_total)')=0 then raise exception 'V4 required'; end if;
 n:='perform public.apply_regular_training_off_focus_decay(r.id, rt.focus_code, rt.days_count);';
 if (length(s)-length(replace(s,n,'')))/length(n)<>1 then raise exception 'Unexpected weekly decay anchor'; end if;
 s:=replace(s,n,$capture$v_training_delta := private.training_apply_decay_v5(r.id, rt.focus_code, rt.days_count);
      for v_training_i in 1..9 loop
        v_training_total[v_training_i] := v_training_total[v_training_i]+v_training_delta[v_training_i];
      end loop;$capture$);
 s:=replace(s,'greatest(0,v_training_delta[v_training_i])','v_training_delta[v_training_i]');
 s:=replace(s,'''training_only_progress_v1'', private.training_rank_array_v2(v_training_total)','''training_signed_progress_v5'', private.training_signed_array_v5(v_training_total)');
 if strpos(s,'private.training_signed_array_v5(v_training_total)')=0 then raise exception 'Unexpected report anchor'; end if;
 execute s;
end
$patch$;


-- Local review candidate; install after backend candidate.

create or replace function public.get_rider_weekly_training_report_v1(p_club_id uuid,p_rider_id uuid)
returns jsonb language plpgsql stable security definer set search_path=pg_catalog,public as $$
declare
 w record;
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid() and c.deleted_at is null)
 or not exists(select 1 from public.club_riders cr where cr.club_id=p_club_id and cr.rider_id=p_rider_id) then
   raise exception 'Access denied' using errcode='42501';
 end if;
 select s.week_start_date,s.week_end_date,s.source_summary into w
 from public.rider_weekly_skill_changes s
 where s.rider_id=p_rider_id and s.attribute_code='__summary__'
 and s.week_start_date=date_trunc('week',public.get_current_game_date_date()::timestamp)::date-7
 and s.week_end_date=date_trunc('week',public.get_current_game_date_date()::timestamp)::date-1
 and s.source_summary ? 'training_signed_progress_v5'
 order by s.processed_at desc limit 1;
 if not found then return null; end if;
 return jsonb_build_object(
 'week_start',w.week_start_date,'week_end',w.week_end_date,
 'regular_training_days',(select count(distinct a.activity_date) from public.rider_daily_activity a where a.rider_id=p_rider_id and a.activity_date between w.week_start_date and w.week_end_date and a.source='regular_training' and a.activity_type='training' and coalesce((a.metadata->>'development_eligible')::boolean,true)),
 'camp_days',(select count(distinct a.activity_date) from public.rider_daily_activity a where a.rider_id=p_rider_id and a.activity_date between w.week_start_date and w.week_end_date and a.activity_type='training_camp' and coalesce((a.metadata->>'development_eligible')::boolean,true) and not coalesce((a.metadata->>'missed_day')::boolean,false)),
 'skills',case when jsonb_typeof(w.source_summary->'training_signed_progress_v5')='array' then w.source_summary->'training_signed_progress_v5' else '[]'::jsonb end);
end $$;
revoke all on function public.get_rider_weekly_training_report_v1(uuid,uuid) from public,anon;
grant execute on function public.get_rider_weekly_training_report_v1(uuid,uuid) to authenticated;

-- Signed training-only values rounded to three decimals.

COMMIT;
