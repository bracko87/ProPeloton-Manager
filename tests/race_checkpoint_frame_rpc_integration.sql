\set ON_ERROR_STOP on
begin;
do $$ begin
 if current_database() <> 'ppm_race_recovery_test' then raise exception 'Wrong database'; end if;
 if to_regclass('public.race_stage_safe_calculation_v1') is not null then raise exception 'Use empty dedicated fixture database'; end if;
end $$;
do $$ begin
 if not exists(select 1 from pg_roles where rolname='anon') then create role anon; end if;
 if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
 if not exists(select 1 from pg_roles where rolname='service_role') then create role service_role; end if;
end $$;
create table public.race_stage_safe_calculation_v1(stage_id uuid primary key,simulation_run_id uuid,lease_token uuid,status text,step integer,lease_expires_at timestamptz,checkpoint_text text,checkpoint_json jsonb);
create function public.universal_race_stage_save_safe_step_v2(p_stage_id uuid,p_simulation_run_id uuid,p_lease_token uuid,p_next_step integer,p_checkpoint_text text,p_phase text) returns jsonb language plpgsql as $$
begin
 update public.race_stage_safe_calculation_v1 set checkpoint_text=p_checkpoint_text,step=p_next_step,status='pending',lease_token=null where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token and status='running';
 if not found then return '{"status":"stale_lease"}'; end if;
 return '{"status":"saved"}';
end $$;
\ir race_checkpoint_frame_rpc_candidate.sql
do $$
declare s uuid:='00000000-0000-0000-0000-000000000001'; r uuid:='00000000-0000-0000-0000-000000000002'; l uuid:='00000000-0000-0000-0000-000000000003'; c jsonb; result jsonb;
begin
 insert into public.race_stage_safe_calculation_v1 values(s,r,l,'running',8,clock_timestamp()+interval '5 minutes','{"step8Substage":"riders","other":42,"replayTimeline":{"checkpoints":[{"id":0},{"id":1}]}}','{}');
 result:=public.universal_race_stage_save_frame_batch_v1(s,r,l,'riders',1,'[{}]');
 if result->>'status' is distinct from 'stale_cursor' then raise exception 'Cursor guard failed'; end if;
 result:=public.universal_race_stage_save_frame_batch_v1(s,r,l,'riders',0,'[{"id":0,"rider":true},{"id":1,"rider":true}]');
 if result->>'status' is distinct from 'saved' then raise exception 'Rider save failed'; end if;
 result:=public.universal_race_stage_save_frame_batch_v1(s,r,l,'riders',0,'[{}]');
 if result->>'status' is distinct from 'stale_lease' then raise exception 'Lease guard failed'; end if;
 update public.race_stage_safe_calculation_v1 set status='running',lease_token=l where stage_id=s;
 result:=public.universal_race_stage_save_frame_batch_v1(s,r,l,'teams',0,'[{"id":0,"rider":true,"team":true},{"id":1,"rider":true,"team":true}]');
 if result->>'status' is distinct from 'saved' then raise exception 'Team save failed'; end if;
 select checkpoint_text::jsonb into c from public.race_stage_safe_calculation_v1 where stage_id=s;
 if c is distinct from '{"step8Substage":"finalize","step8FrameCursor":0,"other":42,"replayTimeline":{"checkpoints":[{"id":0,"rider":true,"team":true},{"id":1,"rider":true,"team":true}]}}'::jsonb then raise exception 'Final checkpoint mismatch: %',c; end if;
 raise notice 'PASS actual frame RPC, lease and cursor guards, rider/team transitions and checkpoint equivalence';
end $$;
do $$
declare s uuid:='00000000-0000-0000-0000-000000000011'; r uuid:='00000000-0000-0000-0000-000000000012'; l uuid:='00000000-0000-0000-0000-000000000013'; frames jsonb; batch jsonb; c jsonb; started timestamptz; result jsonb;
begin
 select jsonb_agg(jsonb_build_object('id',f,'riderStates',(select jsonb_agg(jsonb_build_object('riderId',i,'energy',90,'payload',repeat(md5(f::text||':'||i::text),20))) from generate_series(1,108) i)) order by f) into frames from generate_series(1,74) f;
 c:=jsonb_build_object('step8Substage','riders','replayTimeline',jsonb_build_object('checkpoints',frames));
 insert into public.race_stage_safe_calculation_v1 values(s,r,l,'running',8,clock_timestamp()+interval '5 minutes',c::text,'{}');
 select jsonb_agg(value||'{"processed":true}'::jsonb order by ord) into batch from jsonb_array_elements(frames) with ordinality x(value,ord) where ord<=16;
 started:=clock_timestamp();
 result:=public.universal_race_stage_save_frame_batch_v1(s,r,l,'riders',0,batch);
 if result->>'status' is distinct from 'saved' then raise exception 'Large batch failed'; end if;
 raise notice 'Large fixture: checkpoint_bytes=%, batch_bytes=%, rpc_ms=%',octet_length(c::text),octet_length(batch::text),extract(epoch from clock_timestamp()-started)*1000;
 select checkpoint_text::jsonb into c from public.race_stage_safe_calculation_v1 where stage_id=s;
 if (c->>'step8FrameCursor')::integer is distinct from 16 or c#>'{replayTimeline,checkpoints,16}' is distinct from frames->16 then raise exception 'Large fixture cursor or untouched frame mismatch'; end if;
end $$;
rollback;
