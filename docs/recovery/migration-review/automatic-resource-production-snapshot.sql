-- Production definition snapshot for review only; not a migration.
-- No scheduler registration or function invocation.
CREATE OR REPLACE FUNCTION private.ppm_automatic_resources_eligible_v1(p_club_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
    SELECT EXISTS (
        SELECT 1
        FROM public.clubs c
        WHERE c.id = p_club_id
          AND c.is_active IS TRUE
          AND c.deleted_at IS NULL
          AND NOT public.is_national_team_club_v1(c.id)
          AND (
              c.is_ai IS TRUE
              OR (
                  c.is_ai IS FALSE
                  AND c.club_type = 'main'
                  AND c.parent_club_id IS NULL
                  AND EXISTS (
                      SELECT 1
                      FROM private.ppm_six_auto_teams_v1 a
                      WHERE a.club_id = c.id
                        AND a.enabled IS TRUE
                        AND a.owner_user_id = c.owner_user_id
                  )
              )
          )
    );
$function$;

CREATE OR REPLACE FUNCTION private.ppm_maintain_automatic_resources_v1(p_dry_run boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
    t record;
    v_result jsonb;
    v_teams integer := 0;
    v_ai integer := 0;
    v_human integer := 0;
    v_equipment integer := 0;
    v_assets integer := 0;
    v_presets integer := 0;
    v_errors jsonb := '[]'::jsonb;
BEGIN
    IF NOT pg_try_advisory_xact_lock(
        hashtextextended(
            'ppm_maintain_automatic_resources_v1',0
        )
    ) THEN
        RETURN jsonb_build_object(
            'ok',true,
            'status','already_running'
        );
    END IF;

    FOR t IN
        SELECT c.id,c.name,c.is_ai
        FROM public.clubs c
        WHERE private.ppm_automatic_resources_eligible_v1(c.id)
        ORDER BY c.id
    LOOP
        v_teams := v_teams+1;

        IF t.is_ai IS TRUE THEN
            v_ai := v_ai+1;
        ELSE
            v_human := v_human+1;
        END IF;

        BEGIN
            v_result :=
                private.ppm_provision_automatic_resources_v1(
                    t.id,p_dry_run
                );

            IF NOT coalesce(
                (v_result->>'ok')::boolean,false
            ) THEN
                RAISE EXCEPTION
                    'Provisioning failed: %',v_result;
            END IF;

            v_equipment := v_equipment+coalesce(
                (v_result->>'equipment_units')::integer,0
            );

            v_assets := v_assets+coalesce(
                (v_result->>'assets')::integer,0
            );

            v_presets := v_presets+coalesce(
                (v_result->>'presets_created')::integer,0
            );

        EXCEPTION WHEN OTHERS THEN
            v_errors := v_errors || jsonb_build_array(
                jsonb_build_object(
                    'club_id',t.id,
                    'team_name',t.name,
                    'error',SQLERRM,
                    'sqlstate',SQLSTATE
                )
            );
        END;
    END LOOP;

    RETURN jsonb_build_object(
        'ok',jsonb_array_length(v_errors)=0,
        'dry_run',p_dry_run,
        'teams_checked',v_teams,
        'ai_teams',v_ai,
        'automated_human_teams',v_human,
        'equipment_units',v_equipment,
        'assets',v_assets,
        'presets_created',v_presets,
        'error_count',jsonb_array_length(v_errors),
        'errors',v_errors
    );
END;
$function$;

CREATE OR REPLACE FUNCTION private.ppm_provision_automatic_assets_v1(p_club_id uuid, p_dry_run boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
    r record;
    v_config record;
    v_owned integer;
    v_slot integer;
    v_total integer := 0;
    v_details jsonb := '[]'::jsonb;
BEGIN
    IF NOT private.ppm_automatic_resources_eligible_v1(
        p_club_id
    ) THEN
        RETURN jsonb_build_object(
            'ok', false,
            'reason', 'club_not_eligible'
        );
    END IF;

    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            'ppm_automatic_assets:' || p_club_id::text,
            0
        )
    );

    FOR r IN
        SELECT *
        FROM (
            VALUES
                ('team_car', 'club_team_cars'),
                ('team_bus', 'club_team_buses'),
                ('equipment_van', 'club_equipment_vans'),
                ('medical_van', 'club_medical_vans'),
                ('mobile_workshop', 'club_mobile_workshops')
        ) AS x(asset_key, table_name)
    LOOP
        EXECUTE format(
            'SELECT count(*) FROM public.%I
             WHERE club_id = $1
               AND sold_game_date IS NULL
               AND status <> ''sold''',
            r.table_name
        )
        INTO v_owned
        USING p_club_id;

        IF v_owned > 0 THEN
            CONTINUE;
        END IF;

        SELECT
            asset_name,
            support_value,
            max_total_quantity
        INTO STRICT v_config
        FROM public.infrastructure_asset_config
        WHERE asset_key = r.asset_key
          AND asset_level = 1;

        EXECUTE format(
            'SELECT min(g.slot)
             FROM generate_series(1, $2) g(slot)
             WHERE NOT EXISTS (
                 SELECT 1
                 FROM public.%I a
                 WHERE a.club_id = $1
                   AND a.garage_slot = g.slot
             )',
            r.table_name
        )
        INTO v_slot
        USING p_club_id,
              v_config.max_total_quantity::integer;

        IF v_slot IS NULL THEN
            RAISE EXCEPTION
                'No free garage slot for club %, asset %',
                p_club_id, r.asset_key;
        END IF;

        IF NOT p_dry_run THEN
            EXECUTE format(
                'INSERT INTO public.%I (
                    id,
                    club_id,
                    garage_slot,
                    asset_key,
                    asset_level,
                    display_name,
                    purchase_cost_cash,
                    support_value,
                    condition_percent,
                    status,
                    total_race_days,
                    total_distance_km,
                    acquired_game_date,
                    assignment_locked,
                    metadata,
                    created_at,
                    updated_at
                )
                VALUES (
                    gen_random_uuid(),
                    $1, $2, $3, 1, $4, 0, $5,
                    100, ''available'', 0, 0,
                    public.get_current_game_date_date(),
                    false,
                    jsonb_build_object(
                        ''automatic_resource_grant'', true,
                        ''grant_version'', ''v1'',
                        ''no_resale_value'', true,
                        ''system_provided'', true
                    ),
                    now(), now()
                )',
                r.table_name
            )
            USING
                p_club_id,
                v_slot,
                r.asset_key,
                v_config.asset_name,
                v_config.support_value;
        END IF;

        v_total := v_total + 1;

        v_details := v_details || jsonb_build_array(
            jsonb_build_object(
                'asset', r.asset_key,
                'level', 1,
                'garage_slot', v_slot,
                'support_value', v_config.support_value
            )
        );
    END LOOP;

    RETURN jsonb_build_object(
        'ok', true,
        'club_id', p_club_id,
        'dry_run', p_dry_run,
        'assets', v_total,
        'details', v_details
    );
END;
$function$;

CREATE OR REPLACE FUNCTION private.ppm_provision_automatic_resources_v1(p_club_id uuid, p_dry_run boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
    v_equipment jsonb;
    v_assets jsonb;
    v_presets integer := 0;
    v_previous_setting text;
BEGIN
    IF NOT private.ppm_automatic_resources_eligible_v1(
        p_club_id
    ) THEN
        RETURN jsonb_build_object(
            'ok',false,
            'reason','club_not_eligible',
            'club_id',p_club_id
        );
    END IF;

    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            'ppm_automatic_resources:' || p_club_id::text,
            0
        )
    );

    v_previous_setting := current_setting(
        'equipment.ai_policy_job',true
    );

    PERFORM set_config(
        'equipment.ai_policy_job','1',true
    );

    v_equipment :=
        private.ppm_provision_specialized_equipment_v1(
            p_club_id,p_dry_run
        );

    v_assets :=
        private.ppm_provision_automatic_assets_v1(
            p_club_id,p_dry_run
        );

    IF NOT coalesce((v_equipment->>'ok')::boolean,false)
       OR NOT coalesce((v_assets->>'ok')::boolean,false)
    THEN
        RAISE EXCEPTION
            'Automatic resource provisioning failed for %',
            p_club_id;
    END IF;

    IF NOT p_dry_run THEN
        v_presets :=
            private.ppm_provision_equipment_presets_v1(
                p_club_id
            );
    END IF;

    PERFORM set_config(
        'equipment.ai_policy_job',
        coalesce(v_previous_setting,''),
        true
    );

    RETURN jsonb_build_object(
        'ok',true,
        'club_id',p_club_id,
        'dry_run',p_dry_run,
        'equipment_units',
            coalesce(
                (v_equipment->>'equipment_units')::integer,0
            ),
        'assets',
            coalesce((v_assets->>'assets')::integer,0),
        'presets_created',v_presets
    );
END;
$function$;

CREATE OR REPLACE FUNCTION private.ppm_provision_equipment_presets_v1(p_club_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
    v_count integer;
BEGIN
    IF NOT private.ppm_automatic_resources_eligible_v1(
        p_club_id
    ) THEN
        RETURN 0;
    END IF;

    INSERT INTO public.club_equipment_setup_presets (
        club_id,
        setup_slot,
        setup_name,
        frame_catalog_item_id,
        wheelset_catalog_item_id,
        tires_catalog_item_id,
        groupset_catalog_item_id,
        helmet_catalog_item_id,
        shoes_catalog_item_id,
        metadata
    )
    SELECT
        p_club_id,
        CASE m.setup_type
            WHEN 'sprint' THEN 2
            WHEN 'time_trial' THEN 3
            WHEN 'climbing' THEN 4
        END::smallint,
        CASE m.setup_type
            WHEN 'sprint' THEN 'Sprint Setup'
            WHEN 'time_trial' THEN 'Time Trial Setup'
            WHEN 'climbing' THEN 'Climbing Setup'
        END,
        max(m.catalog_item_id::text)
            FILTER (WHERE equipment_category='frame')::uuid,
        max(m.catalog_item_id::text)
            FILTER (WHERE equipment_category='wheelset')::uuid,
        max(m.catalog_item_id::text)
            FILTER (WHERE equipment_category='tires')::uuid,
        max(m.catalog_item_id::text)
            FILTER (WHERE equipment_category='groupset')::uuid,
        max(m.catalog_item_id::text)
            FILTER (WHERE equipment_category='helmet')::uuid,
        max(m.catalog_item_id::text)
            FILTER (WHERE equipment_category='shoes')::uuid,
        jsonb_build_object(
            'automatic_resource_grant', true,
            'setup_type', m.setup_type,
            'system_provided', true
        )
    FROM private.ppm_automatic_equipment_catalog_v1 m
    GROUP BY m.setup_type
    HAVING count(*) = 6

    ON CONFLICT (club_id, setup_slot)
    DO UPDATE SET
        setup_name = excluded.setup_name,
        frame_catalog_item_id = excluded.frame_catalog_item_id,
        wheelset_catalog_item_id = excluded.wheelset_catalog_item_id,
        tires_catalog_item_id = excluded.tires_catalog_item_id,
        groupset_catalog_item_id = excluded.groupset_catalog_item_id,
        helmet_catalog_item_id = excluded.helmet_catalog_item_id,
        shoes_catalog_item_id = excluded.shoes_catalog_item_id,
        metadata = excluded.metadata,
        updated_at = now()
    WHERE
        public.club_equipment_setup_presets.frame_catalog_item_id IS NULL
        AND public.club_equipment_setup_presets.wheelset_catalog_item_id IS NULL
        AND public.club_equipment_setup_presets.tires_catalog_item_id IS NULL
        AND public.club_equipment_setup_presets.groupset_catalog_item_id IS NULL
        AND public.club_equipment_setup_presets.helmet_catalog_item_id IS NULL
        AND public.club_equipment_setup_presets.shoes_catalog_item_id IS NULL;

    GET DIAGNOSTICS v_count = ROW_COUNT;

    RETURN v_count;
END;
$function$;

CREATE OR REPLACE FUNCTION private.ppm_provision_specialized_equipment_v1(p_club_id uuid, p_dry_run boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
    v_item record;
    v_existing integer;
    v_missing integer;
    v_inserted integer;
    v_total integer := 0;
    v_details jsonb := '[]'::jsonb;
    v_target integer := 10;
BEGIN
    IF NOT private.ppm_automatic_resources_eligible_v1(
        p_club_id
    ) THEN
        RETURN jsonb_build_object(
            'ok', false,
            'reason', 'club_not_eligible'
        );
    END IF;

    -- Prevent simultaneous provisioning for the same club.
    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            'ppm_specialized_equipment:' || p_club_id::text,
            0
        )
    );

    FOR v_item IN
        SELECT DISTINCT
            e.id,
            e.display_name,
            e.equipment_category,
            e.brand_company_id,
            e.quality_score,
            e.durability_score
        FROM private.ppm_automatic_equipment_catalog_v1 m
        JOIN public.equipment_catalog e
          ON e.id = m.catalog_item_id
        WHERE e.is_active IS TRUE
    LOOP
        SELECT count(*)::integer
        INTO v_existing
        FROM public.club_equipment_inventory i
        WHERE i.club_id = p_club_id
          AND i.catalog_item_id = v_item.id
          AND i.status NOT IN (
              'sold', 'discarded', 'broken', 'retired'
          );

        v_missing := greatest(v_target - v_existing, 0);

        IF v_missing = 0 THEN
            CONTINUE;
        END IF;

        IF NOT p_dry_run THEN
            INSERT INTO public.club_equipment_inventory (
                club_id,
                catalog_item_id,
                equipment_category,
                display_name,
                brand_company_id,
                quality_score,
                durability_score,
                condition_percent,
                status,
                purchase_cost_cash,
                current_value_cash,
                acquired_game_date,
                metadata
            )
            SELECT
                p_club_id,
                v_item.id,
                v_item.equipment_category,
                v_item.display_name,
                v_item.brand_company_id,
                v_item.quality_score,
                v_item.durability_score,
                100,
                'ready',
                0,
                0,
                public.get_current_game_date_date(),
                jsonb_build_object(
                    'automatic_resource_grant', true,
                    'grant_version', 'v1',
                    'no_resale_value', true,
                    'system_provided', true
                )
            FROM generate_series(1, v_missing);

            GET DIAGNOSTICS v_inserted = ROW_COUNT;
        ELSE
            v_inserted := v_missing;
        END IF;

        v_total := v_total + v_inserted;

        v_details := v_details || jsonb_build_array(
            jsonb_build_object(
                'equipment', v_item.display_name,
                'existing', v_existing,
                'missing', v_missing
            )
        );
    END LOOP;

    RETURN jsonb_build_object(
        'ok', true,
        'club_id', p_club_id,
        'dry_run', p_dry_run,
        'equipment_units', v_total,
        'details', v_details
    );
END;
$function$;

CREATE OR REPLACE FUNCTION private.ppm_run_automatic_resource_maintenance_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
    v_result jsonb;
BEGIN
    IF coalesce(
        (
            SELECT is_paused
            FROM public.game_clock_config
            WHERE id=true
        ),true
    )
    OR coalesce(
        (
            SELECT is_paused
            FROM public.game_state
            WHERE id=true
        ),true
    ) THEN
        RETURN jsonb_build_object(
            'ok',true,
            'status','game_paused'
        );
    END IF;

    v_result :=
        private.ppm_maintain_automatic_resources_v1(false);

    IF NOT coalesce(
        (v_result->>'ok')::boolean,false
    ) THEN
        RAISE EXCEPTION
            'Automatic resource maintenance failed: %',
            v_result;
    END IF;

    RETURN v_result;
END;
$function$;

-- Match production owner-only execute privileges.
REVOKE ALL ON FUNCTION private.ppm_automatic_resources_eligible_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.ppm_maintain_automatic_resources_v1(boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.ppm_provision_automatic_assets_v1(uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.ppm_provision_automatic_resources_v1(uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.ppm_provision_equipment_presets_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.ppm_provision_specialized_equipment_v1(uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.ppm_run_automatic_resource_maintenance_v1() FROM PUBLIC,anon,authenticated,service_role;
