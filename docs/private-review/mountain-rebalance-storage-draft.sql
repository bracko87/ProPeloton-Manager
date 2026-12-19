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
-- Future SECURITY DEFINER claim integration will be the sole writer.
-- No activation, backfill, triggers or worker changes in this draft.
ROLLBACK;
