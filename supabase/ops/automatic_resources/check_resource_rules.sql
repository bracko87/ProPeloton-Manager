-- Predicate tests using fixture data only. No finalizer or inventory write is called.
with ids as materialized (
select c.id, c.is_ai, private.ppm_automatic_resources_eligible_v1(c.id) eligible from public.clubs c where c.is_active and c.deleted_at is null
), samples as (
select id, id owner_id, case when is_ai then 'ai' else 'controlled' end grp, true protect from ids where eligible
union all
select id, id, 'ordinary', false from (select id from ids where not eligible and not is_ai order by id limit 5) z
union all
select id, (select id from ids where eligible and not is_ai order by id limit 1), 'shared_owner', false from (select id from ids where not eligible and not is_ai order by id limit 5) z
), fixture_states as (
select id team_id, id rider_id, id stage_id from samples
), fixtures as (
select s.*, id stage_uuid,id rider_uuid,gate, kind, supply_key, jsonb_build_object('sportingTeamId',id,'teamId',owner_id,'supplyKey',supply_key) resource,
jsonb_build_object('resourceId','test','teamId',owner_id,'resourceType',kind) item
from samples s cross join (values(true),(false)) g(gate)
cross join (values('equipment',null),('asset',null),('supply','bidons_water_bottles'),('supply','energy_gels'),('supply','nutrition_packs'),('supply','race_jersey_complete'),('supply','rain_jackets'),('supply','unrelated_key')) a(kind,supply_key)
), inputs as (
select *,jsonb_build_object('preparation',jsonb_build_object(
case kind when 'equipment' then 'equipment' when 'asset' then 'assets' else 'raceSupplies' end,jsonb_build_object('test',resource))) snap
from fixtures
), results as (
select *, gate and protect want,
(gate and (
          item->>'resourceType' in ('equipment','asset')
          and private.ppm_automatic_resources_eligible_v1(coalesce(
            nullif(snap #>> array['preparation',
              case item->>'resourceType' when 'asset' then 'assets' else 'equipment' end,
              item->>'resourceId','sportingTeamId'],'')::uuid,
            nullif(item->>'sportingTeamId','')::uuid,
            nullif(item->>'teamId','')::uuid
          ))
        )) exempt_wear,
(gate
        and private.ppm_unlimited_race_supply_v1(
          coalesce(
            nullif(snap #>> array['preparation','raceSupplies',item->>'resourceId','sportingTeamId'],'')::uuid,
            nullif(item->>'sportingTeamId','')::uuid,
            nullif(item->>'teamId','')::uuid
          ),
          snap #>> array['preparation','raceSupplies',item->>'resourceId','supplyKey']
        )) exempt_supply,
(gate and private.ppm_automatic_resources_eligible_v1(coalesce(
          nullif(resource->>'sportingTeamId','')::uuid, owner_id
        ))) exempt_compat,
(gate and private.ppm_automatic_resources_eligible_v1(coalesce(
          (select rs.team_id from fixture_states rs
           where rs.stage_id = stage_uuid and rs.rider_id = rider_uuid
           order by rs.team_id limit 1), owner_id
        ))) exempt_damage
from inputs
)
select grp,gate,count(distinct id) clubs,
count(*) filter(where kind in ('equipment','asset') and exempt_wear is distinct from want) wear_errors,
count(*) filter(where kind='supply' and exempt_supply is distinct from (want and supply_key<>'unrelated_key')) supply_errors,
count(*) filter(where kind='equipment' and exempt_compat is distinct from want) compat_errors,
count(*) filter(where kind='equipment' and exempt_damage is distinct from want) damage_errors
from results group by grp,gate order by grp,gate;
