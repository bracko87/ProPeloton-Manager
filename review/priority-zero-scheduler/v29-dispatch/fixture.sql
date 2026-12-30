CREATE TABLE gate(singleton boolean primary key check(singleton),timeline_id integer,due_date date,first_day date,game_at timestamp,completed_at timestamptz);
CREATE TABLE actual_checks(id bigint generated always as identity,game_at timestamp,route text);
CREATE FUNCTION dispatch(p_timeline int,p_due date,p_first_day date,p_at timestamp,p_paused boolean DEFAULT false,p_fail boolean DEFAULT false) RETURNS text LANGUAGE plpgsql AS $$
DECLARE v_route text; v_completed_at timestamptz;
BEGIN
 IF p_paused THEN RETURN 'paused';END IF;
 v_route:=case when p_at>=p_due+time '01:00' then 'settle' else 'daily' end;
 IF v_route='daily' AND p_first_day<p_due THEN
  SELECT completed_at INTO v_completed_at FROM gate WHERE singleton AND timeline_id=p_timeline AND due_date=p_due AND first_day=p_first_day AND game_at::date=p_at::date AND game_at<=p_at;
  IF v_completed_at>=pg_postmaster_start_time() AND v_completed_at BETWEEN clock_timestamp()-interval '120 seconds' AND clock_timestamp() THEN RETURN 'cached';END IF;
 END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('weekly_rider_development',0)) THEN RETURN 'busy';END IF;
 INSERT INTO actual_checks(game_at,route) VALUES(p_at,v_route);
 IF p_fail THEN RAISE EXCEPTION 'injected processing failure';END IF;
 IF v_route='daily' THEN INSERT INTO gate VALUES(true,p_timeline,p_due,p_first_day,p_at,clock_timestamp()) ON CONFLICT(singleton) DO UPDATE SET timeline_id=excluded.timeline_id,due_date=excluded.due_date,first_day=excluded.first_day,game_at=excluded.game_at,completed_at=excluded.completed_at;
 ELSE DELETE FROM gate WHERE singleton;END IF;
 RETURN v_route;
END$$;
DO $$
BEGIN
 IF dispatch(1,'2000-02-16','2000-02-09','2000-02-10 10:00')<>'daily' THEN RAISE EXCEPTION 'initial daily';END IF;
 FOR i IN 1..100 LOOP
  IF dispatch(1,'2000-02-16','2000-02-09','2000-02-10 10:00'::timestamp+make_interval(mins=>i))<>'cached' THEN RAISE EXCEPTION 'cache miss';END IF;
 END LOOP;
 IF (SELECT count(*) FROM actual_checks)<>1 THEN RAISE EXCEPTION 'redundant calls';END IF;
 IF dispatch(1,'2000-02-16','2000-02-09','2000-02-11 00:00')<>'daily' THEN RAISE EXCEPTION 'midnight';END IF;
 IF dispatch(2,'2000-02-16','2000-02-09','2000-02-11 00:00')<>'daily' THEN RAISE EXCEPTION 'timeline switch';END IF;
 IF dispatch(2,'2000-02-16','2000-02-10','2000-02-11 00:00')<>'daily' THEN RAISE EXCEPTION 'handoff switch';END IF;
 IF dispatch(2,'2000-02-16','2000-02-10','2000-02-16 00:59')<>'daily' THEN RAISE EXCEPTION 'pre-settlement';END IF;
 IF dispatch(2,'2000-02-16','2000-02-10','2000-02-16 01:00')<>'settle' THEN RAISE EXCEPTION 'settlement skipped';END IF;
 IF (SELECT count(*) FROM gate)<>0 THEN RAISE EXCEPTION 'marker survives settlement';END IF;
 RAISE NOTICE 'PASS native 100 synthetic clock advances, day/timeline/handoff changes bypass, Wednesday 01:00 settlement bypass';
END$$;
