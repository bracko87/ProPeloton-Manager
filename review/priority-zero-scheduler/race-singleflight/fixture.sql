CREATE TABLE gate(singleton boolean primary key check(singleton),completed_at timestamptz);
CREATE TABLE actual_checks(id bigint generated always as identity,checked_at timestamptz default clock_timestamp());
CREATE FUNCTION watchdog(p_fail boolean DEFAULT false,p_saturated boolean DEFAULT false) RETURNS text LANGUAGE plpgsql AS $$
DECLARE v_last_completed timestamptz;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_race_survival_singleflight_v1',0)) THEN RETURN 'already_running';END IF;
 SELECT completed_at INTO v_last_completed FROM gate WHERE singleton;
 IF v_last_completed>=pg_postmaster_start_time() AND v_last_completed BETWEEN clock_timestamp()-interval '60 seconds' AND clock_timestamp() THEN RETURN 'coalesced';END IF;
 INSERT INTO actual_checks DEFAULT VALUES;
 PERFORM pg_sleep(0.7);
 IF p_fail THEN RAISE EXCEPTION 'injected scan failure';END IF;
 INSERT INTO gate VALUES(true,case when p_saturated then null else clock_timestamp() end) ON CONFLICT(singleton) DO UPDATE SET completed_at=excluded.completed_at;
 RETURN 'scanned';
END$$;
