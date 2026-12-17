alter table public.race_ranking_point_rules drop constraint race_ranking_point_rules_source_type_check, add constraint race_ranking_point_rules_source_type_check check (source_type in ('final_gc','stage_finish','leader_day','oneday_finish','final_points','final_mountain','final_young'));
alter table public.race_ranking_point_awards drop constraint race_ranking_point_awards_source_type_check, add constraint race_ranking_point_awards_source_type_check check (source_type in ('final_gc','stage_finish','leader_day','oneday_finish','final_points','final_mountain','final_young'));
insert into public.race_ranking_point_rules(race_class_code,source_type,rank,points)
select g.race_class_code,j.kind,p,round(g.points*j.pct[p]/100.0)
from public.race_ranking_point_rules g
cross join (values ('final_points',array[20,12,8]),('final_mountain',array[20,12,8]),('final_young',array[10,6,4])) j(kind,pct)
cross join generate_series(1,3) p
where g.source_type='final_gc' and g.rank=1
on conflict(race_class_code,source_type,rank) do update set points=excluded.points;
CREATE OR REPLACE FUNCTION public.generate_race_ranking_point_awards_v1(p_race_id uuid, p_after_stage_id uuid DEFAULT NULL::uuid, p_is_final boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_race_class_code text;
  v_race_format text;
  v_stage_id uuid;
begin
  if exists (
    select 1 from public.races r
    where r.id=p_race_id
      and coalesce((r.metadata->>'world_road_championship')::boolean,false)=true
  ) then
    delete from public.race_ranking_point_awards where race_id=p_race_id;
    return;
  end if;

  select
    coalesce(rer.race_class_code::text, r.category::text),
    coalesce(
      rcr.race_format::text,
      case when r.category::text like '2.%' then 'stage_race' else 'one_day' end
    )
  into v_race_class_code, v_race_format
  from public.races r
  left join public.race_entry_rules rer on rer.race_id = r.id
  left join public.race_category_rules rcr
    on rcr.race_class_code = coalesce(rer.race_class_code::text, r.category::text)
  where r.id = p_race_id;

  if v_race_class_code is null then
    raise exception 'Cannot generate ranking awards: race % has no class/category rule.', p_race_id;
  end if;

  if not exists (
    select 1 from public.race_ranking_point_rules rr
    where rr.race_class_code = v_race_class_code
  ) then
    raise exception 'Cannot generate ranking awards: missing race_ranking_point_rules for class %.', v_race_class_code;
  end if;

  if p_after_stage_id is not null then
    select s.id into v_stage_id
    from public.race_stages s
    where s.id = p_after_stage_id and s.race_id = p_race_id;

    if v_stage_id is null then
      raise exception 'Stage % does not belong to race %.', p_after_stage_id, p_race_id;
    end if;
  else
    select s.id into v_stage_id
    from public.race_stages s
    where s.race_id = p_race_id
    order by s.stage_number desc nulls last, s.stage_date desc nulls last, s.id
    limit 1;
  end if;

  if v_stage_id is null then
    raise exception 'Cannot generate ranking awards: race % has no stage.', p_race_id;
  end if;

  delete from public.race_ranking_point_awards a
  where a.race_id = p_race_id
    and a.stage_id = v_stage_id
    and a.source_type in ('stage_finish', 'leader_day', 'oneday_finish');

  if p_is_final then
    delete from public.race_ranking_point_awards a
    where a.race_id = p_race_id
      and a.source_type in ('final_gc','final_points','final_mountain','final_young');
  end if;

  if v_race_format = 'stage_race' then
    insert into public.race_ranking_point_awards (
      race_id, stage_id, source_type, classification_type, rank,
      rider_id, team_id, rider_points, team_points,
      display_name_snapshot, team_name_snapshot
    )
    select
      p_race_id, v_stage_id, 'stage_finish', null, sr.rank,
      sr.rider_id, sr.team_id, rr.points, rr.points,
      coalesce(sr.rider_name_snapshot, rd.display_name, sr.rider_id::text),
      coalesce(sr.team_name_snapshot, c.name, sr.team_id::text)
    from public.race_stage_results sr
    join public.race_ranking_point_rules rr
      on rr.race_class_code = v_race_class_code
     and rr.source_type = 'stage_finish'
     and rr.rank = sr.rank
    left join public.riders rd on rd.id = sr.rider_id
    left join public.clubs c on c.id = sr.team_id
    where sr.stage_id = v_stage_id
      and sr.rider_id is not null
      and sr.rank is not null
      and coalesce(lower(to_jsonb(sr)->>'status'), 'finished') not in (
        'dnf','dns','dsq','otl','abandoned','did_not_finish','did_not_start','disqualified'
      );

    insert into public.race_ranking_point_awards (
      race_id, stage_id, source_type, classification_type, rank,
      rider_id, team_id, rider_points, team_points,
      display_name_snapshot, team_name_snapshot
    )
    select
      p_race_id, v_stage_id, 'leader_day', 'general', cs.rank,
      cs.rider_id, cs.team_id, rr.points, rr.points,
      coalesce(cs.display_name_snapshot, rd.display_name, cs.rider_id::text),
      coalesce(cs.team_name_snapshot, c.name, cs.team_id::text)
    from public.race_classification_standings cs
    join public.race_ranking_point_rules rr
      on rr.race_class_code = v_race_class_code
     and rr.source_type = 'leader_day'
     and rr.rank = cs.rank
    left join public.riders rd on rd.id = cs.rider_id
    left join public.clubs c on c.id = cs.team_id
    where cs.race_id = p_race_id
      and cs.after_stage_id = v_stage_id
      and cs.rider_id is not null
      and coalesce(cs.entity_type::text, 'rider') = 'rider'
      and lower(cs.classification_type::text) in ('general','gc','overall')
      and cs.rank = 1;

    if p_is_final then
      insert into public.race_ranking_point_awards (
        race_id, stage_id, source_type, classification_type, rank,
        rider_id, team_id, rider_points, team_points,
        display_name_snapshot, team_name_snapshot
      )
      select
        p_race_id, v_stage_id, 'final_gc', 'general', cs.rank,
        cs.rider_id, cs.team_id, rr.points, rr.points,
        coalesce(cs.display_name_snapshot, rd.display_name, cs.rider_id::text),
        coalesce(cs.team_name_snapshot, c.name, cs.team_id::text)
      from public.race_classification_standings cs
      join public.race_ranking_point_rules rr
        on rr.race_class_code = v_race_class_code
       and rr.source_type = 'final_gc'
       and rr.rank = cs.rank
      left join public.riders rd on rd.id = cs.rider_id
      left join public.clubs c on c.id = cs.team_id
      where cs.race_id = p_race_id
        and cs.after_stage_id = v_stage_id
        and cs.rider_id is not null
        and coalesce(cs.entity_type::text, 'rider') = 'rider'
        and lower(cs.classification_type::text) in ('general','gc','overall')
        and cs.rank is not null;
      insert into public.race_ranking_point_awards (
        race_id, stage_id, source_type, classification_type, rank,
        rider_id, team_id, rider_points, team_points,
        display_name_snapshot, team_name_snapshot
      )
      select
        p_race_id, v_stage_id, rr.source_type, cs.classification_type, cs.rank,
        cs.rider_id, cs.team_id, rr.points, rr.points,
        coalesce(cs.display_name_snapshot, rd.display_name, cs.rider_id::text),
        coalesce(cs.team_name_snapshot, c.name, cs.team_id::text)
      from public.race_classification_standings cs
      join public.race_ranking_point_rules rr
        on rr.race_class_code = v_race_class_code
       and rr.source_type = 'final_' || cs.classification_type::text
       and rr.rank = cs.rank
      left join public.riders rd on rd.id = cs.rider_id
      left join public.clubs c on c.id = cs.team_id
      where cs.race_id = p_race_id
        and cs.after_stage_id = v_stage_id
        and cs.rider_id is not null
        and coalesce(cs.entity_type::text, 'rider') = 'rider'
        and cs.classification_type::text in ('points','mountain','young')
        and cs.rank between 1 and 3
        and cs.team_id is not null
        and not exists (select 1 from public.race_stages later join public.race_stages current_stage on current_stage.id=cs.after_stage_id where later.race_id=cs.race_id and later.stage_number>current_stage.stage_number)
        and cs.rank is not null;
    end if;
  else
    insert into public.race_ranking_point_awards (
      race_id, stage_id, source_type, classification_type, rank,
      rider_id, team_id, rider_points, team_points,
      display_name_snapshot, team_name_snapshot
    )
    select
      p_race_id, v_stage_id, 'oneday_finish', null, sr.rank,
      sr.rider_id, sr.team_id, rr.points, rr.points,
      coalesce(sr.rider_name_snapshot, rd.display_name, sr.rider_id::text),
      coalesce(sr.team_name_snapshot, c.name, sr.team_id::text)
    from public.race_stage_results sr
    join public.race_ranking_point_rules rr
      on rr.race_class_code = v_race_class_code
     and rr.source_type = 'oneday_finish'
     and rr.rank = sr.rank
    left join public.riders rd on rd.id = sr.rider_id
    left join public.clubs c on c.id = sr.team_id
    where sr.stage_id = v_stage_id
      and sr.rider_id is not null
      and sr.rank is not null
      and coalesce(lower(to_jsonb(sr)->>'status'), 'finished') not in (
        'dnf','dns','dsq','otl','abandoned','did_not_finish','did_not_start','disqualified'
      );
  end if;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.get_race_rewards_totals_v1(p_race_id uuid, p_viewer_team_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with prize_team_base as (
    select
      rpa.team_id,
      coalesce(max(rpa.team_name_snapshot), 'Unknown team') as team_name,
      sum(rpa.amount_cash)::bigint as total_prize_cash,
      count(*)::integer as award_rows
    from public.race_prize_awards rpa
    where rpa.race_id = p_race_id
      and rpa.team_id is not null
      and rpa.recipient_type = 'team'
    group by rpa.team_id
  ),
  prize_team as (
    select
      row_number() over (order by total_prize_cash desc, team_name asc)::integer as rank,
      team_id,
      team_name,
      total_prize_cash,
      award_rows,
      case when p_viewer_team_id is not null and team_id = p_viewer_team_id then true else false end as is_viewer_team
    from prize_team_base
  ),
  ranking_team_base as (
    select
      rrpa.team_id,
      coalesce(max(rrpa.team_name_snapshot), 'Unknown team') as team_name,
      sum(rrpa.team_points)::integer as total_team_points,
      count(*)::integer as award_rows
    from public.race_ranking_point_awards rrpa
    where rrpa.race_id = p_race_id
      and rrpa.team_id is not null
    group by rrpa.team_id
  ),
  ranking_team as (
    select
      row_number() over (order by total_team_points desc, team_name asc)::integer as rank,
      team_id,
      team_name,
      total_team_points,
      award_rows,
      case when p_viewer_team_id is not null and team_id = p_viewer_team_id then true else false end as is_viewer_team
    from ranking_team_base
  ),
  ranking_rider_base as (
    select
      rrpa.rider_id,
      rrpa.team_id,
      coalesce(max(rrpa.display_name_snapshot), 'Unknown rider') as rider_name,
      coalesce(max(rrpa.team_name_snapshot), 'Unknown team') as team_name,
      sum(rrpa.rider_points)::integer as total_rider_points,
      count(*)::integer as award_rows
    from public.race_ranking_point_awards rrpa
    where rrpa.race_id = p_race_id
      and rrpa.rider_id is not null
    group by rrpa.rider_id, rrpa.team_id
  ),
  ranking_rider as (
    select
      row_number() over (order by total_rider_points desc, rider_name asc)::integer as rank,
      rider_id,
      team_id,
      rider_name,
      team_name,
      total_rider_points,
      award_rows,
      case when p_viewer_team_id is not null and team_id = p_viewer_team_id then true else false end as is_viewer_team
    from ranking_rider_base
  )
  select jsonb_build_object(
    'race_id', p_race_id,
    'position_rewards', coalesce((select jsonb_agg(to_jsonb(schedule) order by kind,pos) from (with cfg as (
 select e.race_class_code,e.prize_fund_cash,c.race_format,
 greatest(1,(select count(*) from public.race_stages where race_id=e.race_id)) stages
 from public.race_entry_rules e join public.races r on r.id=e.race_id
 join public.race_category_rules c using(race_class_code)
 where e.race_id=p_race_id and coalesce(r.metadata->>'world_road_championship','false') <> 'true'
), cash as (
 select b.bucket_key::text kind,n pos,
 round(c.prize_fund_cash*(b.bucket_share_percent/100.0)
 / case when b.bucket_key='stage_finish' then c.stages else 1 end
 * ((b.rank_distribution_percent->>(n-1))::numeric/100.0))::bigint prize
 from cfg c join public.race_prize_bucket_rules b using(race_class_code)
 cross join lateral generate_series(1,b.top_n) n
), scores as (
 select source_type::text kind,rank pos,points from cfg c
 join public.race_ranking_point_rules using(race_class_code)
 where (case when c.race_format='stage_race' then source_type in ('stage_finish','final_gc','final_points','final_mountain','final_young') or (source_type='leader_day' and rank=1) else source_type='oneday_finish' end)
)
select kind,pos,coalesce(prize,0) prize,coalesce(points,0) points
from cash full join scores using(kind,pos) where prize>0 or points>0) schedule),'[]'::jsonb),
    'prize_team_totals', coalesce(
      (
        select jsonb_agg(to_jsonb(prize_team) order by rank)
        from prize_team
      ),
      '[]'::jsonb
    ),
    'ranking_team_totals', coalesce(
      (
        select jsonb_agg(to_jsonb(ranking_team) order by rank)
        from ranking_team
      ),
      '[]'::jsonb
    ),
    'ranking_rider_totals', coalesce(
      (
        select jsonb_agg(to_jsonb(ranking_rider) order by rank)
        from ranking_rider
      ),
      '[]'::jsonb
    )
  );
$function$
;
-- Only settled final stages, without replaying payments or other awards.
do $backfill$
declare p_race_id uuid; v_stage_id uuid; v_race_class_code text;
begin
 for p_race_id,v_stage_id,v_race_class_code in
 select distinct a.race_id,a.stage_id,e.race_class_code from public.race_ranking_point_awards a
 join public.race_entry_rules e using(race_id) where a.source_type='final_gc'
 loop
      insert into public.race_ranking_point_awards (
        race_id, stage_id, source_type, classification_type, rank,
        rider_id, team_id, rider_points, team_points,
        display_name_snapshot, team_name_snapshot
      )
      select
        p_race_id, v_stage_id, rr.source_type, cs.classification_type, cs.rank,
        cs.rider_id, cs.team_id, rr.points, rr.points,
        coalesce(cs.display_name_snapshot, rd.display_name, cs.rider_id::text),
        coalesce(cs.team_name_snapshot, c.name, cs.team_id::text)
      from public.race_classification_standings cs
      join public.race_ranking_point_rules rr
        on rr.race_class_code = v_race_class_code
       and rr.source_type = 'final_' || cs.classification_type::text
       and rr.rank = cs.rank
      left join public.riders rd on rd.id = cs.rider_id
      left join public.clubs c on c.id = cs.team_id
      where cs.race_id = p_race_id
        and cs.after_stage_id = v_stage_id
        and cs.rider_id is not null
        and coalesce(cs.entity_type::text, 'rider') = 'rider'
        and cs.classification_type::text in ('points','mountain','young')
        and cs.rank between 1 and 3
        and cs.team_id is not null
        and not exists (select 1 from public.race_stages later join public.race_stages current_stage on current_stage.id=cs.after_stage_id where later.race_id=cs.race_id and later.stage_number>current_stage.stage_number)
        and not exists (select 1 from public.race_ranking_point_awards x where x.race_id=cs.race_id and x.stage_id=cs.after_stage_id and x.source_type=rr.source_type and x.rank=cs.rank);

 end loop;
end $backfill$;