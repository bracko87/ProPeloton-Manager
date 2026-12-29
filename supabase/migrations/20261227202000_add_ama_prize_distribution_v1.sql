-- AMA prize rules and one-day classification prize support.
-- One-day AMA pays 50% to the top three, 35% across places 4-20,
-- 10% to mountain classification and 5% to points classification.
-- Stage AMA uses the existing 2.2 prize architecture, with no team lockout.
begin;

insert into public.race_prize_bucket_rules
 (race_class_code,bucket_key,display_name,bucket_share_percent,top_n,rank_distribution_percent)
values
 ('1.AMA','oneday_finish','AMA One-Day Finish (Top 20)',85,20,
  '[23.52941176,18.82352941,16.47058824,7.05882353,4.70588235,3.52941176,3.52941176,2.35294118,2.35294118,2.35294118,2.35294118,2.35294118,2.35294118,1.17647059,1.17647059,1.17647059,1.17647059,1.17647059,1.17647059,1.17647059]'::jsonb),
 ('1.AMA','final_mountain','AMA Best Climber',10,1,'[100]'::jsonb),
 ('1.AMA','final_points','AMA Points Classification',5,1,'[100]'::jsonb),
 ('2.AMA','final_gc','AMA Stage Race General Classification',45,10,'[30,20,14,10,8,6,4,3,3,2]'::jsonb),
 ('2.AMA','final_mountain','AMA Stage Race Mountain Classification',8,5,'[40,25,15,12,8]'::jsonb),
 ('2.AMA','final_points','AMA Stage Race Points Classification',10,5,'[40,25,15,12,8]'::jsonb),
 ('2.AMA','final_team','AMA Stage Race Team Classification',8,5,'[40,25,15,12,8]'::jsonb),
 ('2.AMA','final_young','AMA Stage Race Young Rider Classification',4,5,'[40,25,15,12,8]'::jsonb),
 ('2.AMA','stage_finish','AMA Stage Finish Results',25,10,'[30,20,14,10,8,6,4,3,3,2]'::jsonb)
on conflict (race_class_code,bucket_key) do update set
 display_name=excluded.display_name,
 bucket_share_percent=excluded.bucket_share_percent,
 top_n=excluded.top_n,
 rank_distribution_percent=excluded.rank_distribution_percent,
 updated_at=now();

-- All bucket shares must allocate exactly the full race fund.
do $$
begin
 if (select sum(bucket_share_percent) from public.race_prize_bucket_rules where race_class_code='1.AMA') <> 100 then
   raise exception '1.AMA prize bucket shares must total 100 percent';
 end if;
 if (select sum(bucket_share_percent) from public.race_prize_bucket_rules where race_class_code='2.AMA') <> 100 then
   raise exception '2.AMA prize bucket shares must total 100 percent';
 end if;
 if (select top_n from public.race_prize_bucket_rules where race_class_code='1.AMA' and bucket_key='oneday_finish') <> 20 then
   raise exception '1.AMA one-day finish must cover top 20';
 end if;
end $$;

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
      metadata = excluded.metadata;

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
          * (rpbr.bucket_share_percent / 100.0)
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
      metadata = excluded.metadata;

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
      team_name_snapshot = excluded.team_name_snapshot;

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
      team_name_snapshot = excluded.team_name_snapshot;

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
      team_name_snapshot = excluded.team_name_snapshot;

    get diagnostics v_rows = row_count;
    v_inserted := v_inserted + v_rows;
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
