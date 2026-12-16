-- Count ranking points and results only after the entire race is completed.
CREATE OR REPLACE FUNCTION public.team_ranking_get_ordered_standings_v1(p_season_year integer DEFAULT NULL::integer, p_club_tier text DEFAULT NULL::text, p_division text DEFAULT NULL::text)
 RETURNS TABLE(ranking_position integer, season_year integer, team_id uuid, team_name text, club_tier text, division text, international_points numeric, completed_race_count integer, race_reputation_value numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with target_season as materialized (
    select coalesce(p_season_year, public.team_ranking_get_current_season_year_v1()) as season_year
  ),
  ranking_clubs as materialized (
    select c.id as team_id, c.name as team_name, c.club_tier::text as club_tier,
      case when c.club_tier::text='worldteam' then 'WORLD'
           when c.club_tier::text='proteam' then c.tier2_division::text
           when c.club_tier::text='continental' then c.tier3_division::text
           when c.club_tier::text='amateur' then c.amateur_division::text
           else null end as division,
      coalesce(c.reputation,0)::numeric as race_reputation_value,
      (coalesce(c.is_active,true)=false OR
       (coalesce(c.is_ai,false)=false AND c.inactivity_status IN ('inactive','season_end_removal_pending'))) AS inactive_for_standings
    from public.clubs c
    where c.deleted_at is null and not public.is_nonclub_national_ranking_identity_v1(c.id) and coalesce(c.club_type,'main') <> 'developing'
      and c.club_tier::text in ('worldteam','proteam','continental','amateur')
      and (p_club_tier is null or c.club_tier::text=p_club_tier)
      and (p_division is null or case
        when c.club_tier::text='worldteam' then 'WORLD'
        when c.club_tier::text='proteam' then c.tier2_division::text
        when c.club_tier::text='continental' then c.tier3_division::text
        when c.club_tier::text='amateur' then c.amateur_division::text
        else null end=p_division)
  ),
  points as materialized (
    select l.team_id, sum(l.team_points)::numeric as international_points
    from public.international_points_awards_ledger_v1 l
    join target_season ts on ts.season_year=l.season_year
    join public.races r on r.id=l.race_id and r.status::text='completed'
    where l.team_id is not null group by l.team_id
  ),
  completed as materialized (
    select rsr.team_id, count(distinct rsr.race_id)::integer as completed_race_count
    from public.race_stage_results rsr
    join public.races r on r.id=rsr.race_id
    join target_season ts on extract(year from r.start_date)::integer=ts.season_year
    where r.status::text='completed' and rsr.status::text='finished'
    group by rsr.team_id
  ),
  base as materialized (
    select ts.season_year,rc.team_id,rc.team_name,rc.club_tier,rc.division,
      CASE WHEN ts.season_year=public.team_ranking_get_current_season_year_v1() AND rc.inactive_for_standings
           THEN 0::numeric ELSE coalesce(p.international_points,0)::numeric END international_points,
      CASE WHEN ts.season_year=public.team_ranking_get_current_season_year_v1() AND rc.inactive_for_standings
           THEN 0::integer ELSE coalesce(cr.completed_race_count,0)::integer END completed_race_count,
      CASE WHEN ts.season_year=public.team_ranking_get_current_season_year_v1() AND rc.inactive_for_standings
           THEN 0::numeric ELSE rc.race_reputation_value END race_reputation_value,
      (ts.season_year=public.team_ranking_get_current_season_year_v1() AND rc.inactive_for_standings)
        AS inactive_for_standings
    from ranking_clubs rc cross join target_season ts
    left join points p on p.team_id=rc.team_id
    left join completed cr on cr.team_id=rc.team_id
  )
  select row_number() over (
    order by base.inactive_for_standings asc,base.international_points desc,base.completed_race_count desc,
      base.race_reputation_value desc,lower(base.team_name) asc,base.team_id asc
    )::integer,
    base.season_year,base.team_id,base.team_name,base.club_tier,base.division,
    base.international_points,base.completed_race_count,base.race_reputation_value
  from base order by base.inactive_for_standings asc,base.international_points desc,base.completed_race_count desc,
    base.race_reputation_value desc,lower(base.team_name) asc,base.team_id asc;
$function$
;

create or replace function public.team_ranking_completed_results_v2()
returns table(team_id uuid, stage_wins integer, race_wins integer,
  points_jerseys integer, mountain_jerseys integer, youth_jerseys integer)
language sql stable security definer set search_path = ''
as $$
  with completed as (
    select r.id, r.race_type::text as race_type, max(s.stage_number) as last_stage
    from public.races r join public.race_stages s on s.race_id=r.id
    where r.status::text='completed'
      and extract(year from r.start_date)::integer=public.team_ranking_get_current_season_year_v1()
    group by r.id, r.race_type
  ), events as (
    select distinct x.team_id, c.id as race_id, s.id as stage_id, 'stage'::text as kind
    from completed c join public.race_stages s on s.race_id=c.id
    join public.race_stage_results x on x.race_id=c.id and x.stage_id=s.id
    where c.race_type='stage_race' and x.rank=1 and x.status::text='finished' and x.team_id is not null
    union all
    select distinct x.team_id, c.id, null::uuid, 'race'
    from completed c join public.race_stage_results x on x.race_id=c.id
    where c.race_type='one_day' and x.rank=1 and x.status::text='finished' and x.team_id is not null
    union all
    select distinct x.team_id, c.id, null::uuid,
      case x.classification_type::text when 'general' then 'race' else x.classification_type::text end
    from completed c join public.race_stages s on s.race_id=c.id and s.stage_number=c.last_stage
    join public.race_classification_standings x on x.race_id=c.id and x.after_stage_id=s.id
    where c.race_type='stage_race' and x.rank=1 and x.entity_type::text='rider'
      and x.classification_type::text in ('general','points','mountain','young') and x.team_id is not null
  )
  select e.team_id, count(*) filter(where kind='stage')::integer,
    count(*) filter(where kind='race')::integer,
    count(*) filter(where kind='points')::integer,
    count(*) filter(where kind='mountain')::integer,
    count(*) filter(where kind='young')::integer
  from events e group by e.team_id;
$$;
revoke all on function public.team_ranking_completed_results_v2() from public;
grant execute on function public.team_ranking_completed_results_v2() to authenticated, service_role;
