-- Review candidate only. Execute in disposable database inside transaction.
-- Withdrawal/resubmission policy remains a release gate; do not deploy.
DO $patch$
DECLARE d text; f regprocedure; a text; expected text; item record;
BEGIN
  FOR item IN SELECT * FROM (VALUES
    ('public.apply_for_race_v1(uuid,uuid)','c88336909318ad73afe7215c00e87780'),
    ('public.submit_race_application_v1(uuid,uuid)','ede817f1fb0c4762e4f6d9fee2553aec'),
    ('public.submit_race_application_pre_uwt_policy_v1(uuid,uuid)','99ebe1ef769242093f191a131d852343'),
    ('private.ppm_eight_auto_pursue_each_target_v1(boolean)','92b5f6e06d6cd398cd7706be75997d3d'),
    ('private.ppm_process_six_auto_teams_v1(boolean,boolean)','b71ad9d5aa47f58ab7443e8fe4366e6b'),
    ('private.ppm_six_auto_pursue_one_target_v1(boolean)','7867b05f3ff22057806fd8dca735630a')
  ) AS t(signature,fingerprint)
  LOOP
    IF md5(pg_get_functiondef(item.signature::regprocedure)) IS DISTINCT FROM item.fingerprint THEN
      RAISE EXCEPTION 'Unexpected baseline: %',item.signature;
    END IF;
  END LOOP;
  f := 'public.apply_for_race_v1(uuid,uuid)'::regprocedure;
  d := pg_get_functiondef(f);
  a := '  v_user_id := auth.uid();';
  IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Missing routing anchor'; END IF;
  d := replace(d,a,$route$  IF private.registration_v2_enabled(p_race_id) THEN
    RETURN private.registration_v2_legacy_application_adapter(p_race_id,p_club_id);
  END IF;
  v_user_id := auth.uid();$route$);
  EXECUTE d;
  FOR item IN SELECT * FROM (VALUES
    ('private.ppm_eight_auto_pursue_each_target_v1(boolean)','v_application'),
    ('private.ppm_process_six_auto_teams_v1(boolean,boolean)','application'),
    ('private.ppm_six_auto_pursue_one_target_v1(boolean)','v_application')
  ) AS t(signature,var)
  LOOP
    d := pg_get_functiondef(item.signature::regprocedure);
    a := item.var || '->>''entry_status''=''applied''';
    IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Missing automation anchor: %',item.signature; END IF;
    EXECUTE replace(d,a,'(' || item.var || '->>''entry_status'') IN (''applied'',''under_review'')');
  END LOOP;
END
$patch$;
