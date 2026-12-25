-- Review only; apply after direct capture candidate.
begin;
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
commit;
