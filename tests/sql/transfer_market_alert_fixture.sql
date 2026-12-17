-- Isolated PostgreSQL fixture only; never run against an existing game database.
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
CREATE SCHEMA control_center_private;
CREATE TYPE public.rider_role AS ENUM ('sprinter','climber');
CREATE TABLE public.transfer_saved_searches (
 id uuid PRIMARY KEY, club_id uuid NOT NULL, market_type text NOT NULL,
 criteria_json jsonb NOT NULL, alerts_enabled boolean NOT NULL
);
CREATE TABLE public.transfer_market_alerts (
 club_id uuid NOT NULL, saved_search_id uuid NOT NULL, target_type text NOT NULL,
 target_id uuid NOT NULL, target_name text NOT NULL, alert_type text NOT NULL,
 message text NOT NULL, match_fingerprint text NOT NULL,
 UNIQUE(saved_search_id,target_id,alert_type,match_fingerprint)
);
CREATE TABLE public.listing_fixture (
 listing_id uuid, rider_id uuid, display_name text, role rider_role,
 asking_price bigint, seller_club_id uuid, is_expired boolean
);
CREATE FUNCTION public.get_transfer_market_listings(p_page integer,p_page_size integer)
RETURNS TABLE(listing_id uuid,rider_id uuid,display_name text,role rider_role,
              asking_price bigint,seller_club_id uuid,is_expired boolean)
LANGUAGE sql STABLE AS $$
 SELECT * FROM public.listing_fixture ORDER BY listing_id OFFSET (p_page-1)*2 LIMIT 2
$$;
CREATE FUNCTION public.get_free_agent_market_rows(p_page integer,p_page_size integer)
RETURNS TABLE(rider_id uuid,first_name text,last_name text,display_name text,
              role text,expected_salary_weekly integer,status text,expires_on_game_date date)
LANGUAGE sql STABLE AS $$
 SELECT '00000000-0000-0000-0000-000000000099'::uuid,'Free','Rider','Free Rider',
        'climber',500,'available','2027-01-01'::date WHERE p_page=1
$$;
CREATE FUNCTION public.get_staff_market_candidates_for_club(p_club_id uuid,p_page integer,p_page_size integer)
RETURNS TABLE(id uuid,staff_name text,first_name text,last_name text,role_type text,
              salary_weekly integer,is_available boolean,expires_at_game_ts timestamp)
LANGUAGE sql STABLE AS $$
 SELECT '00000000-0000-0000-0000-000000000098'::uuid,'Staff Member','Staff','Member',
        'coach',900,true,'2027-01-01'::timestamp WHERE p_page=1
$$;
INSERT INTO public.listing_fixture VALUES
 ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011','Wrong role','sprinter',1000,'00000000-0000-0000-0000-000000000010',false),
 ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000012','Matching own','climber',2000,'00000000-0000-0000-0000-000000000020',false),
 ('00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000013','Matching rider','climber',3000,'00000000-0000-0000-0000-000000000010',false),
 ('00000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000014','Matching expired','climber',4000,'00000000-0000-0000-0000-000000000010',true);
INSERT INTO public.transfer_saved_searches VALUES
 ('00000000-0000-0000-0000-000000000041','00000000-0000-0000-0000-000000000020','transfer_list','{"search":"matching","role":"climber","hide_own":true,"only_active":true}',true),
 ('00000000-0000-0000-0000-000000000042','00000000-0000-0000-0000-000000000020','free_agents','{"search":"free","role":"climber"}',true),
 ('00000000-0000-0000-0000-000000000043','00000000-0000-0000-0000-000000000020','staff','{"search":"staff","role":"coach"}',true),
 ('00000000-0000-0000-0000-000000000044','00000000-0000-0000-0000-000000000020','transfer_list','{}',false);
