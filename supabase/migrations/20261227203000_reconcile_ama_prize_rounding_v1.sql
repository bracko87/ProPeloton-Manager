-- Ensure final AMA awards exactly equal the race's configured prize fund.
begin;

CREATE OR REPLACE FUNCTION public.generate_race_prize_awards_v1(p_race_id uuid, p_after_stage_id uuid DEFAULT NULL::uuid, p_is_final boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rules public.race_entry_rules;
  v_category public.race_category_rules;
  v_stage_id uuid;
  v_stage_count integer;
  v_inserted integer := 0;
  v_rows integer := 0;
  v_total_awarded bigint := 0;
  v_award_count integer := 0;
  v_balance_delta bigint := 0;
  v_balance_award_id uuid;
begin
  if exists (
    select 1 from public.races r
    where r.id=p_race_id
      and coalesce((r.metadata->>'world_road_championship')::boolean,false)=true
  ) then
    delete from public.race_prize_awards
    where race_id=p_race_id and status='pending';
    return jsonb_build_object(
      'race_id',p_race_id,
      'world_road_championship',true,
      'prestige_only',true,
      'prize_fund_cash',0,
      'affected_rows',0
    );
  end if;

  select *
  into v_rules
  from public.race_entry_rules
  where race_id = p_race_id;

  if v_rules.race_id is null then
    raise exception 'race_entry_rules missing for race %', p_race_id;
  end if;

  select *
  into v_category
  from public.race_category_rules
  where race_class_code = v_rules.race_class_code;

  if p_after_stage_id is not null then
    v_stage_id := p_after_stage_id;
  else
    select rs.id
    into v_stage_id
    from public.race_stages rs
    where rs.race_id = p_race_id
    order by rs.stage_number desc nulls last
    limit 1;
  end if;

  select greatest(1, count(*))::integer
  into v_stage_count
  from public.race_stages
  where race_id = p_race_id;

  -- Never delete already-paid awards. Current-stage pending rows may be
  -- refreshed before payment; final-stage generation upserts the final
  -- classifications and all stage rows while preserving paid history.
  if not p_is_final then
    delete from public.race_prize_awards
    where race_id = p_race_id
      and stage_id = v_stage_id
      and bucket_key in ('stage_finish', 'oneday_finish')
      and status = 'pending';
  end if;

  -- Stage races: generate stage-finish prizes.
  -- If final=true, rebuild stage-finish prizes for ALL stages.
  -- If final=false, generate only selected stage.
  if v_category.race_format = 'stage_race' then
    insert into public.race_prize_awards (
      race_id,
      stage_id,
      bucket_key,
      source_type,
      classification_type,
      rank,
      recipient_type,
      rider_id,
      team_id,
      display_name_snapshot,
      team_name_snapshot,
      amount_cash,
      metadata
    )
    select
      p_race_id,
      rsr.stage_id,
      'stage_finish',
      'stage_result',
      null,
      rsr.rank,
      'team',
      rsr.rider_id,
      rsr.team_id,
      rsr.rider_name_snapshot,
      rsr.team_name_snapshot,
      round(
        (
          v_rules.prize_fund_cash
          * (rpbr.bucket_share_percent / 100.0)
          / v_stage_count
          * (((rpbr.rank_distribution_percent ->> ((rsr.rank - 1)::integer))::numeric) / 100.0)
        )
      )::bigint,
      jsonb_build_object(
        'stage_id', rsr.stage_id,
        'stage_pool_count', v_stage_count
      )
    from public.race_stage_results rsr
    join public.race_prize_bucket_rules rpbr
      on rpbr.race_class_code = v_rules.race_class_code
     and rpbr.bucket_key = 'stage_finish'
    where rsr.race_id = p_race_id
      and (p_is_final = true or rsr.stage_id = v_stage_id)
      and rsr.rank between 1 and rpbr.top_n
      and rsr.team_id is not null
    on conflict on constraint race_prize_awards_unique_source do update set
      amount_cash = excluded.amount_cash,
      display_name_snapshot = excluded.display_name_snapshot,
      team_name_snapshot = excluded.team_name_snapshot,
      metadata = excluded.metadata
      where race_prize_awards.status = 'pending';

    get diagnostics v_rows = row_count;
    v_inserted := v_inserted + v_rows;
  end if;

  -- One-day races: generate race finish prizes.
  if v_category.race_format = 'one_day' and v_stage_id is not null then
    insert into public.race_prize_awards (
      race_id,
      stage_id,
      bucket_key,
      source_type,
      classification_type,
      rank,
      recipient_type,
      rider_id,
      team_id,
      display_name_snapshot,
      team_name_snapshot,
      amount_cash,
      metadata
    )
    select
      p_race_id,
      v_stage_id,
      'oneday_finish',
      'race_result',
      null,
      rsr.rank,
      'team',
      rsr.rider_id,
      rsr.team_id,
      rsr.rider_name_snapshot,
      rsr.team_name_snapshot,
      round(
        (
          v_rules.prize_fund_cash
          * (
              rpbr.bucket_share_percent
              + case when v_rules.race_class_code = '1.AMA' and not exists (
                  select 1 from public.race_classification_standings cs
                  where cs.race_id = p_race_id
                    and cs.after_stage_id = v_stage_id
                    and cs.classification_type::text = 'mountain'
                    and cs.entity_type::text = 'rider'
                ) then 10 else 0 end
              + case when v_rules.race_class_code = '1.AMA' and not exists (
                  select 1 from public.race_classification_standings cs
                  where cs.race_id = p_race_id
                    and cs.after_stage_id = v_stage_id
                    and cs.classification_type::text = 'points'
                    and cs.entity_type::text = 'rider'
                ) then 5 else 0 end
            ) / 100.0
          * (((rpbr.rank_distribution_percent ->> ((rsr.rank - 1)::integer))::numeric) / 100.0)
        )
      )::bigint,
      jsonb_build_object('stage_id', v_stage_id)
    from public.race_stage_results rsr
    join public.race_prize_bucket_rules rpbr
      on rpbr.race_class_code = v_rules.race_class_code
     and rpbr.bucket_key = 'oneday_finish'
    where rsr.race_id = p_race_id
      and rsr.stage_id = v_stage_id
      and rsr.rank between 1 and rpbr.top_n
      and rsr.team_id is not null
    on conflict on constraint race_prize_awards_unique_source do update set
      amount_cash = excluded.amount_cash,
      display_name_snapshot = excluded.display_name_snapshot,
      team_name_snapshot = excluded.team_name_snapshot,
      metadata = excluded.metadata
      where race_prize_awards.status = 'pending';

    get diagnostics v_rows = row_count;
    v_inserted := v_inserted + v_rows;
  end if;

  if p_is_final and v_stage_id is not null then
    -- Final GC.
    insert into public.race_prize_awards (
      race_id, stage_id, bucket_key, source_type, classification_type, rank,
      recipient_type, rider_id, team_id, display_name_snapshot, team_name_snapshot,
      amount_cash, metadata
    )
    select
      p_race_id,
      v_stage_id,
      'final_gc',
      'final_classification',
      'general',
      rcs.rank,
      'team',
      rcs.rider_id,
      rcs.team_id,
      rcs.display_name_snapshot,
      rcs.team_name_snapshot,
      round(
        v_rules.prize_fund_cash
        * (rpbr.bucket_share_percent / 100.0)
        * (((rpbr.rank_distribution_percent ->> ((rcs.rank - 1)::integer))::numeric) / 100.0)
      )::bigint,
      '{}'::jsonb
    from public.race_classification_standings rcs
    join public.race_prize_bucket_rules rpbr
      on rpbr.race_class_code = v_rules.race_class_code
     and rpbr.bucket_key = 'final_gc'
    where v_category.race_format = 'stage_race'
      and rcs.race_id = p_race_id
      and rcs.after_stage_id = v_stage_id
      and rcs.classification_type::text = 'general'
      and rcs.entity_type::text = 'rider'
      and rcs.rank between 1 and rpbr.top_n
      and rcs.team_id is not null
    on conflict on constraint race_prize_awards_unique_source do update set
      amount_cash = excluded.amount_cash,
      display_name_snapshot = excluded.display_name_snapshot,
      team_name_snapshot = excluded.team_name_snapshot
      where race_prize_awards.status = 'pending';

    get diagnostics v_rows = row_count;
    v_inserted := v_inserted + v_rows;

    -- Final points / mountain / young.
    insert into public.race_prize_awards (
      race_id, stage_id, bucket_key, source_type, classification_type, rank,
      recipient_type, rider_id, team_id, display_name_snapshot, team_name_snapshot,
      amount_cash, metadata
    )
    select
      p_race_id,
      v_stage_id,
      case rcs.classification_type::text
        when 'points' then 'final_points'
        when 'mountain' then 'final_mountain'
        when 'young' then 'final_young'
      end,
      'final_classification',
      rcs.classification_type::text,
      rcs.rank,
      'team',
      rcs.rider_id,
      rcs.team_id,
      rcs.display_name_snapshot,
      rcs.team_name_snapshot,
      round(
        v_rules.prize_fund_cash
        * (rpbr.bucket_share_percent / 100.0)
        * (((rpbr.rank_distribution_percent ->> ((rcs.rank - 1)::integer))::numeric) / 100.0)
      )::bigint,
      '{}'::jsonb
    from public.race_classification_standings rcs
    join public.race_prize_bucket_rules rpbr
      on rpbr.race_class_code = v_rules.race_class_code
     and rpbr.bucket_key = case rcs.classification_type::text
        when 'points' then 'final_points'
        when 'mountain' then 'final_mountain'
        when 'young' then 'final_young'
      end
    where (v_category.race_format = 'stage_race' or v_rules.race_class_code = '1.AMA')
      and rcs.race_id = p_race_id
      and rcs.after_stage_id = v_stage_id
      and rcs.classification_type::text in ('points', 'mountain', 'young')
      and rcs.entity_type::text = 'rider'
      and rcs.rank between 1 and rpbr.top_n
      and rcs.team_id is not null
    on conflict on constraint race_prize_awards_unique_source do update set
      amount_cash = excluded.amount_cash,
      display_name_snapshot = excluded.display_name_snapshot,
      team_name_snapshot = excluded.team_name_snapshot
      where race_prize_awards.status = 'pending';

    get diagnostics v_rows = row_count;
    v_inserted := v_inserted + v_rows;

    -- Final team classification.
    insert into public.race_prize_awards (
      race_id, stage_id, bucket_key, source_type, classification_type, rank,
      recipient_type, rider_id, team_id, display_name_snapshot, team_name_snapshot,
      amount_cash, metadata
    )
    select
      p_race_id,
      v_stage_id,
      case when v_category.race_format = 'stage_race' then 'final_team' else 'oneday_team' end,
      case when v_category.race_format = 'stage_race' then 'final_classification' else 'race_team_result' end,
      'team',
      rcs.rank,
      'team',
      null,
      rcs.team_id,
      rcs.display_name_snapshot,
      rcs.team_name_snapshot,
      round(
        v_rules.prize_fund_cash
        * (rpbr.bucket_share_percent / 100.0)
        * (((rpbr.rank_distribution_percent ->> ((rcs.rank - 1)::integer))::numeric) / 100.0)
      )::bigint,
      '{}'::jsonb
    from public.race_classification_standings rcs
    join public.race_prize_bucket_rules rpbr
      on rpbr.race_class_code = v_rules.race_class_code
     and rpbr.bucket_key = case when v_category.race_format = 'stage_race' then 'final_team' else 'oneday_team' end
    where rcs.race_id = p_race_id
      and rcs.after_stage_id = v_stage_id
      and rcs.classification_type::text = 'team'
      and rcs.entity_type::text = 'team'
      and rcs.rank between 1 and rpbr.top_n
      and rcs.team_id is not null
    on conflict on constraint race_prize_awards_unique_source do update set
      amount_cash = excluded.amount_cash,
      display_name_snapshot = excluded.display_name_snapshot,
      team_name_snapshot = excluded.team_name_snapshot
      where race_prize_awards.status = 'pending';

    get diagnostics v_rows = row_count;
    v_inserted := v_inserted + v_rows;
  end if;

  -- AMA rounding reconciliation: percentage-based award rows are rounded
  -- individually, which can create a small over/under-allocation. At final
  -- generation, absorb the residual in the lowest available pending place.
  -- Paid awards are immutable; if they leave no safe pending row, fail closed.
  if p_is_final and v_rules.race_class_code in ('1.AMA','2.AMA') then
    select coalesce(sum(amount_cash),0)::bigint
      into v_total_awarded
    from public.race_prize_awards
    where race_id=p_race_id and status <> 'cancelled';

    select count(*)::integer
      into v_award_count
    from public.race_prize_awards
    where race_id=p_race_id and status <> 'cancelled';

    v_balance_delta := v_rules.prize_fund_cash - v_total_awarded;

    -- Reconciliation is for integer-rounding noise only. A larger residual
    -- signals missing classification results or an unallocated prize bucket;
    -- never silently award that missing money to an arbitrary final-place rider.
    if abs(v_balance_delta) > greatest(1, ceil(v_award_count / 2.0)::bigint + 1) then
      raise exception 'AMA prize fund cannot be reconciled: residual % exceeds rounding tolerance for % award rows',
        v_balance_delta, v_award_count;
    end if;

    if v_balance_delta <> 0 then
      select id into v_balance_award_id
      from public.race_prize_awards
      where race_id=p_race_id and status='pending'
      order by case bucket_key
        when 'oneday_finish' then 0
        when 'stage_finish' then 1
        else 2
      end, rank desc, id
      limit 1;

      if v_balance_award_id is null then
        raise exception 'AMA prize fund cannot be reconciled: no pending award available for rounding adjustment';
      end if;

      update public.race_prize_awards
      set amount_cash=amount_cash+v_balance_delta,
          metadata=metadata || jsonb_build_object('ama_rounding_adjustment_cash',v_balance_delta),
          updated_at=now()
      where id=v_balance_award_id
        and amount_cash+v_balance_delta >= 0;

      if not found then
        raise exception 'AMA prize fund rounding adjustment would make an award negative';
      end if;
    end if;
  end if;

  return jsonb_build_object(
    'race_id', p_race_id,
    'stage_id', v_stage_id,
    'race_class_code', v_rules.race_class_code,
    'race_format', v_category.race_format,
    'prize_fund_cash', v_rules.prize_fund_cash,
    'is_final', p_is_final,
    'affected_rows', v_inserted
  );
end;
$function$;

commit;
