CREATE OR REPLACE FUNCTION public.get_national_coach_access_v1()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    v_uid uuid := auth.uid();
    v_allowed boolean;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT EXISTS (
        SELECT 1
        FROM public.national_coach_terms t
        JOIN public.national_associations a
          ON a.id = t.association_id
         AND a.status = 'active'
        JOIN public.national_association_memberships m
          ON m.id = t.membership_id
         AND m.status = 'active'
        JOIN public.game_state gs
          ON gs.id = true
         AND gs.season_number = t.season_number
        WHERE t.user_id = v_uid
          AND t.status = 'active'
          AND private.national_association_member_is_eligible_v1(
              t.association_id, v_uid
          )
    ) INTO v_allowed;

    RETURN jsonb_build_object(
        'allowed', v_allowed,
        'reason', CASE
            WHEN v_allowed THEN NULL
            ELSE 'not_active_national_coach'
        END
    );
END;
$function$;

REVOKE ALL ON FUNCTION
    public.get_national_coach_access_v1()
    FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
    public.get_national_coach_access_v1()
    TO authenticated;