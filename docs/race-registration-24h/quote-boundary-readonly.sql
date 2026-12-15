-- Read-only fixture of the exact quote-window expression from the candidate. Does not install or exercise runtime functions.
WITH fixture(name,p_now,p_lock,p_start,p_trusted_finalizer,expected_closed) AS (VALUES
 ('before lock',timestamp '2000-02-29 13:59:59',timestamp '2000-02-29 14:00',timestamp '2000-03-01 14:00',false,false),
 ('at lock manager',timestamp '2000-02-29 14:00',timestamp '2000-02-29 14:00',timestamp '2000-03-01 14:00',false,true),
 ('at lock scheduler',timestamp '2000-02-29 14:00',timestamp '2000-02-29 14:00',timestamp '2000-03-01 14:00',true,false),
 ('after midnight scheduler',timestamp '2000-03-01 00:01',timestamp '2000-02-29 14:00',timestamp '2000-03-01 14:00',true,false),
 ('after midnight manager',timestamp '2000-03-01 00:01',timestamp '2000-02-29 14:00',timestamp '2000-03-01 14:00',false,true),
 ('one second before race scheduler',timestamp '2000-03-01 13:59:59',timestamp '2000-02-29 14:00',timestamp '2000-03-01 14:00',true,false),
 ('at race start scheduler',timestamp '2000-03-01 14:00',timestamp '2000-02-29 14:00',timestamp '2000-03-01 14:00',true,true),
 ('after race start scheduler',timestamp '2000-03-01 14:00:01',timestamp '2000-02-29 14:00',timestamp '2000-03-01 14:00',true,true),
 ('missing clock',NULL::timestamp,timestamp '2000-02-29 14:00',timestamp '2000-03-01 14:00',true,true),
 ('missing lock',timestamp '2000-02-29 14:00',NULL::timestamp,timestamp '2000-03-01 14:00',true,true),
 ('missing race start',timestamp '2000-02-29 14:00',timestamp '2000-02-29 14:00',NULL::timestamp,true,true),
 ('invalid lock',timestamp '2000-02-29 14:00',timestamp '2000-03-01 14:00',timestamp '2000-03-01 14:00',true,true),
 ('early January scheduler',timestamp '2000-01-15 10:00',timestamp '2000-01-15 09:00',timestamp '2000-01-15 12:00',true,false),
 ('month boundary scheduler',timestamp '2000-02-01 00:01',timestamp '2000-01-31 16:00',timestamp '2000-02-01 16:00',true,false)
), checks AS (SELECT name,expected_closed,(CASE
   WHEN p_now IS NULL OR p_lock IS NULL OR p_start IS NULL OR p_lock>=p_start THEN true
   WHEN p_now<p_lock THEN false
   WHEN coalesce(p_trusted_finalizer,false) AND p_now<p_start THEN false
   ELSE true END) AS actual_closed FROM fixture) SELECT *,actual_closed IS NOT DISTINCT FROM expected_closed AS passed FROM checks;
