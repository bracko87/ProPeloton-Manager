-- Serialize ordinary race saves and deadline fallback by owner club.
-- Preserve live registration v2 logic and existing function grants.
DO $migration$
DECLARE
  definition text;
  anchor text := '  select count(*) - count(distinct staff_id)';
  guard text := $guard$
  perform pg_advisory_xact_lock(hashtextextended('regular-auto-lineup:' || p_club_id::text,0));
  if exists (
    select 1
    from public.get_race_preparation_blocked_resources_v1(p_club_id,p_race_id,null) b
    where b.resource_type='rider' and b.resource_id=any(v_rider_ids)
  ) then
    raise exception 'One or more selected riders are reserved for an overlapping race';
  end if;

$guard$;
BEGIN
  SELECT pg_get_functiondef('public.save_race_preparation_draft_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)'::regprocedure) INTO definition;
  IF strpos(definition,guard)>0 THEN RETURN; END IF;
  IF strpos(definition,anchor)=0 OR (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>1 THEN
    RAISE EXCEPTION 'Unexpected draft save function; reservation migration stopped';
  END IF;
  EXECUTE replace(definition,anchor,guard || anchor);
END
$migration$;
