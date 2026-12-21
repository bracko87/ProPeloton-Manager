-- Release candidate for review. Requires private resource helpers already installed.
-- Apply in a transaction before a separately authorized deployment and activation.
-- A generated draft is empty only when unsaved with no explicit resource assignments.
-- Keep saved plans, national teams and shared inventory belonging to other riders intact.
begin;
-- Apply only to the matching ProPeloton database with automatic resources disabled.
-- No activation, backfill, inventory reset or reprocessing of race results.
set local lock_timeout = '3s';
do $patch$
declare
  spec record;
  edit record;
  src text;
  src_hash text;
  num integer;
begin
  perform 1 from private.ppm_automatic_resource_activation_v1
    where singleton is true and enabled is false and activation_game_ts is null for update;
  if not found then raise exception 'Expected inactive resource switch'; end if;

  for spec in select * from (values
    (5, 'private.ppm_stage_preparation_modifiers_v1(uuid)'::regprocedure, 'eeb0efdf99587ded966be8372a0c53af'),
    (1, 'public.race_engine_get_stage_phase9_inputs_v1(uuid)'::regprocedure, 'e73ee0b68e99f4042406ba710c8f14d0'),
    (0, 'public.race_engine_apply_stage_equipment_asset_wear_v1(uuid,boolean)'::regprocedure, '1954948b75eea820ce89432d8199a3ad'),
    (4, 'public.race_engine_apply_missing_stage_equipment_wear_v2(uuid)'::regprocedure, 'e8084026e006b4841fd1e87a4b2f2c0e'),
    (3, 'public.race_engine_apply_incident_equipment_damage_v1(uuid,uuid,boolean,text)'::regprocedure, '81da627108a96151be5c30303d97e4c1'),
    (6, 'public.universal_race_stage_apply_phase9_supplies_v1(uuid)'::regprocedure, '29f09a6e64d92f483c5c7d897bdbfa22'),
    (2, 'public.universal_race_stage_apply_phase9_supplies_exact_v1(uuid)'::regprocedure, 'b0cf55cda178b9a2eaebe58abb2e4d47')
  ) as f(idx, fn, expected_hash) order by case idx when 5 then -1 else idx end
  loop
    select pg_get_functiondef(p.oid), md5(p.prosrc) into strict src, src_hash
      from pg_catalog.pg_proc p where p.oid = spec.fn;
    if src_hash <> spec.expected_hash then
      raise exception 'Function changed since review: %', spec.fn;
    end if;
    src := replace(src, chr(13), '');
    for edit in select * from (values
      (0, 1, $old$    select count(*)::integer
    into v_universal_candidate_count$old$, $new$    -- Filter only this local copy. Preserve the original manifest and item order.
    if private.ppm_automatic_stage_resources_enabled_v1(v_stage_id) then
      select coalesce(jsonb_agg(u.item order by u.ord), '[]'::jsonb)
        into v_resource_updates
      from public.race_stage_simulation_runs r
      cross join lateral jsonb_array_elements(v_resource_updates) with ordinality u(item,ord)
      where r.id = p_simulation_run_id
        and not coalesce((
          u.item->>'resourceType' in ('equipment','asset')
          and private.ppm_automatic_resources_eligible_v1(coalesce(
            nullif(r.input_snapshot_json #>> array['preparation',
              case u.item->>'resourceType' when 'asset' then 'assets' else 'equipment' end,
              u.item->>'resourceId','sportingTeamId'],'')::uuid,
            nullif(u.item->>'sportingTeamId','')::uuid,
            nullif(u.item->>'teamId','')::uuid
          ))
        ),false);
    end if;

    select count(*)::integer
    into v_universal_candidate_count$new$),
      (0, 1, $old$  where rsp.stage_id = v_stage_id$old$, $new$  where rsp.stage_id = v_stage_id
      and not (private.ppm_automatic_stage_resources_enabled_v1(v_stage_id)
        and private.ppm_automatic_resources_eligible_v1(coalesce(
          nullif(row_to_json(rp)::jsonb->>'participating_club_id','')::uuid,
          nullif(row_to_json(rp)::jsonb #>> '{metadata,participating_club_id}','')::uuid,
          resolved.club_id
        )))$new$),
      (0, 1, $old$    where rp_json.rpj->>'race_id' = v_race_id::text$old$, $new$    where rp_json.rpj->>'race_id' = v_race_id::text
      and not (private.ppm_automatic_stage_resources_enabled_v1(v_stage_id)
        and private.ppm_automatic_resources_eligible_v1(coalesce(
          nullif(rp_json.rpj->>'participating_club_id','')::uuid,
          nullif(rp_json.rpj #>> '{metadata,participating_club_id}','')::uuid,
          resolved.club_id
        )))$new$),
      (1, 1, $old$        and exists (
            select 1
            from public.clubs c
            where c.id=source.team_id
            and c.is_ai is true
        )
        and private.ppm_automatic_resources_eligible_v1($old$, $new$        and private.ppm_automatic_resources_eligible_v1($new$),
      (1, 2, $old$    join public.clubs club
        on club.id = team.team_id
       and club.is_ai is true

    join public.race_stages stage$old$, $new$    join public.race_stages stage$new$),
      (1, 1, $old$when preset.id is not null then rider.requested_source$old$, $new$when preset.id is not null and rider.stage_plan_id is null then 'automatic_stage_equipment'
      when preset.id is not null then rider.requested_source$new$),
      (1, 1, $old$where rsp.stage_id = p_stage_id$old$, $new$where rsp.stage_id = p_stage_id
    and not (
      private.ppm_automatic_stage_resources_enabled_v1(p_stage_id)
      and private.ppm_automatic_resources_eligible_v1(coalesce(rp.participating_club_id,rp.club_id))
      and (rsp.status = 'draft' and rsp.last_saved_at is null
          and rsp.metadata->>'created_by_submit_rpc' = 'true'
          and coalesce(rsp.metadata->>'premium_automation_prefilled','false') <> 'true'
          and coalesce(rsp.metadata->>'u23_automation_managed','false') <> 'true'
          and coalesce(rsp.rider_equipment_json,'{}'::jsonb) = '{}'::jsonb
          and coalesce(rsp.rider_supplies_json,'{}'::jsonb) = '{}'::jsonb
          and not exists (select from public.race_stage_plan_supplies x where x.race_stage_plan_id=rsp.id)
          and not exists (select from public.race_stage_plan_assets x where x.race_stage_plan_id=rsp.id)
          and not exists (select from public.race_stage_plan_riders x where x.race_stage_plan_id=rsp.id and x.equipment_setup_id is not null)
          and not exists (select from public.race_preparation_assets x where x.race_preparation_id=rp.id)) is true
    )$new$),
      (2, 2, $old$where item ->> 'resourceType' = 'supply'$old$, $new$where item ->> 'resourceType' = 'supply'
      and not coalesce((private.ppm_automatic_stage_resources_enabled_v1(v_run.stage_id)
        and private.ppm_unlimited_race_supply_v1(
          coalesce(
            nullif(v_run.input_snapshot_json #>> array['preparation','raceSupplies',item->>'resourceId','sportingTeamId'],'')::uuid,
            nullif(item->>'sportingTeamId','')::uuid,
            nullif(item->>'teamId','')::uuid
          ),
          v_run.input_snapshot_json #>> array['preparation','raceSupplies',item->>'resourceId','supplyKey']
        )),false)$new$),
      (3, 1, $old$where o.stage_id = p_stage_id$old$, $new$where o.stage_id = p_stage_id
      and not (private.ppm_automatic_stage_resources_enabled_v1(p_stage_id)
        and private.ppm_automatic_resources_eligible_v1(coalesce(
          (select rs.team_id from public.race_stage_rider_states rs
           where rs.stage_id = o.stage_id and rs.rider_id = o.rider_id
           order by rs.team_id limit 1), o.club_id
        )))$new$),
      (4, 1, $old$and not coalesce(c.is_ai,false)$old$, $new$and not coalesce(c.is_ai,false)
      and not (private.ppm_automatic_stage_resources_enabled_v1(v_stage_id)
        and private.ppm_automatic_resources_eligible_v1(coalesce(
          nullif(v_entry.value->>'sportingTeamId','')::uuid, cei.club_id
        )))$new$),
      (5, 1, $old$JOIN public.clubs c ON c.id=o.team_id
    WHERE c.is_ai IS TRUE
      AND o.preparation_id IS NULL$old$, $new$WHERE (o.preparation_id IS NULL OR (
        coalesce(o.race_support,0)=0 and coalesce(o.fatigue_control,0)=0
        and coalesce(o.recovery_support,0)=0 and coalesce(o.health_protection,0)=0
        and coalesce(o.mechanical_reliability,0)=0
        and exists (
          select 1 from public.race_stage_plans draft
          where draft.stage_id=p_stage_id and draft.race_preparation_id=o.preparation_id
        )
      ))$new$),
      (5, 1, $old$    o.preparation_applied,$old$, $new$    true as preparation_applied,$new$),
      (5, 1, $old$WHERE sp.stage_id=p_stage_id$old$, $new$WHERE sp.stage_id=p_stage_id
            AND NOT ((sp.status = 'draft' and sp.last_saved_at is null
          and sp.metadata->>'created_by_submit_rpc' = 'true'
          and coalesce(sp.metadata->>'premium_automation_prefilled','false') <> 'true'
          and coalesce(sp.metadata->>'u23_automation_managed','false') <> 'true'
          and coalesce(sp.rider_equipment_json,'{}'::jsonb) = '{}'::jsonb
          and coalesce(sp.rider_supplies_json,'{}'::jsonb) = '{}'::jsonb
          and not exists (select from public.race_stage_plan_supplies x where x.race_stage_plan_id=sp.id)
          and not exists (select from public.race_stage_plan_assets x where x.race_stage_plan_id=sp.id)
          and not exists (select from public.race_stage_plan_riders x where x.race_stage_plan_id=sp.id and x.equipment_setup_id is not null)
          and not exists (select from public.race_preparation_assets x where x.race_preparation_id=rp.id)) is true)$new$),
      (5, 1, $old$SELECT DISTINCT o.team_id,o.race_id$old$, $new$SELECT DISTINCT o.team_id,o.race_id,o.preparation_id$new$),
      (5, 1, $old$        e.team_id,
$old$, $new$        e.team_id,e.preparation_id,
$new$),
      (5, 1, $old$        v.team_id,$old$, $new$        v.team_id,v.preparation_id,$new$),
      (5, 1, $old$WHERE o.preparation_id IS NOT NULL
   OR NOT EXISTS ($old$, $new$WHERE NOT EXISTS ($new$),
      (5, 1, $old$WHERE a.team_id=o.team_id$old$, $new$WHERE a.team_id=o.team_id AND a.preparation_id IS NOT DISTINCT FROM o.preparation_id$new$),
      (5, 1, $old$WHERE o.preparation_id IS NULL;$old$, $new$ AND a.preparation_id IS NOT DISTINCT FROM o.preparation_id;$new$),
      (6, 1, $old$    v_source_resource_id := coalesce(v_item ->> 'resourceId', '');$old$, $new$    -- Leave exempt rows intact for the exact applier. Avoid reserving a spare unit.
    if v_item->>'resourceType' = 'supply'
        and private.ppm_automatic_stage_resources_enabled_v1(v_run.stage_id)
        and private.ppm_unlimited_race_supply_v1(
          coalesce(
            nullif(v_original_input #>> array['preparation','raceSupplies',v_item->>'resourceId','sportingTeamId'],'')::uuid,
            nullif(v_item->>'sportingTeamId','')::uuid,
            nullif(v_item->>'teamId','')::uuid
          ),
          v_original_input #>> array['preparation','raceSupplies',v_item->>'resourceId','supplyKey']
        ) then
      v_updates := v_updates || jsonb_build_array(v_item);
      continue;
    end if;
    v_source_resource_id := coalesce(v_item ->> 'resourceId', '');$new$)
    ) as edits(idx, expected, needle, replacement)
    where edits.idx=spec.idx
    loop
      num := (length(src)-length(replace(src,edit.needle,'')))/length(edit.needle);
      if num <> edit.expected then
        raise exception 'Unexpected match count for %: %',spec.fn,num;
      end if;
      src := replace(src,edit.needle,edit.replacement);
    end loop;

    execute src;
  end loop;
end
$patch$;
commit;
