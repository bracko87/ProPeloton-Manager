-- Review candidate; not deployed. Preserve current v10 field rules.
CREATE OR REPLACE FUNCTION public.sync_youth_scheduled_race_invitations_v2(p_season integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
  s integer:=coalesce(p_season,public.get_current_season_number(),1);
  gd date:=public.get_current_game_date_date();
  ins_count integer:=0;
begin
  perform public.ensure_youth_competition_memberships_v1(s);

  update public.youth_races r
  set
    division_code=case
      when r.competition_class='world' then 'WORLD'
      when r.competition_class='continental'
        then private.youth_continental_division_for_country_v1(r.host_country_code)
      else private.youth_regional_division_for_country_v1(r.host_country_code)
    end,
    team_limit=20,
    min_teams=6,
    target_teams=private.youth_race_target_teams_v10(r.id,r.competition_class),
    entry_cost=500,
    invitation_response_deadline=r.race_date-7,
    updated_at=now()
  where r.season_number=s
    and r.status='scheduled'
    and r.race_date>gd
    and (r.division_code,r.team_limit,r.min_teams,r.target_teams,r.entry_cost,r.invitation_response_deadline) is distinct from (
      case when r.competition_class='world' then 'WORLD' when r.competition_class='continental' then private.youth_continental_division_for_country_v1(r.host_country_code) else private.youth_regional_division_for_country_v1(r.host_country_code) end,
      20,6,private.youth_race_target_teams_v10(r.id,r.competition_class),500,r.race_date-7);

  insert into public.youth_race_invitations(
    race_id,academy_id,invitation_type,status,invited_on,response_deadline,
    priority_score,metadata
  )
  select
    r.id,a.id,
    case
      when r.competition_class='regional' then 'regional_local'
      else 'wildcard'
    end,
    'pending',
    gd,
    r.race_date-7,
    1000,
    jsonb_build_object(
      'source','human_open_application_window_v8',
      'application_opens_on',r.race_date-150,
      'application_decision_on',r.race_date-7
    )
  from public.youth_races r
  join public.youth_academies a
    on a.is_active and not a.is_ai
  join public.clubs c
    on c.id=a.club_id and c.deleted_at is null
  where r.season_number=s
    and r.status='scheduled'
    and r.race_date>gd+7
    and r.race_date<=gd+150
    and (
      r.competition_class in ('world','continental')
      or private.youth_regional_division_for_country_v1(c.country_code)=r.division_code
    )
  on conflict(race_id,academy_id) do nothing;
  get diagnostics ins_count=row_count;

  return jsonb_build_object(
    'season_number',s,
    'invitations_added',ins_count,
    'application_window_days',150,
    'decision_days_before_race',7
  );
end;
$function$

-- Rollback definition:
/*
CREATE OR REPLACE FUNCTION public.sync_youth_scheduled_race_invitations_v2(p_season integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
  s integer:=coalesce(p_season,public.get_current_season_number(),1);
  gd date:=public.get_current_game_date_date();
  ins_count integer:=0;
begin
  perform public.ensure_youth_competition_memberships_v1(s);

  update public.youth_races r
  set
    division_code=case
      when r.competition_class='world' then 'WORLD'
      when r.competition_class='continental'
        then private.youth_continental_division_for_country_v1(r.host_country_code)
      else private.youth_regional_division_for_country_v1(r.host_country_code)
    end,
    team_limit=20,
    min_teams=16,
    target_teams=16,
    entry_cost=500,
    invitation_response_deadline=r.race_date-7,
    updated_at=now()
  where r.season_number=s
    and r.status='scheduled'
    and r.race_date>gd;

  insert into public.youth_race_invitations(
    race_id,academy_id,invitation_type,status,invited_on,response_deadline,
    priority_score,metadata
  )
  select
    r.id,a.id,
    case
      when r.competition_class='regional' then 'regional_local'
      else 'wildcard'
    end,
    'pending',
    gd,
    r.race_date-7,
    1000,
    jsonb_build_object(
      'source','human_open_application_window_v8',
      'application_opens_on',r.race_date-150,
      'application_decision_on',r.race_date-7
    )
  from public.youth_races r
  join public.youth_academies a
    on a.is_active and not a.is_ai
  join public.clubs c
    on c.id=a.club_id and c.deleted_at is null
  where r.season_number=s
    and r.status='scheduled'
    and r.race_date>gd+7
    and r.race_date<=gd+150
    and (
      r.competition_class in ('world','continental')
      or private.youth_regional_division_for_country_v1(c.country_code)=r.division_code
    )
  on conflict(race_id,academy_id) do nothing;
  get diagnostics ins_count=row_count;

  return jsonb_build_object(
    'season_number',s,
    'invitations_added',ins_count,
    'application_window_days',150,
    'decision_days_before_race',7
  );
end;
$function$

*/
