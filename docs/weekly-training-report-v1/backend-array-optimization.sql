-- Isolated optimization candidate: replace JSON snapshots with fixed numeric arrays.
begin;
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
commit;
