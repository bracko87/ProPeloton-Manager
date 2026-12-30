-- Review only; execute in same transaction as candidate functions.
DO $$
DECLARE original text; patched text; anchor text:='PERFORM private.development_v29_produce_training_day();';
BEGIN
 SELECT pg_get_functiondef('public.process_daily_tick()'::regprocedure) INTO original;
 IF (length(original)-length(replace(original,anchor,'')))/length(anchor)<>1 THEN
 RAISE EXCEPTION 'Unexpected daily tick definition; review required'; END IF;
 IF position('private.training_camp_daily_lifecycle_v1()' in original)>0 THEN RAISE EXCEPTION 'Already integrated'; END IF;
 patched:=replace(original,anchor,anchor||E'\n    PERFORM private.training_camp_daily_lifecycle_v1();');
 EXECUTE patched;
END $$;
-- Do not deploy until actual schema and scheduler transaction tests pass.
