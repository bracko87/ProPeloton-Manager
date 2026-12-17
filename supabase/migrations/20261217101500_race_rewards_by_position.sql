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
 where (case when c.race_format='stage_race' then source_type in ('stage_finish','final_gc') or (source_type='leader_day' and rank=1) else source_type='oneday_finish' end)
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