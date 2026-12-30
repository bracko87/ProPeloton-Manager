BEGIN;
DO $$
DECLARE i int;n bigint; tid uuid='11111111-1111-1111-1111-111111111111'; before_at timestamp;
BEGIN
 FOR i IN 1..100 LOOP
  IF NOT public.fixture_tick() THEN RAISE EXCEPTION 'clock paused unexpectedly'; END IF;
 END LOOP;
 IF (SELECT count(*) FROM ppm_clock_review.advance_event)<>100 THEN RAISE EXCEPTION 'outbox counts'; END IF;
 IF (SELECT count(*) FROM public.fixture_receipt)<>0 THEN RAISE EXCEPTION 'clock ran workload'; END IF;
 IF public.fixture_drain()<>3 OR public.fixture_drain()<>0 THEN RAISE EXCEPTION 'receipt duplicate or missed boundary'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.fixture_receipt r JOIN ppm_clock_review.advance_event e ON e.id=r.event_id WHERE r.deadline_id='weekly' AND e.new_at='2000-02-09 01:00') THEN RAISE EXCEPTION 'exact week boundary lost'; END IF;
 SELECT game_at INTO before_at FROM public.fixture_clock;
 -- Event + clock commit/rollback together.
 BEGIN PERFORM public.fixture_tick(); RAISE EXCEPTION 'fault'; EXCEPTION WHEN raise_exception THEN NULL; END;
 IF (SELECT game_at FROM public.fixture_clock)<>before_at OR (SELECT count(*) FROM ppm_clock_review.advance_event)<>100 THEN RAISE EXCEPTION 'partial advance'; END IF;
 UPDATE public.fixture_clock SET paused=true;
 IF public.fixture_tick() OR (SELECT game_at FROM public.fixture_clock)<>before_at THEN RAISE EXCEPTION 'pause broken'; END IF;
 SELECT record_advance INTO n FROM ppm_clock_review.record_advance(tid,'2000-02-08 23:58','2000-02-09 00:00');
 IF (SELECT count(*) FROM ppm_clock_review.advance_event)<>100 OR n IS NULL THEN RAISE EXCEPTION 'dedupe failed'; END IF;
 BEGIN PERFORM ppm_clock_review.record_advance(tid,before_at,before_at-interval '1 minute'); RAISE EXCEPTION 'reverse accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM='reverse accepted' THEN RAISE; END IF; END;
 IF has_function_privilege('ppm_clock_review_reader','ppm_clock_review.record_advance(uuid,timestamp,timestamp)','execute') THEN RAISE EXCEPTION 'reader can write'; END IF;
 RAISE NOTICE 'PASS 100 clock ticks, atomic rollback, pause, duplicate event, exact midnight/weekly/tactics boundary, no inline workload, reader/writer separation';
END $$;
ROLLBACK;
