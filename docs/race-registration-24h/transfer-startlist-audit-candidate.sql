-- Diagnostic candidate only. No DDL, DML, scheduler or production changes.
-- Bind :race_id to a UUID in psql. Does not decide time-boundary or penalty policy.
WITH eligible AS (
 SELECT e.id entry_id, e.race_id, e.club_id,
        COALESCE(e.participating_club_id,e.club_id) squad_id,
        rr.min_riders_per_team minimum_riders
 FROM public.race_team_entries e
 JOIN public.races r ON r.id=e.race_id
 JOIN public.race_entry_rules rr ON rr.race_id=r.id
 WHERE e.race_id=:'race_id'::uuid
   AND r.status='scheduled'
   AND r.category IN ('1.2','2.2','1.1','2.1','1.HC','2.HC','1.Pro','2.Pro','1.UWT','2.UWT')
   AND e.status IN ('accepted','confirmed') AND e.missed_startlist_at IS NULL
   AND NOT EXISTS (SELECT 1 FROM public.race_stage_simulation_runs sr
     JOIN public.race_stages rs ON rs.id=sr.stage_id WHERE rs.race_id=r.id)
), per_rider AS (
 SELECT e.*, pr.rider_id,
   NOT EXISTS (SELECT 1 FROM public.club_riders cr
     WHERE cr.rider_id=pr.rider_id AND cr.club_id=e.squad_id)
   AND EXISTS (SELECT 1 FROM public.rider_transfer_events te
     WHERE te.rider_id=pr.rider_id AND te.event_type='transfer_completed'
     AND te.seller_club_id IN (e.club_id,e.squad_id)
     AND te.created_at>=pr.created_at
     AND te.buyer_club_id<>e.club_id
     AND EXISTS (SELECT 1 FROM public.club_riders current_owner
       WHERE current_owner.rider_id=pr.rider_id AND current_owner.club_id<>e.squad_id))
   AS sold_registered_rider
 FROM eligible e JOIN public.race_participant_riders pr
   ON pr.race_id=e.race_id AND pr.team_id=e.squad_id
), counts AS (
 SELECT entry_id,race_id,club_id,squad_id,minimum_riders,
   count(*) AS registered_riders,
   count(*) FILTER(WHERE sold_registered_rider) AS sold_riders,
   count(*) FILTER(WHERE NOT sold_registered_rider) AS remaining_registered_riders,
   array_agg(rider_id ORDER BY rider_id) FILTER(WHERE sold_registered_rider) AS conflict_rider_ids
 FROM per_rider GROUP BY entry_id,race_id,club_id,squad_id,minimum_riders
)
SELECT *, CASE WHEN remaining_registered_riders>=minimum_riders THEN 'keep_if_other_checks_pass'
               ELSE 'missed_startlist_at_lock' END AS proposed_sporting_outcome
FROM counts WHERE sold_riders>0 ORDER BY club_id;
