-- REVIEW ONLY. Do not execute against production without approval.
-- A receipt committed atomically with the hidden result resolves ambiguous
-- network failures. It does NOT make a pre-commit server timeout disappear.
create schema if not exists private;
create table if not exists private.race_stage_submission_receipt_v1(
 stage_id uuid not null, simulation_run_id uuid not null, lease_token uuid not null,
 chunk_count integer not null check(chunk_count between 1 and 201),
 receipt jsonb not null, created_at timestamptz not null default clock_timestamp(),
 primary key(stage_id,simulation_run_id,lease_token)
);
revoke all on private.race_stage_submission_receipt_v1 from public, anon, authenticated;
alter table private.race_stage_submission_receipt_v1 enable row level security;

create or replace function public.universal_race_stage_submit_chunked_with_receipt_v1(
 p_stage_id uuid,p_simulation_run_id uuid,p_lease_token uuid,p_chunk_count integer,p_input_snapshot jsonb
) returns jsonb language plpgsql security definer set search_path=public,pg_temp set statement_timeout='120s' as $$
declare v_receipt jsonb; v_race_id uuid;
begin
 -- Serialize the receipt lookup and submission for this stage. The inner
 -- submission uses the same transaction advisory lock, which is reentrant.
 perform pg_advisory_xact_lock(hashtextextended('phase11b_submit:'||p_stage_id::text,0));
 select receipt into v_receipt from private.race_stage_submission_receipt_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
 if found then
   -- The submitted chunks were consumed. Do not silently accept new output
   -- under a consumed lease; explicitly read the receipt instead.
   raise exception 'Lease already submitted; read the committed receipt';
 end if;
 -- Lock ownership until the transaction commits; stale watchdog/claim writes
 -- must not rotate the lease while a validated hidden submission is executing.
 perform 1 from public.race_stage_safe_calculation_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token
 and status='running' and step=10 and lease_expires_at>clock_timestamp() for update;
 if not found then return jsonb_build_object('status','stale_lease');end if;
 select race_id into v_race_id from public.race_stage_simulation_runs where id=p_simulation_run_id and stage_id=p_stage_id;
 v_receipt:=public.universal_race_stage_submit_chunked_calculation_v1(
  p_stage_id,p_simulation_run_id,p_lease_token,p_chunk_count,p_input_snapshot);
 if v_receipt->>'status' is distinct from 'calculated_hidden' or
    v_receipt->>'stage_id' is distinct from p_stage_id::text or
    v_receipt->>'simulation_run_id' is distinct from p_simulation_run_id::text or
    v_receipt->>'race_id' is distinct from v_race_id::text or
    v_receipt->>'phase11_manifest_ready' is distinct from 'true' or
    v_receipt->>'results_published' is distinct from 'false' or
    v_receipt->>'official_outputs_persisted' is distinct from 'false' or
    v_receipt->>'input_hash_md5' is null or v_receipt->>'output_hash_md5' is null then
   raise exception 'Hidden submission receipt contract rejected';
 end if;
 insert into private.race_stage_submission_receipt_v1(stage_id,simulation_run_id,lease_token,chunk_count,receipt)
 values(p_stage_id,p_simulation_run_id,p_lease_token,p_chunk_count,v_receipt);
 return v_receipt;
end $$;

create or replace function public.universal_race_stage_read_submission_receipt_v1(
 p_stage_id uuid,p_simulation_run_id uuid,p_lease_token uuid
) returns jsonb language sql stable security definer set search_path=public,pg_temp as $$
 select coalesce((select receipt from private.race_stage_submission_receipt_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token),
 jsonb_build_object('status','receipt_not_found'))
$$;
revoke all on function public.universal_race_stage_submit_chunked_with_receipt_v1(uuid,uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.universal_race_stage_read_submission_receipt_v1(uuid,uuid,uuid) from public, anon, authenticated;
grant execute on function public.universal_race_stage_submit_chunked_with_receipt_v1(uuid,uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.universal_race_stage_read_submission_receipt_v1(uuid,uuid,uuid) to service_role;
