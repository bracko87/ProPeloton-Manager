DO $cap$
DECLARE f regprocedure := 'private.registration_v2_review_one(uuid)'::regprocedure;
 d text := pg_get_functiondef(f);
BEGIN
 IF position('cap:=target+target/10;' in d)>0 AND position('pro_cap:=pro_target+pro_target/10;' in d)>0 THEN RETURN; END IF;
 IF md5(d)<>'b5cb9cbd30493eb86506b24e7212c8b6' OR EXISTS(SELECT FROM private.registration_v2_rollout WHERE enabled) OR EXISTS(SELECT FROM public.race_entry_rules WHERE metadata#>>'{registration_v2,version}'='2') THEN RAISE EXCEPTION 'Registration baseline or rollout changed'; END IF;
 EXECUTE replace(d,'target/5;','target/10;');
 IF position('cap:=target+target/10;' in pg_get_functiondef(f))=0 OR position('pro_cap:=pro_target+pro_target/10;' in pg_get_functiondef(f))=0 THEN RAISE EXCEPTION 'Shortlist update failed'; END IF;
END $cap$;