-- Saved draft riders reserve overlapping dates; staff and assets retain prior rules.
CREATE OR REPLACE FUNCTION public.get_race_preparation_blocked_resources_v1(p_club_id uuid, p_race_id uuid, p_exclude_race_preparation_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(resource_type text, resource_id uuid, asset_key text, asset_slot_key text, blocking_race_preparation_id uuid, blocking_race_id uuid, blocking_race_name text, blocking_start_date date, blocking_end_date date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
with target_race as(
  select r.id,r.start_date::date start_date,
         coalesce(r.end_date::date,r.start_date::date) end_date
  from public.races r
  where r.id=p_race_id
),
overlapping_preps as(
  select rp.id race_preparation_id,rp.race_id,r.name race_name,
         r.start_date::date start_date,
         coalesce(r.end_date::date,r.start_date::date) end_date
  from public.race_preparations rp
  join public.races r on r.id=rp.race_id
  cross join target_race tr
  where rp.club_id=p_club_id
    and rp.id is distinct from p_exclude_race_preparation_id
    and rp.race_id<>p_race_id
    and(
      coalesce(rp.status,'') in ('submitted','locked','sent_to_engine')
      or coalesce(rp.startlist_status,'') in ('submitted','locked','sent_to_engine')
    )
    and r.start_date::date<=tr.end_date
    and coalesce(r.end_date::date,r.start_date::date)>=tr.start_date
),
overlapping_rider_preps as(
  select rp.id race_preparation_id,rp.race_id,r.name race_name,
         case when rp.status='draft' and coalesce(rp.startlist_status,'draft')='draft' then 'reserved' else 'locked' end rider_reservation_state,
         r.start_date::date start_date,
         coalesce(r.end_date::date,r.start_date::date) end_date
  from public.race_preparations rp
  join public.races r on r.id=rp.race_id
  cross join target_race tr
  where rp.club_id=p_club_id
    and r.status in ('scheduled','active')
    and rp.status not in ('cancelled','canceled','missed_startlist')
    and coalesce(rp.startlist_status,'') not in ('cancelled','canceled','missed_startlist')
    and not exists (
      select 1 from public.race_team_entries e
      where e.id=rp.race_team_entry_id
        and e.status in ('withdrawn','missed_startlist')
    )
    and rp.id is distinct from p_exclude_race_preparation_id
    and rp.race_id<>p_race_id
    and(
      coalesce(rp.status,'') in ('draft','submitted','locked','sent_to_engine')
      or coalesce(rp.startlist_status,'') in ('submitted','locked','sent_to_engine')
    )
    and r.start_date::date<=tr.end_date
    and coalesce(r.end_date::date,r.start_date::date)>=tr.start_date
)
-- For rider rows only, the otherwise unused asset_slot_key carries reservation state.
select 'rider'::text,rpr.rider_id,null::text,op.rider_reservation_state,
       op.race_preparation_id,op.race_id,op.race_name,op.start_date,op.end_date
from overlapping_rider_preps op
join public.race_preparation_riders rpr on rpr.race_preparation_id=op.race_preparation_id

union all

select 'staff'::text,rps.staff_id,null::text,op.rider_reservation_state,
       op.race_preparation_id,op.race_id,op.race_name,op.start_date,op.end_date
from overlapping_rider_preps op
join public.race_preparation_staff rps on rps.race_preparation_id=op.race_preparation_id

union all

select 'asset'::text,rpa.asset_id,rpa.asset_key,op.rider_reservation_state,
       op.race_preparation_id,op.race_id,op.race_name,op.start_date,op.end_date
from overlapping_rider_preps op
join public.race_preparation_assets rpa on rpa.race_preparation_id=op.race_preparation_id

union all

select
  'rider'::text,nd.rider_id,null::text,null::text,null::uuid,
  case
    when nd.duty_type='qualification' then h.race_id
    when nd.duty_type='final' then e.final_race_id
    else e.final_race_id
  end,
  nd.label,
  coalesce(nd.duty_start_date,nd.duty_date),
  coalesce(nd.duty_end_date,nd.duty_date)
from public.national_championship_duties nd
join public.national_championship_editions e on e.id=nd.edition_id
left join public.national_championship_heats h on h.id=nd.heat_id
cross join target_race tr
where nd.status='confirmed'
  and coalesce(nd.duty_start_date,nd.duty_date)<=tr.end_date
  and coalesce(nd.duty_end_date,nd.duty_date)>=tr.start_date
  and coalesce(
        case
          when nd.duty_type='qualification' then h.race_id
          when nd.duty_type='final' then e.final_race_id
        end,
        '00000000-0000-0000-0000-000000000000'::uuid
      ) is distinct from p_race_id

union all

select
  'rider'::text,wd.rider_id,null::text,null::text,null::uuid,
  we.race_id,
  wd.label,
  wd.duty_date,
  wd.duty_date
from public.world_road_championship_duties wd
join public.world_road_championship_editions we on we.id=wd.edition_id
cross join target_race tr
where wd.status='confirmed'
  and wd.duty_date<=tr.end_date
  and wd.duty_date>=tr.start_date
  and coalesce(we.race_id,'00000000-0000-0000-0000-000000000000'::uuid)
      is distinct from p_race_id;
$function$;

DO $migration$ DECLARE d text; a text := 'where b.resource_type=''rider'' and b.resource_id=any(v_rider_ids)'; BEGIN SELECT pg_get_functiondef('public.save_race_preparation_draft_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)'::regprocedure) INTO d; IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Reservation guard anchor missing'; END IF; EXECUTE replace(d,a,$guard$where (b.resource_type='rider' and b.resource_id=any(v_rider_ids)) OR (b.resource_type='staff' and b.resource_id=any(v_staff_ids)) OR (b.resource_type='asset' and exists (select 1 from jsonb_array_elements(v_asset_assignments) x where x->>'asset_id'=b.resource_id::text))$guard$); END $migration$;
