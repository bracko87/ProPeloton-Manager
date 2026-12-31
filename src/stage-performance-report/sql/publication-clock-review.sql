-- Review candidate only. No trigger or production wiring.
BEGIN;
CREATE TABLE public.race_stage_report_publication_clock (
 stage_id uuid NOT NULL,
 race_id uuid NOT NULL,
 simulation_run_id uuid NOT NULL,
 published_game_at timestamp without time zone NOT NULL,
 published_real_at timestamptz NOT NULL,
 PRIMARY KEY(stage_id,simulation_run_id)
);
ALTER TABLE public.race_stage_report_publication_clock ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.race_stage_report_publication_clock FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT ON public.race_stage_report_publication_clock TO service_role;
CREATE FUNCTION public.capture_stage_report_publication_clock_v1(p_stage_id uuid,p_race_id uuid,p_run_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE game_now timestamp;
BEGIN
 -- Call only within the authoritative successful publication transaction.
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN false; END IF;
 INSERT INTO public.race_stage_report_publication_clock(stage_id,race_id,simulation_run_id,published_game_at,published_real_at)
 VALUES(p_stage_id,p_race_id,p_run_id,game_now,clock_timestamp())
 ON CONFLICT(stage_id,simulation_run_id) DO NOTHING;
 RETURN FOUND;
END $$;
REVOKE ALL ON FUNCTION public.capture_stage_report_publication_clock_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.capture_stage_report_publication_clock_v1(uuid,uuid,uuid) TO service_role;
COMMIT;
