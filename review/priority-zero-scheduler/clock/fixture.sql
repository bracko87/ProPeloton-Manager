-- Standalone fixture, NOT actual game_state. Record and advance in one transaction.
CREATE TABLE public.fixture_clock(timeline uuid PRIMARY KEY, game_at timestamp NOT NULL, paused boolean NOT NULL DEFAULT false);
INSERT INTO public.fixture_clock VALUES('11111111-1111-1111-1111-111111111111','2000-02-08 23:58',false);
CREATE FUNCTION public.fixture_tick(p_minutes integer DEFAULT 2) RETURNS boolean LANGUAGE plpgsql AS $$
DECLARE s public.fixture_clock%ROWTYPE;
BEGIN
 SELECT * INTO STRICT s FROM public.fixture_clock FOR UPDATE;
 IF s.paused THEN RETURN false; END IF;
 PERFORM ppm_clock_review.record_advance(s.timeline,s.game_at,s.game_at+make_interval(mins=>p_minutes));
 UPDATE public.fixture_clock SET game_at=s.game_at+make_interval(mins=>p_minutes) WHERE timeline=s.timeline;
 RETURN true;
END $$;
CREATE TABLE public.fixture_deadline(id text PRIMARY KEY, due timestamp);
INSERT INTO public.fixture_deadline VALUES
 ('midnight','2000-02-09 00:00'),('weekly','2000-02-09 01:00'),('tactics','2000-02-09 01:02'),('race','2000-02-09 04:00');
-- Separate worker receipts. No work performed by clock, proof-of-contract only.
CREATE TABLE public.fixture_receipt(timeline uuid NOT NULL, deadline_id text NOT NULL, event_id bigint NOT NULL, PRIMARY KEY(timeline,deadline_id));
CREATE FUNCTION public.fixture_drain() RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE n bigint; v_timeline uuid='11111111-1111-1111-1111-111111111111';
BEGIN
 INSERT INTO public.fixture_receipt
 SELECT v_timeline,d.id,e.event_id FROM ppm_clock_review.read_after(v_timeline,0,100) e
 JOIN public.fixture_deadline d ON ppm_clock_review.crossed(e.old_at,e.new_at,d.due)
 ON CONFLICT DO NOTHING;
 GET DIAGNOSTICS n=ROW_COUNT;RETURN n;
END $$;
