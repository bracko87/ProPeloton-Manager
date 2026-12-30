-- REVIEW only; no public API or production triggers are installed.
BEGIN;
CREATE SCHEMA ppm_clock_review;
REVOKE ALL ON SCHEMA ppm_clock_review FROM PUBLIC;
CREATE ROLE ppm_clock_review_writer NOLOGIN;
CREATE ROLE ppm_clock_review_reader NOLOGIN;
CREATE TABLE ppm_clock_review.advance_event (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 timeline uuid NOT NULL,
 old_at timestamp NOT NULL,
 new_at timestamp NOT NULL,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK(new_at>old_at AND new_at<=old_at+interval '60 minutes'),
 UNIQUE(timeline,old_at,new_at)
);
ALTER TABLE ppm_clock_review.advance_event ENABLE ROW LEVEL SECURITY;
-- Append-only; a long drain never takes a row lock that can block a new event.
CREATE FUNCTION ppm_clock_review.record_advance(p_timeline uuid,p_old timestamp,p_new timestamp)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_clock_review,pg_temp AS $$
DECLARE v_id bigint;
BEGIN
 IF p_timeline IS NULL OR p_old IS NULL OR p_new IS NULL OR p_new<=p_old OR p_new>p_old+interval '60 minutes' THEN
  RAISE EXCEPTION 'Invalid canonical clock advance';
 END IF;
 INSERT INTO advance_event(timeline,old_at,new_at)
 VALUES(p_timeline,p_old,p_new)
 ON CONFLICT(timeline,old_at,new_at) DO NOTHING RETURNING id INTO v_id;
 IF v_id IS NULL THEN SELECT id INTO STRICT v_id FROM advance_event WHERE timeline=p_timeline AND old_at=p_old AND new_at=p_new; END IF;
 RETURN v_id;
END $$;
CREATE FUNCTION ppm_clock_review.read_after(p_timeline uuid,p_cursor bigint,p_limit integer DEFAULT 100)
RETURNS TABLE(event_id bigint,old_at timestamp,new_at timestamp)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_clock_review,pg_temp AS $$
BEGIN
 IF p_timeline IS NULL OR p_cursor IS NULL OR p_cursor<0 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'Invalid read bounds'; END IF;
 RETURN QUERY SELECT e.id,e.old_at,e.new_at FROM advance_event e WHERE e.timeline=p_timeline AND e.id>p_cursor ORDER BY e.id LIMIT p_limit;
END $$;
CREATE INDEX ON ppm_clock_review.advance_event(timeline,id);
-- Half-open interval: includes exact deadline, not already reached starting point.
CREATE FUNCTION ppm_clock_review.crossed(p_old timestamp,p_new timestamp,p_due timestamp)
RETURNS boolean LANGUAGE sql IMMUTABLE STRICT SET search_path=pg_catalog AS $$
 SELECT p_old<p_due AND p_due<=p_new;
$$;
REVOKE ALL ON ALL TABLES IN SCHEMA ppm_clock_review FROM PUBLIC;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA ppm_clock_review FROM PUBLIC;
GRANT USAGE ON SCHEMA ppm_clock_review TO ppm_clock_review_writer,ppm_clock_review_reader;
GRANT EXECUTE ON FUNCTION ppm_clock_review.record_advance(uuid,timestamp,timestamp) TO ppm_clock_review_writer;
GRANT EXECUTE ON FUNCTION ppm_clock_review.read_after(uuid,bigint,integer),ppm_clock_review.crossed(timestamp,timestamp,timestamp) TO ppm_clock_review_reader;
COMMIT;
