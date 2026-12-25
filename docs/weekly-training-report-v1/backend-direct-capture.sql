-- Review only. Derive private variants from installed functions; no public writer changes.
begin;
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
 s:=replace(s,n,chr(10)||'return v_delta;'||chr(10)||'end;'||chr(10));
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
commit;
