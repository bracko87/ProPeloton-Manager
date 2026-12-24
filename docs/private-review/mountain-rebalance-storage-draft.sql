-- PRIVATE REVIEW ONLY. Not a production migration. No existing table mutations.
-- Claim integration must acquire the existing stage claim lock before choosing a lane.
BEGIN;
CREATE TABLE IF NOT EXISTS public.mountain_rebalance_control_v1 (
 singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
 enabled boolean NOT NULL DEFAULT false,
 activation_game_at timestamp without time zone,
 candidate_source_commit text CHECK (candidate_source_commit ~ '^[0-9a-f]{40}$'),
 CHECK (NOT enabled OR (activation_game_at IS NOT NULL AND candidate_source_commit IS NOT NULL))
);
INSERT INTO public.mountain_rebalance_control_v1(singleton) VALUES(true) ON CONFLICT DO NOTHING;
CREATE TABLE IF NOT EXISTS public.mountain_rebalance_stage_decision_v1 (
 stage_id uuid PRIMARY KEY,
 lane text NOT NULL CHECK (lane IN ('existing_routing','mountain_rebalance_v1')),
 source_commit text,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK ((lane='existing_routing' AND source_commit IS NULL) OR
 (lane='mountain_rebalance_v1' AND source_commit IS NOT NULL AND source_commit ~ '^[0-9a-f]{40}$'))
);
ALTER TABLE public.mountain_rebalance_control_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.mountain_rebalance_stage_decision_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.mountain_rebalance_control_v1, public.mountain_rebalance_stage_decision_v1 FROM PUBLIC, anon, authenticated, service_role;
-- Enforce immutability even for accidental privileged application writes.
CREATE OR REPLACE FUNCTION public.reject_mountain_rebalance_decision_mutation_v1()
RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog AS $function$
BEGIN
 RAISE EXCEPTION 'Stage engine decisions are immutable';
END;
$function$;
REVOKE ALL ON FUNCTION public.reject_mountain_rebalance_decision_mutation_v1() FROM PUBLIC, anon, authenticated, service_role;
DROP TRIGGER IF EXISTS mountain_rebalance_decision_immutable_v1 ON public.mountain_rebalance_stage_decision_v1;
CREATE TRIGGER mountain_rebalance_decision_immutable_v1
BEFORE UPDATE OR DELETE ON public.mountain_rebalance_stage_decision_v1
FOR EACH ROW EXECUTE FUNCTION public.reject_mountain_rebalance_decision_mutation_v1();
-- Internal claim helper: invoke only inside the existing claim transaction,
-- after sporting/startlist checks and before the first simulation run insert.
-- Existing routing is deliberately the only assignable lane until the
-- authoritative history checks and candidate worker deployment are validated.
CREATE OR REPLACE FUNCTION public.reserve_existing_mountain_stage_decision_v1(p_stage_id uuid)
RETURNS public.mountain_rebalance_stage_decision_v1
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $function$
DECLARE v_decision public.mountain_rebalance_stage_decision_v1;
BEGIN
 IF p_stage_id IS NULL THEN RAISE EXCEPTION 'Missing stage identity'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('phase11b_claim:' || p_stage_id::text,0));
 SELECT * INTO v_decision FROM public.mountain_rebalance_stage_decision_v1 WHERE stage_id=p_stage_id;
 IF FOUND THEN RETURN v_decision; END IF;
 INSERT INTO public.mountain_rebalance_stage_decision_v1(stage_id,lane)
 VALUES(p_stage_id,'existing_routing') ON CONFLICT(stage_id) DO NOTHING;
 SELECT * INTO STRICT v_decision FROM public.mountain_rebalance_stage_decision_v1 WHERE stage_id=p_stage_id;
 RETURN v_decision;
END;
$function$;
REVOKE ALL ON FUNCTION public.reserve_existing_mountain_stage_decision_v1(uuid) FROM PUBLIC, anon, authenticated, service_role;
-- Lock expression matches the supplied v2 claim implementation; integration remains pending.
-- Future SECURITY DEFINER claim integration will be the sole writer.
-- No activation, backfill or worker changes in this draft.
ROLLBACK;
