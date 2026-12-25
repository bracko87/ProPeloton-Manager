\set ON_ERROR_STOP on
do $guard$ begin if current_database()<>'ppm_weekly_training_clean' or inet_server_port()<>55432 then raise exception 'Local test only'; end if; end $guard$;
begin;
create or replace function public.get_youth_academy_effects(uuid) returns table(is_developing_team boolean,youth_off_focus_decay_reduction_bps integer) language sql as $y$ select true,2500 $y$;
drop function public.apply_regular_training_off_focus_decay(uuid,text,integer);
create function public.apply_regular_training_off_focus_decay(p_rider_id uuid,p_focus_code text,p_training_days integer) returns void language plpgsql security definer set search_path=public as $decay$
declare
  v_factor numeric;
  v_decay_multiplier numeric := 1.0;
  v_club_id uuid;
  v_effect record;
begin
  if coalesce(p_training_days,0)<=0 then return; end if;
  if p_training_days<=2 then return; end if;
  v_factor := (p_training_days::numeric-2.0)/5.0;
  select cr.club_id into v_club_id from public.club_riders cr join public.clubs c on c.id=cr.club_id and c.deleted_at is null where cr.rider_id=p_rider_id limit 1;
  if v_club_id is not null then
    select * into v_effect from public.get_youth_academy_effects(v_club_id) limit 1;
    if found and coalesce(v_effect.is_developing_team,false) is true then
      v_decay_multiplier := greatest(0,1-coalesce(v_effect.youth_off_focus_decay_reduction_bps,0)::numeric/10000.0);
    end if;
  end if;
  case coalesce(lower(p_focus_code),'general')
    when 'sprint' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', -0.008*v_factor*v_decay_multiplier);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', -0.004*v_factor*v_decay_multiplier);
    when 'climbing' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint', -0.010*v_factor*v_decay_multiplier);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat', -0.005*v_factor*v_decay_multiplier);
    when 'flat' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', -0.007*v_factor*v_decay_multiplier);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', -0.003*v_factor*v_decay_multiplier);
    when 'time_trial' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint', -0.005*v_factor*v_decay_multiplier);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', -0.005*v_factor*v_decay_multiplier);
    else
      return;
  end case;
end;
$decay$;
-- Signed training-only extension; requires tested V4 installer.

do $baseline$
declare s text;
begin
 select pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) into s;
 s:=replace(s,'FUNCTION public.process_weekly_rider_development_for_window(','FUNCTION public.bench_weekly_original(');
 s:=regexp_replace(s,'v_training_delta := private.training_apply_focus_v3\(r.id, (rt|cp)\.focus_code, (rt|cp)\.total_value\);','perform public.apply_focus_progress(r.id, \1.focus_code, \2.total_value);','g');
 s:=regexp_replace(s,'for v_training_i in 1\.\.9 loop\s+v_training_total\[v_training_i\] := v_training_total\[v_training_i\]\+greatest\(0,v_training_delta\[v_training_i\]\);\s+end loop;','','g');
 s:=regexp_replace(s,',\s*''training_only_progress_v1''\s*,\s*private\.training_rank_array_v2\(v_training_total\)','','g');
 s:=regexp_replace(s,'''training_only_progress_v1''\s*,\s*private\.training_rank_array_v2\(v_training_total\)\s*,','','g');
 if strpos(s,'private.training_apply_focus_v3')>0 or strpos(s,'private.training_rank_array_v2')>0 then raise exception 'Baseline cleanup failed: %', substring(s from '.{0,100}private\.training_(apply_focus_v3|rank_array_v2).{0,100}'); end if;
 execute s;
end $baseline$;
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

create index on public.rider_daily_activity(rider_id,activity_date);
insert into public.riders(id,overall,potential) select md5(i::text)::uuid,80,65 from generate_series(1,1000) i;
insert into public.rider_daily_activity select r.id,date '2000-01-31'+d,'regular_training','training',jsonb_build_object('focus_code',case when d%2=0 then 'sprint' else 'endurance' end),'normal' from public.riders r cross join generate_series(0,4) d;
insert into public.rider_daily_activity select id,date '2000-02-05','camp','training_camp','{"focus_code":"flat"}',null from public.riders;
insert into public.rider_daily_activity select id,date '2000-02-06','race','race','{}',null from public.riders;
create temporary table bench_bank(rider_id uuid,attribute_code text,progress_points numeric);
\timing on
do $$
declare i int; t timestamptz; elapsed numeric; a numeric:=0; b numeric:=0; j jsonb;
begin
 for i in 1..6 loop
 truncate public.rider_attribute_progress_bank,public.rider_weekly_skill_changes,public.weekly_rider_development_log;
 t:=clock_timestamp();
 if i%2=1 then j:=public.bench_weekly_original('2000-01-31','2000-02-06',false);
 else j:=public.process_weekly_rider_development_for_window('2000-01-31','2000-02-06',false); end if;
 elapsed:=extract(epoch from clock_timestamp()-t)*1000;
 if i%2=1 then
   truncate bench_bank;
   insert into bench_bank select rider_id,attribute_code,progress_points from public.rider_attribute_progress_bank;
 else
   if exists((select rider_id,attribute_code,progress_points from public.rider_attribute_progress_bank except select * from bench_bank) union all (select * from bench_bank except select rider_id,attribute_code,progress_points from public.rider_attribute_progress_bank)) then raise exception 'Bank mismatch'; end if;
   if (select count(*) from public.rider_weekly_skill_changes where attribute_code='__summary__' and jsonb_typeof(source_summary->'training_signed_progress_v5')='array')<>1000 then raise exception 'Missing reports'; end if;
 end if;
 if (j->>'processed_riders')::int is distinct from 1000 then raise exception 'Unexpected rider count: %',j; end if;
 if i%2=1 then a:=a+elapsed; else b:=b+elapsed; end if;
 raise notice 'Run %: % ms',i,round(elapsed,2);
 end loop;
 raise notice 'Baseline mean: % ms; report mean: % ms; overhead: % percent',round(a/3,2),round(b/3,2),round(100*(b-a)/nullif(a,0),2);
end $$;
rollback;
