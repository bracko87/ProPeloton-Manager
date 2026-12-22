-- Review candidate: preserve watchdog ordering and independent worker schedules.
-- Each global tick is dispatched at most once per guard invocation.
BEGIN;
SET LOCAL lock_timeout='3s';
DO $patch$
DECLARE d text := pg_get_functiondef('public.universal_race_calculation_guard_v1()'::regprocedure); a text := '    v_recovery_needed := v_recovery_needed + 1;'; b text := '    v_runner_kicks := v_runner_kicks + 1;'; c text := '    if v_latest.id is not null and ('; e text := '    if v_latest.id is not null then'; f text := '      v_pass2_kicks := v_pass2_kicks + 1;'; x text;
BEGIN
 IF position('Quarantine exclusion v1' in d)=0 THEN RAISE EXCEPTION 'Missing quarantine protection'; END IF;
 FOREACH x IN ARRAY ARRAY[a,b,c,e,f] LOOP
 IF (length(d)-length(replace(d,x,'')))/length(x)<>1 THEN RAISE EXCEPTION 'Unexpected guard definition'; END IF;
 END LOOP;
 d:=replace(d,a,a||chr(10)||'    if v_runner_kicks = 0 then');
 d:=replace(d,b,b||chr(10)||'    end if;');
 d:=replace(d,c,'    if v_pass1_kicks = 0 and v_latest.id is not null and (');
 d:=replace(d,e,e||chr(10)||'      if v_pass2_kicks = 0 then');
 d:=replace(d,f,f||chr(10)||'      end if;');
 EXECUTE d;
END;
$patch$;
COMMIT;
