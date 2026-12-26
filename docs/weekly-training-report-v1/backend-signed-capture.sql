-- Signed training-only extension; requires tested V4 installer.
begin;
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
commit;
