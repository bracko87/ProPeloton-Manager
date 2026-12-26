DO $patch$
DECLARE d text; a text; b text;
BEGIN
SELECT pg_get_functiondef('private.ppm_process_six_auto_teams_v1'::regproc) INTO d;
a:='AND public.roster_status_allows_race_selection_v1(cr.availability_status)';
b:=a||' AND NOT EXISTS (SELECT 1 FROM public.get_race_preparation_blocked_resources_v1(t.club_id,rr.id,NULL) b WHERE b.resource_type=''rider'' AND b.resource_id=cr.rider_id)';
IF strpos(d,a)=0 THEN RAISE EXCEPTION 'rider anchor missing'; END IF;
IF strpos(d,b)=0 THEN d:=replace(d,a,b); END IF;
a:='WHERE club_id=t.club_id AND is_active AND role_type IN (''sport_director'',''mechanic'')';
b:=a||' AND NOT EXISTS (SELECT 1 FROM public.get_race_preparation_blocked_resources_v1(t.club_id,rr.id,NULL) b WHERE b.resource_type=''staff'' AND b.resource_id=club_staff.id)';
IF strpos(d,a)=0 THEN RAISE EXCEPTION 'staff anchor missing'; END IF;
IF strpos(d,b)=0 THEN d:=replace(d,a,b); END IF;
EXECUTE d;
SELECT pg_get_functiondef('private.ppm_select_automatic_race_assets_v1(uuid,uuid)'::regprocedure) INTO d;
a:='WHERE public.race_prep_asset_is_available_for_window_v1(';
b:='WHERE NOT EXISTS (SELECT 1 FROM public.get_race_preparation_blocked_resources_v1(p_club_id,p_race_id,NULL) b WHERE b.resource_type=''asset'' AND b.resource_id=a.id) AND public.race_prep_asset_is_available_for_window_v1(';
IF strpos(d,b)=0 THEN
IF strpos(d,a)=0 THEN RAISE EXCEPTION 'asset anchor missing'; END IF;
EXECUTE replace(d,a,b);
END IF;
END $patch$;