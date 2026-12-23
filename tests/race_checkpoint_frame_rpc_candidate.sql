-- Candidate SQL, not yet a deployment migration.
create or replace function public.universal_race_stage_save_frame_batch_v1(
 p_stage_id uuid,p_simulation_run_id uuid,p_lease_token uuid,p_substage text,p_cursor integer,p_frames jsonb
) returns jsonb language plpgsql security definer set search_path=public,pg_temp set statement_timeout='60s' as $$
declare c jsonb; frames jsonb; patched jsonb; n integer; total integer; next_cursor integer; next_substage text;
begin
 select coalesce(nullif(checkpoint_text,'')::jsonb,checkpoint_json) into c
 from public.race_stage_safe_calculation_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token
 and status='running' and step=8 and lease_expires_at>clock_timestamp() for update;
 if not found then return jsonb_build_object('status','stale_lease'); end if;
 if p_substage is null or p_substage not in ('riders','teams') or p_cursor is null or p_cursor<0
 or c->>'step8Substage' is distinct from p_substage
 or coalesce((c->>'step8FrameCursor')::integer,0) is distinct from p_cursor then
 return jsonb_build_object('status','stale_cursor'); end if;
 frames:=c#>'{replayTimeline,checkpoints}';
 if jsonb_typeof(frames) is distinct from 'array' or jsonb_typeof(p_frames) is distinct from 'array' then raise exception 'Invalid frames'; end if;
 n:=jsonb_array_length(p_frames); total:=jsonb_array_length(frames);
 if n<1 or n>16 or p_cursor>total or n>total-p_cursor then raise exception 'Invalid frame range'; end if;
 select jsonb_agg(case when ord-1>=p_cursor and ord-1<p_cursor+n then p_frames->(ord::integer-1-p_cursor) else frame end order by ord)
 into patched from jsonb_array_elements(frames) with ordinality x(frame,ord);
 next_cursor:=p_cursor+n; next_substage:=p_substage;
 if next_cursor=total then next_cursor:=0; next_substage:=case when p_substage='riders' then 'teams' else 'finalize' end; end if;
 c:=jsonb_set(c,'{replayTimeline,checkpoints}',patched,false)||jsonb_build_object('step8Substage',next_substage,'step8FrameCursor',next_cursor);
 return public.universal_race_stage_save_safe_step_v2(p_stage_id,p_simulation_run_id,p_lease_token,8,c::text,'safe_mode_step_8_complete');
end $$;
revoke all on function public.universal_race_stage_save_frame_batch_v1(uuid,uuid,uuid,text,integer,jsonb) from public,anon,authenticated;
grant execute on function public.universal_race_stage_save_frame_batch_v1(uuid,uuid,uuid,text,integer,jsonb) to service_role;
