\set ON_ERROR_STOP on
BEGIN;
CREATE TABLE fixture_riders(id integer PRIMARY KEY);
CREATE TABLE fixture_activity(rider integer REFERENCES fixture_riders(id), day date, source text, gain numeric, focus text, PRIMARY KEY(rider,day));
CREATE TABLE fixture_ledger(timeline integer,rider integer,day date,source text,event_key text,gain numeric,focus text,PRIMARY KEY(timeline,rider,day,source,event_key));
CREATE TABLE fixture_bank(rider integer PRIMARY KEY,gain numeric);
INSERT INTO fixture_riders SELECT generate_series(1,17043);
INSERT INTO fixture_activity SELECT id,'2000-02-09',CASE WHEN id%10=0 THEN 'camp' ELSE 'regular' END,1.25,'general' FROM fixture_riders;
INSERT INTO fixture_bank SELECT id,CASE WHEN id<=17033 THEN 1.25 ELSE 0 END FROM fixture_riders;
INSERT INTO fixture_ledger SELECT 1,rider,day,source,'daily',gain,focus FROM fixture_activity WHERE rider<=17033;
CREATE FUNCTION fixture_apply(p_new boolean) RETURNS integer LANGUAGE plpgsql AS $$
DECLARE a record; n int:=0;
BEGIN
 LOCK TABLE fixture_riders,fixture_bank,fixture_ledger IN SHARE ROW EXCLUSIVE MODE;
 LOCK TABLE fixture_activity IN SHARE MODE;
 IF EXISTS(SELECT FROM fixture_ledger l LEFT JOIN fixture_activity act ON act.rider=l.rider AND act.day=l.day WHERE l.timeline=1 AND (act.rider IS NULL OR act.source IS DISTINCT FROM l.source OR act.gain IS DISTINCT FROM l.gain OR act.focus IS DISTINCT FROM l.focus)) THEN RAISE EXCEPTION 'credit conflict'; END IF;
 FOR a IN SELECT r.* FROM fixture_activity r WHERE r.gain>0 AND (NOT p_new OR NOT EXISTS(SELECT 1 FROM fixture_ledger l WHERE l.timeline=1 AND l.rider=r.rider AND l.day=r.day AND l.source=r.source AND l.event_key='daily' AND l.gain=r.gain AND l.focus=r.focus)) ORDER BY rider,day LOOP
  n:=n+1;
  INSERT INTO fixture_ledger VALUES(1,a.rider,a.day,a.source,'daily',a.gain,a.focus) ON CONFLICT DO NOTHING;
  IF FOUND THEN UPDATE fixture_bank SET gain=gain+a.gain WHERE rider=a.rider;END IF;
 END LOOP;
 RETURN n;
END$$;
DO $$
DECLARE old_n int; new_n int; h1 text;h2 text; b1 text;b2 text;
BEGIN
 old_n:=fixture_apply(false);
 IF old_n<>17043 THEN RAISE EXCEPTION 'old iteration count';END IF;
 SELECT md5(string_agg(to_jsonb(l)::text,',' ORDER BY rider)) INTO h1 FROM fixture_ledger l;
 SELECT md5(string_agg(to_jsonb(b)::text,',' ORDER BY rider)) INTO b1 FROM fixture_bank b;
 DELETE FROM fixture_ledger WHERE rider>17033;
 UPDATE fixture_bank SET gain=0 WHERE rider>17033;
 new_n:=fixture_apply(true);
 IF new_n<>10 THEN RAISE EXCEPTION 'new iteration count';END IF;
 SELECT md5(string_agg(to_jsonb(l)::text,',' ORDER BY rider)) INTO h2 FROM fixture_ledger l;
 SELECT md5(string_agg(to_jsonb(b)::text,',' ORDER BY rider)) INTO b2 FROM fixture_bank b;
 IF h1<>h2 OR b1<>b2 OR fixture_apply(true)<>0 THEN RAISE EXCEPTION 'parity or replay mismatch';END IF;
 UPDATE fixture_ledger SET gain=9 WHERE rider=1;
 BEGIN PERFORM fixture_apply(true);RAISE EXCEPTION 'expected failure absent'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'credit conflict' THEN RAISE;END IF;END;
 UPDATE fixture_ledger SET gain=1.25,focus='wrong' WHERE rider=1;
 BEGIN PERFORM fixture_apply(true);RAISE EXCEPTION 'expected failure absent'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'credit conflict' THEN RAISE;END IF;END;
 RAISE NOTICE 'PASS native exact replay suppression: 17,043 riders, 17,033 known, 10 new; exact ledger/bank parity; zero repeated calls; mismatched gain/focus fail closed';
END$$;
ROLLBACK;
