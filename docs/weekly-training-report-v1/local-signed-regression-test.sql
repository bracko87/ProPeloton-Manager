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

insert into public.riders(id,overall,potential) values('00000000-0000-0000-0000-000000000001',80,65);
insert into public.clubs values('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003',null);
insert into public.club_riders values('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001');
do $test$
declare rid uuid:='00000000-0000-0000-0000-000000000001'; f text; days int; a jsonb; b jsonb; v numeric[];
begin
 foreach f in array array['sprint','climbing','flat','time_trial','general','endurance'] loop
  foreach days in array array[0,2,3,7] loop
   truncate public.rider_attribute_progress_bank;
   perform public.apply_regular_training_off_focus_decay(rid,f,days);
   select coalesce(jsonb_object_agg(attribute_code,progress_points),'{}') into a from public.rider_attribute_progress_bank;
   truncate public.rider_attribute_progress_bank;
   v:=private.training_apply_decay_v5(rid,f,days);
   select coalesce(jsonb_object_agg(attribute_code,progress_points),'{}') into b from public.rider_attribute_progress_bank;
   if a is distinct from b then raise exception 'Decay mismatch %, %',f,days; end if;
   if exists(select 1 from unnest(array['sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork'],v) u(k,p) where p<>coalesce((a->>k)::numeric,0)) then raise exception 'Capture mismatch'; end if;
  end loop;
 end loop;
 raise notice 'PASS: signed decay equivalence across 24 focus/day cases with youth reduction';
 if private.training_signed_array_v5(array[0.855,-0.176,0,0.0001,0,0,0,0,0]::numeric[]) is distinct from '[{"skill":"sprint","change":0.855},{"skill":"climbing","change":-0.176}]'::jsonb then raise exception 'Signed rounding mismatch'; end if;
 raise notice 'PASS: signed rounding and zero omission';
end $test$;
truncate public.rider_attribute_progress_bank;
insert into public.rider_daily_activity
select '00000000-0000-0000-0000-000000000001'::uuid,d::date,'regular_training','training','{"focus_code":"sprint","development_value_base":0.001}'::jsonb,'normal' from generate_series('2000-01-31'::date,'2000-02-04'::date,'1 day') d;
insert into public.rider_daily_activity values('00000000-0000-0000-0000-000000000001','2000-02-05','race','race','{}',null);
do $test$
declare j jsonb;
begin
 perform public.process_weekly_rider_development_for_window('2000-01-31','2000-02-06',false);
 select source_summary->'training_signed_progress_v5' into j from public.rider_weekly_skill_changes where attribute_code='__summary__';
 if j is null or not exists(select 1 from jsonb_array_elements(j) x where (x->>'change')::numeric<0) or not exists(select 1 from jsonb_array_elements(j) x where (x->>'change')::numeric>0) then raise exception 'Expected signed report: %',j; end if;
 raise notice 'PASS: weekly signed report %',j;
end $test$;
set local role authenticated;
do $api$
declare j jsonb;
begin
 perform set_config('test.uid','00000000-0000-0000-0000-000000000003',true);
 j:=public.get_rider_weekly_training_report_v1('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001');
 if j->'skills' is distinct from '[{"skill":"sprint","change":0.001},{"skill":"time_trial","change":-0.002},{"skill":"climbing","change":-0.004}]'::jsonb or j->>'regular_training_days' is distinct from '5' then raise exception 'Signed API mismatch %',j; end if;
 perform set_config('test.uid','00000000-0000-0000-0000-000000000004',true);
 begin
 perform public.get_rider_weekly_training_report_v1('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001');
 raise exception 'Non-owner accepted';
 exception when insufficient_privilege then null; end;
 raise notice 'PASS: signed owner API and non-owner denial';
end $api$;
reset role;
rollback;
