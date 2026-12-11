-- Restore the regular South Afrika National AI club's own kit.
-- Do not modify association identities, logos, race entries or rider assignments.
DO $repair$
DECLARE
  v_club_id uuid;
  v_jersey text;
  v_logo text;
  v_old_config jsonb;
BEGIN
  SELECT c.id, a.jersey_url, c.logo_path, k.config
    INTO v_club_id, v_jersey, v_logo, v_old_config
  FROM public.clubs c
  JOIN public.team_kits k ON k.team_id=c.id AND k.name='home'
  JOIN public.ai_team_kit_previews a ON a.club_id=c.id AND a.is_active
  WHERE c.name='South Afrika National' AND c.country_code='ZA'
    AND c.is_ai AND c.is_active AND c.logo_path IS NOT NULL
    AND k.config->>'source' IN ('national_association_default','national_association_customization')
    AND a.jersey_url='https://okuravitxocyevkexfgi.supabase.co/storage/v1/object/public/Admin%20Staff/AI%20Teams%20Kits/South%20Afrika%20National.png'
    AND EXISTS (SELECT 1 FROM public.club_roster_country_rules r
      WHERE r.club_id=c.id AND r.rule_key='national_team_country_lock_v1'
      AND r.is_active AND r.allowed_country_code='ZA')
    AND NOT EXISTS (SELECT 1 FROM public.national_association_race_team_identities n
      WHERE n.technical_club_id=c.id)
    AND (SELECT count(*) FROM public.ai_team_kit_previews ap WHERE ap.club_id=c.id AND ap.is_active)=1;
  IF v_club_id IS NULL THEN RETURN; END IF;
  IF NOT EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id='Admin Staff'
    AND name='AI Teams Kits/South Afrika National.png') THEN
    RAISE EXCEPTION 'Verified original jersey asset is missing';
  END IF;
  INSERT INTO public.ai_national_pool_branding_restore_audit_v1
    (club_id,country_code,original_logo_path,original_kit_config,restored_logo_path,restored_jersey_url)
    VALUES (v_club_id,'ZA',v_logo,v_old_config,v_logo,v_jersey)
    ON CONFLICT (club_id) DO NOTHING;
  UPDATE public.team_kits SET config=jsonb_build_object(
    'version',1,'template','striped-tshirt','mode','image_url',
    'image_url',v_jersey,'image_data_url',null,
    'original_generic_image_url',v_jersey,'source','ai_national_pool_own_kit'),
    updated_at=now()
    WHERE team_id=v_club_id AND name='home' AND config=v_old_config;
  IF NOT FOUND THEN RAISE EXCEPTION 'Expected home kit was not updated'; END IF;
END $repair$;