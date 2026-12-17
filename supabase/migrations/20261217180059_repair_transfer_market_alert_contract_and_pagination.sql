-- Repair the saved-search alert worker without changing transfer transactions.
-- SQL-standard body is parsed at CREATE time and records dependencies on all
-- three source RPCs, even when no saved search currently uses a market.
CREATE OR REPLACE FUNCTION control_center_private.transfer_alert_candidate_page_v1(
  p_market_type text, p_club_id uuid, p_page integer
)
RETURNS TABLE(
  entity_id uuid, target_name text, search_name text, role_name text,
  price_value numeric, status_value text, is_active boolean,
  seller_club_id uuid, expires_ts timestamp without time zone
)
LANGUAGE sql SECURITY INVOKER
SET search_path = ''
BEGIN ATOMIC
  SELECT m.rider_id,
         coalesce(nullif(m.display_name,''),'Unknown rider'),
         coalesce(m.display_name,''), coalesce(m.role::text,''),
         coalesce(m.asking_price,0)::numeric,
         CASE WHEN m.is_expired THEN 'expired' ELSE 'active' END,
         NOT coalesce(m.is_expired,false),
         m.seller_club_id, NULL::timestamp without time zone
  FROM public.get_transfer_market_listings(p_page,10000) m
  WHERE p_market_type = 'transfer_list'
  UNION ALL
  SELECT fa.rider_id,
         coalesce(nullif(btrim(concat_ws(' ',fa.first_name,fa.last_name)),''),fa.display_name,'Unknown rider'),
         coalesce(nullif(btrim(concat_ws(' ',fa.first_name,fa.last_name)),''),fa.display_name,''),
         coalesce(fa.role::text,''), coalesce(fa.expected_salary_weekly,0)::numeric,
         coalesce(fa.status,'available'), coalesce(fa.status IN ('available','open'),false),
         NULL::uuid, fa.expires_on_game_date::timestamp without time zone
  FROM public.get_free_agent_market_rows(p_page,10000) fa
  WHERE p_market_type = 'free_agents'
  UNION ALL
  SELECT sm.id,
         coalesce(sm.staff_name,nullif(btrim(concat_ws(' ',sm.first_name,sm.last_name)),''),'Unknown staff'),
         coalesce(sm.staff_name,nullif(btrim(concat_ws(' ',sm.first_name,sm.last_name)),''),''),
         coalesce(sm.role_type::text,''), coalesce(sm.salary_weekly,0)::numeric,
         CASE WHEN sm.is_available THEN 'available' ELSE 'unavailable' END,
         coalesce(sm.is_available,false),
         NULL::uuid, sm.expires_at_game_ts
  FROM public.get_staff_market_candidates_for_club(p_club_id,p_page,10000) sm
  WHERE p_market_type = 'staff';
END;
REVOKE ALL ON FUNCTION control_center_private.transfer_alert_candidate_page_v1(text,uuid,integer)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.transfer_refresh_market_alerts_v1()
RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  s record;
  r record;
  v_count integer := 0;
  v_search text;
  v_role text;
  v_only_active boolean;
  v_hide_own boolean;
  v_fingerprint text;
  v_message text;
  v_page integer;
  v_rows integer;
BEGIN
  -- Cron and any authorized manual retry must not run overlapping refreshes.
  IF NOT pg_try_advisory_xact_lock(hashtextextended('public.transfer_refresh_market_alerts_v1',0)) THEN
    RETURN 0;
  END IF;

  FOR s IN
    SELECT ss.* FROM public.transfer_saved_searches ss
    WHERE ss.alerts_enabled = true
      AND ss.market_type IN ('transfer_list','free_agents','staff')
  LOOP
    v_search := lower(btrim(coalesce(s.criteria_json->>'search','')));
    v_role := lower(btrim(coalesce(s.criteria_json->>'role','all')));
    v_only_active := coalesce((s.criteria_json->>'only_active')::boolean,true);
    v_hide_own := coalesce((s.criteria_json->>'hide_own')::boolean,true);
    v_page := 1;

    -- The transfer-list RPC enforces its own page size (currently 1,000).
    -- Count raw candidates, NOT matching candidates: sparse search filters
    -- must not stop iteration before matches on subsequent pages.
    LOOP
      v_rows := 0;
      FOR r IN
        SELECT * FROM control_center_private.transfer_alert_candidate_page_v1(s.market_type,s.club_id,v_page)
      LOOP
        v_rows := v_rows + 1;
        IF NOT (
          (v_search = '' OR lower(r.search_name) LIKE '%'||v_search||'%')
          AND (v_role = 'all' OR lower(r.role_name) = v_role)
          AND (NOT v_only_active OR r.is_active)
          AND (s.market_type <> 'transfer_list' OR NOT v_hide_own OR r.seller_club_id <> s.club_id)
        ) THEN
          CONTINUE;
        END IF;

        IF s.market_type = 'transfer_list' THEN
          v_fingerprint := md5(r.price_value::text||':'||r.status_value);
          v_message := CASE WHEN r.is_active
            THEN format('Matching transfer listing available at %s cash.',to_char(r.price_value,'FM999,999,999'))
            ELSE format('Matching transfer listing expired (asking price: %s cash).',to_char(r.price_value,'FM999,999,999')) END;
        ELSE
          v_fingerprint := md5(r.price_value::text||':'||r.status_value||':'||coalesce(r.expires_ts::text,''));
          v_message := CASE WHEN s.market_type = 'free_agents'
            THEN format('Matching free agent available. Expected salary: %s/week.',to_char(r.price_value,'FM999,999,999'))
            ELSE format('Matching staff candidate available at %s/week.',to_char(r.price_value,'FM999,999,999')) END;
        END IF;

        INSERT INTO public.transfer_market_alerts(
          club_id,saved_search_id,target_type,target_id,target_name,
          alert_type,message,match_fingerprint
        ) VALUES (
          s.club_id,s.id,CASE WHEN s.market_type = 'staff' THEN 'staff' ELSE 'rider' END,
          r.entity_id,r.target_name,'new_match',v_message,v_fingerprint
        ) ON CONFLICT DO NOTHING;
        IF FOUND THEN v_count := v_count+1; END IF;
      END LOOP;
      EXIT WHEN v_rows = 0;
      v_page := v_page + 1;
    END LOOP;
  END LOOP;
  RETURN v_count;
END;
$function$;

-- This global worker is scheduled as postgres; the UI reads alerts via its
-- existing club-scoped RPC. Do not expose a global SECURITY DEFINER refresh.
REVOKE ALL ON FUNCTION public.transfer_refresh_market_alerts_v1() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.transfer_refresh_market_alerts_v1() TO service_role;
