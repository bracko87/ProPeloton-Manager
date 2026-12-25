\set ON_ERROR_STOP on
do $$ begin if current_database() <> 'ppm_weekly_training_test' or inet_server_port() is distinct from 55432 then raise exception 'Isolated database required'; end if; end $$;
begin;
create temporary table bench_definition as select pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) as src;
do $$ declare s text; begin
 select src into s from bench_definition;
 if strpos(s,'training_only_progress_v1')=0 then raise exception 'Patched function required'; end if;
 s:=replace(s,'FUNCTION public.process_weekly_rider_development_for_window(','FUNCTION public.bench_weekly_original(');
 s:=replace(s,'      v_training_before := private.training_bank_snapshot_v1(r.id);','');
 s:=replace(s,'      v_training_total := private.training_bank_accumulate_v1(v_training_total,v_training_before,private.training_bank_snapshot_v1(r.id));','');
 s:=replace(s,'''training_only_progress_v1'', private.training_report_rank_v1(v_training_total),','');
 execute s;
end $$;
-- Isolated optimization candidate: replace JSON snapshots with fixed numeric arrays.

create or replace function private.training_bank_array_v2(p_rider uuid)
returns numeric[] language sql stable set search_path = '' as $arr$
 select array[coalesce(sum(progress_points) filter(where attribute_code='sprint'),0),coalesce(sum(progress_points) filter(where attribute_code='climbing'),0),coalesce(sum(progress_points) filter(where attribute_code='time_trial'),0),coalesce(sum(progress_points) filter(where attribute_code='endurance'),0),coalesce(sum(progress_points) filter(where attribute_code='flat'),0),coalesce(sum(progress_points) filter(where attribute_code='recovery'),0),coalesce(sum(progress_points) filter(where attribute_code='resistance'),0),coalesce(sum(progress_points) filter(where attribute_code='race_iq'),0),coalesce(sum(progress_points) filter(where attribute_code='teamwork'),0)] from public.rider_attribute_progress_bank where rider_id=p_rider
$arr$;
revoke all on function private.training_bank_array_v2(uuid) from public,anon,authenticated;
create or replace function private.training_rank_array_v2(p numeric[]) returns jsonb language sql immutable set search_path='' as $rank$
 select coalesce(jsonb_agg(k order by points desc,k),'[]'::jsonb) from (select k,points from unnest(array['sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork'],p) as u(k,points) where points>0 order by points desc,k limit 4) s
$rank$;
revoke all on function private.training_rank_array_v2(numeric[]) from public,anon,authenticated;
do $patch$
declare s text; n text; replacement text;
begin
 select pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) into s;
 if strpos(s,'training_rank_array_v2')>0 then return; end if;
 if strpos(s,'training_only_progress_v1')=0 then raise exception 'Install tested v1 candidate first'; end if;
 s:=replace(s,'v_training_before jsonb; v_training_total jsonb;','v_training_before numeric[]; v_training_after numeric[]; v_training_total numeric[]; v_training_i integer;');
 s:=replace(s,'v_training_total := ''{}''::jsonb;','v_training_total := array_fill(0::numeric,array[9]);');
 s:=replace(s,'private.training_bank_snapshot_v1(r.id)','private.training_bank_array_v2(r.id)');
 n:='v_training_total := private.training_bank_accumulate_v1(v_training_total,v_training_before,private.training_bank_array_v2(r.id));';
 if (length(s)-length(replace(s,n,'')))/length(n)<>2 then raise exception 'Unexpected capture anchors'; end if;
 replacement:='v_training_after := private.training_bank_array_v2(r.id);
      for v_training_i in 1..9 loop
        v_training_total[v_training_i] := v_training_total[v_training_i]+greatest(0,v_training_after[v_training_i]-v_training_before[v_training_i]);
      end loop;';
 s:=replace(s,n,replacement);
 s:=replace(s,'private.training_report_rank_v1(v_training_total)','private.training_rank_array_v2(v_training_total)');
 execute s;
end
$patch$;

create index on public.rider_daily_activity(rider_id,activity_date);
insert into public.riders(id) select md5(i::text)::uuid from generate_series(1,1000) i;
insert into public.rider_daily_activity select r.id,date '2000-01-31'+d,'regular_training','training',jsonb_build_object('focus_code',case when d%2=0 then 'sprint' else 'endurance' end),'normal' from public.riders r cross join generate_series(0,4) d;
insert into public.rider_daily_activity select id,date '2000-02-05','camp','training_camp','{"focus_code":"flat"}',null from public.riders;
insert into public.rider_daily_activity select id,date '2000-02-06','race','race','{}',null from public.riders;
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
 if i%2=0 and exists(select 1 from public.rider_weekly_skill_changes where attribute_code='__summary__' and source_summary->'training_only_progress_v1' is distinct from '["flat","sprint","endurance"]'::jsonb) then raise exception 'Optimized report mismatch'; end if;
 if (j->>'processed_riders')::int is distinct from 1000 then raise exception 'Unexpected rider count: %',j; end if;
 if i%2=1 then a:=a+elapsed; else b:=b+elapsed; end if;
 raise notice 'Run %: % ms',i,round(elapsed,2);
 end loop;
 raise notice 'Baseline mean: % ms; report mean: % ms; overhead: % percent',round(a/3,2),round(b/3,2),round(100*(b-a)/nullif(a,0),2);
end $$;
rollback;
