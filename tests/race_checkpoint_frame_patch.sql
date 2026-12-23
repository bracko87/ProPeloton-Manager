-- Local test database only. No production migration.
begin;
do $$ begin
 if current_database() <> 'ppm_race_recovery_test' then raise exception 'Wrong database'; end if;
end $$;
create function pg_temp.patch_frames(p_checkpoint jsonb,p_start integer,p_frames jsonb)
returns jsonb language plpgsql as $$
declare v_frames jsonb; v_count integer; v_result jsonb;
begin
 v_frames:=p_checkpoint#>'{replayTimeline,checkpoints}';
 if jsonb_typeof(v_frames) is distinct from 'array' or jsonb_typeof(p_frames) is distinct from 'array' or p_start is null or p_start<0 then raise exception 'Invalid frame patch'; end if;
 v_count:=jsonb_array_length(p_frames);
 if v_count<1 or v_count>16 or p_start+v_count>jsonb_array_length(v_frames) then raise exception 'Invalid frame range'; end if;
 select jsonb_agg(case when ord-1>=p_start and ord-1<p_start+v_count then p_frames->(ord::integer-1-p_start) else frame end order by ord)
 into v_result from jsonb_array_elements(v_frames) with ordinality as x(frame,ord);
 return jsonb_set(p_checkpoint,'{replayTimeline,checkpoints}',v_result,false);
end $$;
do $$
declare c jsonb:='{"other":{"keep":true},"replayTimeline":{"meta":1,"checkpoints":[{"id":0},{"id":1},{"id":2}]}}'; r jsonb;
begin
 r:=pg_temp.patch_frames(c,1,'[{"id":1,"updated":true}]');
 if r is distinct from '{"other":{"keep":true},"replayTimeline":{"meta":1,"checkpoints":[{"id":0},{"id":1,"updated":true},{"id":2}]}}'::jsonb then raise exception 'Patch mismatch'; end if;
 if pg_temp.patch_frames(r,1,'[{"id":1,"updated":true}]') is distinct from r then raise exception 'Retry mismatch'; end if;
 begin
  perform pg_temp.patch_frames(c,3,'[{}]');
  raise exception 'Out-of-range patch accepted' using errcode='XX000';
 exception when raise_exception then null;
 end;
 raise notice 'PASS frame patch, unchanged sections, retry and range guard';
end $$;
rollback;
