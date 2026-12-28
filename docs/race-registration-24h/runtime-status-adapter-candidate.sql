-- Review candidate. Install before runtime-status-compatibility-candidate.sql.
-- Apply both in one disposable transaction. No production authorization.
CREATE OR REPLACE FUNCTION private.registration_v2_legacy_application_adapter(p_race_id uuid,p_club_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO public,pg_temp AS $fn$
DECLARE c uuid; result jsonb; e record;
BEGIN
  c := coalesce(p_club_id,public.get_my_primary_club_id());
  IF auth.uid() IS NULL THEN RETURN jsonb_build_object('success',false,'error','auth_required'); END IF;
  IF c IS NULL THEN RETURN jsonb_build_object('success',false,'error','club_not_found'); END IF;
  IF public.saturn_test_account_requires_guard_v1() AND NOT public.saturn_test_account_can_mutate_v1(c) THEN
    RETURN jsonb_build_object('success',false,'error','test_account_ineligible_or_expired');
  END IF;
  IF NOT EXISTS(SELECT 1 FROM public.clubs WHERE id=c AND owner_user_id=auth.uid() AND deleted_at IS NULL AND is_active IS TRUE AND is_ai IS FALSE) THEN
    RETURN jsonb_build_object('success',false,'error','club_access_denied');
  END IF;
  result := public.submit_race_application_v1(p_race_id,c);
  IF result->>'error'='application_already_exists' THEN
    SELECT id,status INTO e FROM public.race_team_entries WHERE race_id=p_race_id AND club_id=c;
    IF FOUND AND e.status IN ('applied','under_review','provisionally_accepted','accepted') THEN
      RETURN jsonb_build_object('success',true,'already_exists',true,'race_id',p_race_id,'club_id',c,'entry_id',e.id,'entry_status',CASE WHEN e.status IN ('applied','provisionally_accepted') THEN 'under_review' ELSE e.status END,'message','Application already submitted.');
    END IF;
  END IF;
  RETURN result || jsonb_build_object('entry_id',result->'race_team_entry_id','entry_status',result->'status');
END
$fn$;
REVOKE ALL ON FUNCTION private.registration_v2_legacy_application_adapter(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Apply AFTER compatibility candidate, which fingerprints the original core.
DO $patch$
DECLARE d text; a text;
BEGIN
  d := pg_get_functiondef('public.submit_race_application_pre_uwt_policy_v1(uuid,uuid)'::regprocedure);
  IF md5(d) IS DISTINCT FROM '99ebe1ef769242093f191a131d852343' THEN RAISE EXCEPTION 'Unexpected application core baseline'; END IF;
  a := '  if found then' || chr(10) || '    return jsonb_build_object(''success'',false,''error'',''application_already_exists'',''status'',v_existing.status);';
  IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Missing existing entry anchor'; END IF;
  d := replace(d,a,$body$  if found then
    if private.registration_v2_enabled(p_race_id) and v_existing.status in ('withdrawn','cancelled') then
      if exists(select 1 from public.race_preparations rp where rp.race_id=p_race_id and rp.club_id=v_club_id and (rp.finance_transaction_id is not null or rp.status in ('submitted','locked','sent_to_engine'))) then
        return jsonb_build_object('success',false,'error','race_locked');
      end if;
      v_score := public.get_or_create_club_race_commitment_score_v1(v_club_id);
      update public.race_team_entries set status='under_review',commitment_score_snapshot=v_score,
        acceptance_score=null,review_round=null,decision_reason='Application resubmitted by user',
        reviewed_at=null,final_decision_at=null,withdrawn_at=null,missed_startlist_at=null,updated_at=now()
      where id=v_existing.id and status in ('withdrawn','cancelled') returning id into v_entry_id;
      if not found then return jsonb_build_object('success',false,'error','application_state_changed'); end if;
      return jsonb_build_object('success',true,'race_id',p_race_id,'club_id',v_club_id,'race_team_entry_id',v_entry_id,'status','under_review','race_commitment_score',v_score,'message','Race application resubmitted.');
    end if;
    return jsonb_build_object('success',false,'error','application_already_exists','status',v_existing.status);$body$);
  EXECUTE d;
END
$patch$;
