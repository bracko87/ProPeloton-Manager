\set ON_ERROR_STOP on
do $$ begin if current_database() <> 'ppm_weekly_training_test' or inet_server_port() is distinct from 55432 then raise exception 'Isolated database required'; end if; end $$;
begin;
alter table public.riders add column potential numeric;
alter table public.rider_attribute_progress_bank add column updated_at timestamptz, add column created_at timestamptz;
create function public.rider_potential_headroom_multiplier_v1(p_rider_id uuid) returns numeric language sql stable as $$ select case when potential is null then 1 when coalesce(overall,0)<=least(96,greatest(60,round(50+potential*.5)))-15 then 1 when overall<=least(96,greatest(60,round(50+potential*.5)))-10 then .9 when overall<=least(96,greatest(60,round(50+potential*.5)))-6 then .75 when overall<=least(96,greatest(60,round(50+potential*.5)))-3 then .55 when overall<=least(96,greatest(60,round(50+potential*.5))) then .35 when overall<=least(96,greatest(60,round(50+potential*.5)))+3 then .18 when overall<=least(96,greatest(60,round(50+potential*.5)))+6 then .08 else .03 end from public.riders where id=p_rider_id $$;
create function public.add_rider_attribute_progress_delta(p_rider_id uuid,p_attribute_code text,p_delta numeric) returns void language plpgsql security definer set search_path to 'public' as $writer$
declare v_delta numeric;
begin
 if p_delta is null or p_delta=0 then return; end if;
 if p_attribute_code not in ('sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork') then raise exception 'Unsupported attribute code'; end if;
 v_delta:=case when p_delta>0 then p_delta*public.rider_potential_headroom_multiplier_v1(p_rider_id) else p_delta end;
 if v_delta=0 then return; end if;
 insert into public.rider_attribute_progress_bank(rider_id,attribute_code,progress_points,updated_at,created_at) values(p_rider_id,p_attribute_code,v_delta,now(),now()) on conflict(rider_id,attribute_code) do update set progress_points=public.rider_attribute_progress_bank.progress_points + excluded.progress_points,updated_at=now();
end;
$writer$;
drop function public.apply_focus_progress(uuid,text,numeric);
create function public.apply_focus_progress(p_rider_id uuid,p_focus_code text,p_total_value numeric) returns void language plpgsql security definer set search_path to 'public' as $focus$
begin
 if p_total_value is null or p_total_value<=0 then return; end if;
 case coalesce(p_focus_code,'general')
when 'sprint' then
perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint', p_total_value * 0.4);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', p_total_value * 0.03);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', p_total_value * 0.06);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance', p_total_value * 0.1);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat', p_total_value * 0.15);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery', p_total_value * 0.08);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', p_total_value * 0.08);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq', p_total_value * 0.05);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork', p_total_value * 0.05);
when 'climbing' then
perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint', p_total_value * 0.03);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', p_total_value * 0.4);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', p_total_value * 0.06);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance', p_total_value * 0.16);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat', p_total_value * 0.05);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery', p_total_value * 0.1);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', p_total_value * 0.1);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq', p_total_value * 0.05);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork', p_total_value * 0.05);
when 'flat' then
perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint', p_total_value * 0.18);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', p_total_value * 0.04);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', p_total_value * 0.08);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance', p_total_value * 0.14);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat', p_total_value * 0.28);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery', p_total_value * 0.08);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', p_total_value * 0.1);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq', p_total_value * 0.05);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork', p_total_value * 0.05);
when 'time_trial' then
perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint', p_total_value * 0.06);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', p_total_value * 0.04);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', p_total_value * 0.34);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance', p_total_value * 0.18);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat', p_total_value * 0.08);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery', p_total_value * 0.08);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', p_total_value * 0.12);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq', p_total_value * 0.06);
perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork', p_total_value * 0.04);
else
perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint', p_total_value * (1.0 / 9.0));
perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', p_total_value * (1.0 / 9.0));
perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', p_total_value * (1.0 / 9.0));
perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance', p_total_value * (1.0 / 9.0));
perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat', p_total_value * (1.0 / 9.0));
perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery', p_total_value * (1.0 / 9.0));
perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', p_total_value * (1.0 / 9.0));
perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq', p_total_value * (1.0 / 9.0));
perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork', p_total_value * (1.0 / 9.0));
end case;
end;
$focus$;
-- Review only. Derive private variants from installed functions; no public writer changes.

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

insert into public.riders(id,overall,potential) values('00000000-0000-0000-0000-000000000001',80,65);
do $test$
declare f text; a jsonb; b jsonb; d numeric[];
begin
 foreach f in array array['sprint','climbing','flat','time_trial','general','endurance','recovery','resistance','race_iq','teamwork'] loop
 truncate public.rider_attribute_progress_bank;
 perform public.apply_focus_progress('00000000-0000-0000-0000-000000000001',f,.123);
 select jsonb_object_agg(attribute_code,progress_points) into a from public.rider_attribute_progress_bank;
 truncate public.rider_attribute_progress_bank;
 d:=private.training_apply_focus_v3('00000000-0000-0000-0000-000000000001',f,.123);
 select jsonb_object_agg(attribute_code,progress_points) into b from public.rider_attribute_progress_bank;
 if a is distinct from b then raise exception 'Bank mismatch %',f; end if;
 if exists(select 1 from unnest(array['sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork'],d) u(k,v) where (b->>k)::numeric is distinct from v) then raise exception 'Capture mismatch %',f; end if;
 end loop;
 raise notice 'PASS: all ten focus codes, scaled bank values and captured values match';
end
$test$;
rollback;
