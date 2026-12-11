-- Restore the independent AI national club crest from its existing storage asset.
-- Leave nationality flags, association branding, race entries and rosters unchanged.
DO $repair$
DECLARE
  v_id uuid;
  v_logo text := 'https://okuravitxocyevkexfgi.supabase.co/storage/v1/object/public/Admin%20Staff/AI%20Teams%20Logo/Sout%20Afrika.png';
BEGIN
  SELECT c.id INTO v_id FROM public.clubs c
  WHERE c.name='South Afrika National' AND c.country_code='ZA'
    AND c.is_ai AND c.is_active AND c.logo_path='https://flagcdn.com/w160/za.png'
    AND EXISTS (SELECT 1 FROM public.club_roster_country_rules r
      WHERE r.club_id=c.id AND r.rule_key='national_team_country_lock_v1'
      AND r.is_active AND r.allowed_country_code='ZA')
    AND NOT EXISTS (SELECT 1 FROM public.national_association_race_team_identities n
      WHERE n.technical_club_id=c.id)
    AND EXISTS (SELECT 1 FROM public.team_kits k WHERE k.team_id=c.id AND k.name='home'
      AND k.config->>'source'='ai_national_pool_own_kit');
  IF v_id IS NULL THEN RETURN; END IF;
  IF NOT EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id='Admin Staff'
      AND name='AI Teams Logo/Sout Afrika.png') THEN
    RAISE EXCEPTION 'Original South Afrika logo asset missing';
  END IF;
  UPDATE public.clubs SET logo_path=v_logo, updated_at=now()
    WHERE id=v_id AND logo_path='https://flagcdn.com/w160/za.png';
  IF NOT FOUND THEN RAISE EXCEPTION 'Expected logo was not updated'; END IF;
  UPDATE public.ai_national_pool_branding_restore_audit_v1 SET restored_logo_path=v_logo
    WHERE club_id=v_id;
END $repair$;