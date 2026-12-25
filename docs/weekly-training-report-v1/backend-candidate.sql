-- Local review candidate only. Do not apply to production.
begin;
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
commit;
-- Only ranked skill codes are persisted; exact fractions are transient.
