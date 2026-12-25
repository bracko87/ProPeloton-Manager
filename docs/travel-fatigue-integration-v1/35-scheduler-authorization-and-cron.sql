BEGIN;
SET LOCAL lock_timeout='3s';
CREATE OR REPLACE FUNCTION private.ppm_reconcile_departure_bonuses_v1(p_preparation uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare p record; staff uuid[]; assets jsonb; q jsonb; previous_role text; internal_call boolean;
begin
 select * into strict p from public.race_preparations where id=p_preparation for update;
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then raise exception 'Not a pilot preparation'; end if;
 perform 1 from public.race_stage_plans where race_preparation_id=p_preparation order by id for update nowait;
 if exists(select 1 from public.race_stage_plans where race_preparation_id=p_preparation and (status is distinct from 'draft' or coalesce(engine_stage_payload_json,'{}'::jsonb)<>'{}'::jsonb)) then
 raise exception 'Cannot reconcile finalized stage snapshots';
 end if;
 select coalesce(array_agg(staff_id order by role_type),'{}'::uuid[]) into staff from public.race_preparation_staff where race_preparation_id=p_preparation;
 select coalesce(jsonb_agg(jsonb_build_object('asset_key',asset_key,'asset_slot_key',coalesce(nullif(asset_slot_key,''),asset_key),'asset_id',asset_id) order by asset_slot_key,asset_id),'[]'::jsonb) into assets from public.race_preparation_assets where race_preparation_id=p_preparation;

 previous_role := current_setting('request.jwt.claim.role', true);

 internal_call := session_user = 'postgres'
     AND auth.uid() IS NULL
     AND coalesce(previous_role, '') = '';

 BEGIN
     IF internal_call THEN
         PERFORM set_config(
             'request.jwt.claim.role',
             'service_role',
             true
         );
     END IF;

     q := public.race_quote_attach_standardized_bonus_v1(
         jsonb_build_object(
             'bonus_preview',
             public.get_race_plan_bonus_preview_v2(
                 p.club_id, staff, assets
             )
         )
     );

     IF internal_call THEN
         PERFORM set_config(
             'request.jwt.claim.role',
             coalesce(previous_role, ''),
             true
         );
     END IF;

 EXCEPTION WHEN OTHERS THEN
     IF internal_call THEN
         PERFORM set_config(
             'request.jwt.claim.role',
             coalesce(previous_role, ''),
             true
         );
     END IF;
     RAISE;
 END;

 update public.race_preparations set validation_snapshot_json=coalesce(validation_snapshot_json,'{}'::jsonb)||jsonb_build_object('bonus_preview',q->'bonus_preview','standardized_bonus',q->'standardized_bonus','standardized_bonus_totals',q->'standardized_bonus_totals'),updated_at=now() where id=p_preparation;
end $function$;
REVOKE EXECUTE ON FUNCTION private.ppm_reconcile_departure_bonuses_v1(uuid) FROM PUBLIC, anon, authenticated;
SELECT cron.schedule('ppm-travel-departures-v1','* * * * *','SELECT private.ppm_dispatch_due_departures_v1();');
COMMIT;
