-- Isolated review only. Never run on production without separate approval.
-- Preserves all existing submission validation and recovery behavior.
BEGIN;
SET LOCAL lock_timeout='2s';
SET LOCAL statement_timeout='15s';
SET LOCAL search_path=pg_catalog,pg_temp;
DO $patch$
DECLARE
  target regprocedure := 'public.universal_race_stage_submit_calculation_v1(uuid,uuid,jsonb,jsonb)'::regprocedure;
  before_hash constant text := '33346e1e053718e3bd067bfad8abf9f8';
  after_hash constant text := 'dd14753280797fc3739aedf0c35e4a13';
  needle constant text := $match$    -- An identical late submit must not reopen an officially published stage.
    if v_run.status='completed' or exists (
      select 1 from public.race_stage_authoritative_runs a where a.stage_id=p_stage_id
    ) then
      if v_run.status='completed' and exists (
        select 1 from public.race_stage_authoritative_runs a
        where a.stage_id=p_stage_id and a.simulation_run_id=p_simulation_run_id
      ) then
        return jsonb_build_object(
          'status','already_published',
          'stage_id',p_stage_id,
          'race_id',v_run.race_id,
          'simulation_run_id',p_simulation_run_id,
          'input_hash_md5',v_input_hash,
          'output_hash_md5',v_output_hash,
          'phase11_manifest_ready',true,
          'idempotent_duplicate_submit',true
        );
      end if;
      raise exception 'Official authority or completed run conflicts with duplicate submission; supervised review required.';
    end if;

    update public.race_stage_simulation_runs
       set status='running', failed_at=null, error_message=null,$match$;
  replacement constant text := $match$    update public.race_stage_simulation_runs
       set status='running', failed_at=null, error_message=null,$match$;
  definition text;
  src text;
BEGIN
  IF EXISTS(SELECT FROM public.race_stage_safe_calculation_v1 WHERE status='running' AND lease_token IS NOT NULL AND lease_expires_at>clock_timestamp()) THEN
    RAISE EXCEPTION 'Active calculation lease. Defer the change';
  END IF;
  SELECT pg_get_functiondef(oid),prosrc INTO STRICT definition,src FROM pg_proc WHERE oid=target;
  IF md5(src)<>before_hash OR cardinality(string_to_array(definition,needle))<>2 THEN
    RAISE EXCEPTION 'Submission implementation changed. Reconcile before continuing';
  END IF;
  EXECUTE replace(definition,needle,replacement);
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM after_hash THEN
    RAISE EXCEPTION 'Unexpected submission patch result';
  END IF;
END $patch$;
COMMIT;
