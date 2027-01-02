-- YC-392: authorized database-only startlist age eligibility fix; no worker/scheduler changes.
-- Guard exact live definitions; no historical/startlist writes in this patch.

set local lock_timeout = '750ms';
set local statement_timeout = '8s';
do $guard$
begin
  if md5(pg_get_functiondef('public.assign_ai_riders_to_race_v1(uuid)'::regprocedure)) is distinct from 'b4fad5a30f539756a66d699c5e506475' then
    raise exception 'YC #392: baseline changed for assign_ai_riders_to_race_v1; stop and rebase';
  end if;
  if md5(pg_get_functiondef('public.sync_submitted_race_preparation_to_participants_v1(uuid)'::regprocedure)) is distinct from '406058e5eefd18985dd9760d4064fe56' then
    raise exception 'YC #392: baseline changed for sync_submitted_race_preparation_to_participants_v1; stop and rebase';
  end if;
end;
$guard$;

CREATE OR REPLACE FUNCTION public.assign_ai_riders_to_race_v1(p_race_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_race record;
  v_rule record;
  v_team record;

  v_target_riders integer;
  v_min_riders integer;
  v_existing_riders integer;
  v_removed_riders integer;
  v_inserted integer;
  v_start_number_base integer;

  v_teams_checked integer := 0;
  v_teams_assigned integer := 0;
  v_total_riders_removed integer := 0;
  v_total_riders_added integer := 0;
  v_results jsonb := '[]'::jsonb;
begin
  select *
  into v_race
  from public.races
  where id = p_race_id;

  if not found then
    return jsonb_build_object(
      'success', false,
      'error', 'race_not_found'
    );
  end if;

  select *
  into v_rule
  from public.race_entry_rules
  where race_id = p_race_id
  limit 1;

  if not found then
    return jsonb_build_object(
      'success', false,
      'error', 'race_entry_rules_not_found'
    );
  end if;

  v_min_riders :=
    coalesce(v_rule.min_riders_per_team, 4);

  v_target_riders :=
    coalesce(
      v_rule.max_riders_per_team,
      v_rule.min_riders_per_team,
      6
    );

  for v_team in
    select
      entry.id as race_team_entry_id,
      entry.club_id as owner_club_id,
      coalesce(
        entry.participating_club_id,
        entry.club_id
      ) as team_id,
      club.name as club_name,
      club.country_code,
      public.is_national_team_club_v1(
        coalesce(
          entry.participating_club_id,
          entry.club_id
        )
      ) as is_national_team
    from public.race_team_entries entry
    join public.clubs club
      on club.id = coalesce(
        entry.participating_club_id,
        entry.club_id
      )
    where entry.race_id = p_race_id
      and entry.status in ('accepted', 'confirmed')
      and coalesce(entry.is_ai_filler, false) is true
    order by club.name
  loop
    v_teams_checked := v_teams_checked + 1;

    /*
     * Trade teams validate against their own roster.
     * National teams validate against any available rider of the same
     * nationality, regardless of that rider's trade club.
     */
    delete from public.race_participant_riders participant
    where participant.race_id = p_race_id
      and participant.team_id = v_team.team_id
      and (
        (
          v_team.is_national_team is true
          and not exists (
            select 1
            from public.club_roster roster
            where roster.club_id = v_team.team_id and roster.rider_id = participant.rider_id
              and public.roster_status_allows_race_selection_v1(
                roster.availability_status
              )
              and roster.club_id = v_team.team_id and upper(coalesce(roster.country_code, ''))
                  = upper(coalesce(v_team.country_code, ''))
          )
        )
        or
        (
          v_team.is_national_team is not true
          and not exists (
            select 1
            from public.club_roster roster
            where roster.club_id = v_team.team_id
              and roster.rider_id = participant.rider_id
              and public.roster_status_allows_race_selection_v1(
                roster.availability_status
              )
          )
        )
      );

    get diagnostics v_removed_riders = row_count;

    v_total_riders_removed :=
      v_total_riders_removed
      + coalesce(v_removed_riders, 0);

    select count(*)::integer
    into v_existing_riders
    from public.race_participant_riders participant
    where participant.race_id = p_race_id
      and participant.team_id = v_team.team_id;

    if v_existing_riders >= v_target_riders then
      v_results :=
        v_results
        || jsonb_build_array(
          jsonb_build_object(
            'club_id', v_team.team_id,
            'club_name', v_team.club_name,
            'is_national_team', v_team.is_national_team,
            'riders_removed', coalesce(v_removed_riders, 0),
            'riders_added', 0,
            'target_riders', v_target_riders,
            'existing_riders_after_cleanup', v_existing_riders,
            'message',
              'AI team already has a complete rider reservation.'
          )
        );

      continue;
    end if;

    select coalesce(max(participant.start_number), 0)
    into v_start_number_base
    from public.race_participant_riders participant
    where participant.race_id = p_race_id;

    with candidate_pool as (
      select distinct on (roster.rider_id)
        roster.rider_id,
        roster.display_name,
        roster.country_code,
        roster.age_years,
        rider.birth_date,
        roster.overall,
        roster.fatigue,
        rider.role::text as roster_role
      from public.club_roster roster
      join public.riders rider
        on rider.id = roster.rider_id
      where public.roster_status_allows_race_selection_v1(
              roster.availability_status
            )

        and (
          (
            v_team.is_national_team is true
            and roster.club_id = v_team.team_id and upper(coalesce(roster.country_code, ''))
                = upper(coalesce(v_team.country_code, ''))
          )
          or
          (
            v_team.is_national_team is not true
            and roster.club_id = v_team.team_id
          )
        )

        /*
         * A national team cannot take a rider whose trade team is accepted
         * in this same race.
         */
        and (
          v_team.is_national_team is not true
          or not exists (
            select 1
            from public.race_team_entries home_entry
            where home_entry.race_id = p_race_id
              and home_entry.status in ('accepted', 'confirmed')
              and coalesce(
                    home_entry.participating_club_id,
                    home_entry.club_id
                  ) = roster.club_id
              and coalesce(
                    home_entry.participating_club_id,
                    home_entry.club_id
                  ) <> v_team.team_id
          )
        )

        and not exists (
          select 1
          from public.race_participant_riders same_race
          where same_race.race_id = p_race_id
            and same_race.rider_id = roster.rider_id
        )

        /*
         * Protect riders already selected in a human Race Plan, including
         * draft plans that have not yet synchronized participant rows.
         */
        and not exists (
          select 1
          from public.race_preparation_riders preparation_rider
          join public.race_preparations preparation
            on preparation.id =
               preparation_rider.race_preparation_id
          where preparation.race_id = p_race_id
            and preparation_rider.rider_id = roster.rider_id
        )

        and not exists (
          select 1
          from public.race_participant_riders other_participation
          join public.races other_race
            on other_race.id = other_participation.race_id
          where other_participation.rider_id = roster.rider_id
            and other_participation.race_id <> p_race_id
            and daterange(
                  other_race.start_date,
                  coalesce(
                    other_race.end_date,
                    other_race.start_date
                  ) + 1,
                  '[)'
                )
                &&
                daterange(
                  v_race.start_date,
                  coalesce(
                    v_race.end_date,
                    v_race.start_date
                  ) + 1,
                  '[)'
                )
        )

      order by
        roster.rider_id,
        coalesce(roster.overall, 0) desc,
        coalesce(roster.fatigue, 0) asc
    ),
    ranked_candidates as (
      select
        candidate.*,
        row_number() over (
          order by
            coalesce(candidate.overall, 0) desc,
            coalesce(candidate.fatigue, 0) asc,
            random()
        ) as rider_rank
      from candidate_pool candidate
      limit greatest(
        0,
        v_target_riders - v_existing_riders
      )
    ),
    inserted_riders as (
      insert into public.race_participant_riders (
        id,
        race_id,
        team_id,
        rider_id,
        rider_name_snapshot,
        team_name_snapshot,
        country_code_snapshot,
        age_snapshot,
        is_young_rider,
        start_number,
        role_snapshot,
        overall_snapshot,
        created_at
      )
      select
        gen_random_uuid(),
        p_race_id,
        v_team.team_id,
        candidate.rider_id,
        candidate.display_name,
        v_team.club_name,
        candidate.country_code,
        case when v_race.is_stage_race is true then
          case when candidate.birth_date <= v_race.start_date then extract(year from age(v_race.start_date, candidate.birth_date))::integer end
          else candidate.age_years end,
        case when v_race.is_stage_race is true then
          coalesce(candidate.birth_date <= v_race.start_date and extract(year from age(v_race.start_date, candidate.birth_date))::integer between 0 and 22, false)
          else coalesce(candidate.age_years, 99) <= 25 end,
        v_start_number_base + candidate.rider_rank,
        case
          when lower(coalesce(candidate.roster_role, '')) in (
            'sprinter', 'sprint'
          ) then 'Sprinter'
          when lower(coalesce(candidate.roster_role, '')) in (
            'climber', 'mountain', 'mountain_specialist'
          ) then 'Climber'
          when lower(coalesce(candidate.roster_role, '')) in (
            'time_trial', 'time trial', 'tt', 'time_trialist'
          ) then 'TT'
          when lower(coalesce(candidate.roster_role, '')) in (
            'domestique', 'helper', 'helper_domestique',
            'leadout', 'lead_out', 'lead_out_rider'
          ) then 'Domestique'
          when lower(coalesce(candidate.roster_role, '')) in (
            'breakaway', 'breakaway_rider', 'rouleur'
          ) then 'Breakaway'
          else 'All-rounder'
        end,
        candidate.overall,
        now()
      from ranked_candidates candidate
      order by candidate.rider_rank
      returning rider_id
    )
    select count(*)::integer
    into v_inserted
    from inserted_riders;

    if coalesce(v_inserted, 0) > 0 then
      v_teams_assigned := v_teams_assigned + 1;
      v_total_riders_added :=
        v_total_riders_added + v_inserted;
    end if;

    v_results :=
      v_results
      || jsonb_build_array(
        jsonb_build_object(
          'club_id', v_team.team_id,
          'club_name', v_team.club_name,
          'is_national_team', v_team.is_national_team,
          'club_country_code', v_team.country_code,
          'candidate_pool',
            case
              when v_team.is_national_team
                then 'own_national_ai_roster_v3'
              else 'own_club_roster'
            end,
          'min_riders', v_min_riders,
          'target_riders', v_target_riders,
          'riders_removed', coalesce(v_removed_riders, 0),
          'existing_riders_after_cleanup', v_existing_riders,
          'riders_added', coalesce(v_inserted, 0),
          'national_team_country_lock_enforced',
            v_team.is_national_team
        )
      );
  end loop;

  return jsonb_build_object(
    'success', true,
    'race_id', p_race_id,
    'race_name', v_race.name,
    'teams_checked', v_teams_checked,
    'teams_assigned', v_teams_assigned,
    'riders_removed', v_total_riders_removed,
    'riders_added', v_total_riders_added,
    'national_team_candidate_model',
      'own_national_ai_roster_v3',
    'national_team_country_lock_enforced', true,
    'results', v_results
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.sync_submitted_race_preparation_to_participants_v1(p_race_preparation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_prep record;

  v_inserted_riders integer := 0;
  v_removed_riders integer := 0;
  v_removed_teams integer := 0;
begin
  /*
   * Owner club:
   *   Main club controlling staff, assets, supplies, finance and user ownership.
   *
   * Participating club:
   *   First Squad or Developing Team used as the sporting race identity.
   */
  select
    rp.id,
    rp.race_id,
    race.start_date as yc_start_date,
    race.is_stage_race as yc_is_stage_race,

    rp.club_id
      as owner_club_id,

    coalesce(
      rp.participating_club_id,
      rp.club_id
    ) as participating_club_id,

    rp.status,
    rp.startlist_status,

    owner_club.name
      as owner_club_name,

    participating_club.name
      as participating_club_name,

    participating_club.club_type
      as participating_club_type,

    participating_club.parent_club_id
      as participating_parent_club_id,

    to_jsonb(owner_club)
      as owner_club_json,

    to_jsonb(participating_club)
      as participating_club_json

  into v_prep

  from public.race_preparations rp

  join public.races race on race.id = rp.race_id

  join public.clubs owner_club
    on owner_club.id =
      rp.club_id

  join public.clubs participating_club
    on participating_club.id =
      coalesce(
        rp.participating_club_id,
        rp.club_id
      )

  where rp.id =
    p_race_preparation_id;


  if v_prep.id is null then
    raise exception
      'Race preparation not found: %',
      p_race_preparation_id;
  end if;


  if coalesce(
       v_prep.status,
       ''
     ) not in (
       'submitted',
       'locked',
       'sent_to_engine'
     )

     and coalesce(
       v_prep.startlist_status,
       ''
     ) not in (
       'submitted',
       'locked',
       'sent_to_engine'
     )
  then
    raise exception
      'Race preparation is not submitted/locked: %',
      p_race_preparation_id;
  end if;


  /*
   * The participating squad must be either:
   *
   * 1. the main club itself, or
   * 2. a Developing Team belonging to the main club.
   */
  if v_prep.participating_club_id <>
       v_prep.owner_club_id

     and not (
       v_prep.participating_club_type =
         'developing'

       and v_prep.participating_parent_club_id =
         v_prep.owner_club_id
     )
  then
    raise exception
      'Participating club % does not belong to owner club %.',
      v_prep.participating_club_id,
      v_prep.owner_club_id;
  end if;


  /*
   * Every selected rider must still belong to the selected
   * participating squad.
   */
  if exists (
    select 1

    from public.race_preparation_riders
      preparation_rider

    where preparation_rider.race_preparation_id =
        v_prep.id

      and not exists (
        select 1

        from public.club_riders club_rider

        where club_rider.club_id =
            v_prep.participating_club_id

          and club_rider.rider_id =
            preparation_rider.rider_id
      )
  )
  then
    raise exception
      'One or more selected riders do not belong to participating squad %.',
      v_prep.participating_club_name;
  end if;


  /*
   * Keep the accepted race entry linked to the owner/main club,
   * but store the actual competing squad separately.
   */
  update public.race_team_entries
  set
    participating_club_id =
      v_prep.participating_club_id,

    updated_at = now()

  where race_id =
      v_prep.race_id

    and club_id =
      v_prep.owner_club_id;


  /*
   * Remove any earlier participant snapshot belonging to this
   * main-club organization.
   *
   * This prevents duplicate First Squad and Developing Team cards
   * when the user changes squad before final submission.
   */
  delete from public.race_participant_riders
  where race_id =
      v_prep.race_id

    and team_id in (
      select organization_club.id

      from public.clubs organization_club

      where organization_club.id =
          v_prep.owner_club_id

         or organization_club.parent_club_id =
          v_prep.owner_club_id
    );

  get diagnostics
    v_removed_riders = row_count;


  delete from public.race_participant_teams
  where race_id =
      v_prep.race_id

    and team_id in (
      select organization_club.id

      from public.clubs organization_club

      where organization_club.id =
          v_prep.owner_club_id

         or organization_club.parent_club_id =
          v_prep.owner_club_id
    );

  get diagnostics
    v_removed_teams = row_count;


  /*
   * Create the public race-team snapshot using the selected
   * sporting squad.
   */
  insert into public.race_participant_teams (
    race_id,
    team_id,
    status,
    team_name_snapshot,
    logo_url_snapshot,
    country_code_snapshot,
    ranking_snapshot,
    submitted_at,
    accepted_at
  )
  values (
    v_prep.race_id,

    v_prep.participating_club_id,

    'accepted',

    coalesce(
      nullif(
        v_prep.participating_club_json
          ->> 'name',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'team_name',
        ''
      ),

      'Team'
    ),

    coalesce(
      nullif(
        v_prep.participating_club_json
          ->> 'logo_path',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'logo_url',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'crest_url',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'badge_url',
        ''
      )
    ),

    coalesce(
      nullif(
        v_prep.participating_club_json
          ->> 'country_code',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'country_iso2',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'nation_code',
        ''
      )
    ),

    case
      when coalesce(
        nullif(
          v_prep.participating_club_json
            ->> 'world_ranking',
          ''
        ),

        nullif(
          v_prep.participating_club_json
            ->> 'ranking',
          ''
        )
      ) ~ '^\d+$'
      then coalesce(
        nullif(
          v_prep.participating_club_json
            ->> 'world_ranking',
          ''
        ),

        nullif(
          v_prep.participating_club_json
            ->> 'ranking',
          ''
        )
      )::integer

      else null
    end,

    now(),
    now()
  );


  /*
   * Participant riders inherit the selected squad as team_id.
   *
   * This team_id will later flow into:
   *   - stage results
   *   - classifications
   *   - team ranking points
   *   - replay team identity
   */
  insert into public.race_participant_riders (
    race_id,
    team_id,
    rider_id,
    rider_name_snapshot,
    team_name_snapshot,
    country_code_snapshot,
    age_snapshot,
    is_young_rider,
    start_number,
    role_snapshot,
    overall_snapshot,
    can_view_exact_overall,
    overall_range_label
  )
  select
    v_prep.race_id,

    v_prep.participating_club_id,

    preparation_rider.rider_id,

    coalesce(
      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'full_name',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'rider_name',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'name',
        ''
      ),

      nullif(
        trim(
          concat_ws(
            ' ',

            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'first_name',
              ''
            ),

            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'last_name',
              ''
            )
          )
        ),
        ''
      ),

      nullif(
        trim(
          concat_ws(
            ' ',

            nullif(
              to_jsonb(rider)
                ->> 'first_name',
              ''
            ),

            nullif(
              to_jsonb(rider)
                ->> 'last_name',
              ''
            )
          )
        ),
        ''
      ),

      'Unknown rider'
    ) as rider_name_snapshot,

    coalesce(
      nullif(
        v_prep.participating_club_json
          ->> 'name',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'team_name',
        ''
      ),

      'Team'
    ) as team_name_snapshot,

    coalesce(
      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'country_code',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'nationality_code',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'country_iso2',
        ''
      ),

      nullif(
        to_jsonb(rider)
          ->> 'country_code',
        ''
      ),

      nullif(
        to_jsonb(rider)
          ->> 'nationality_code',
        ''
      ),

      nullif(
        to_jsonb(rider)
          ->> 'country_iso2',
        ''
      )
    ) as country_code_snapshot,

    case
      when v_prep.yc_is_stage_race is true then
        case when rider.birth_date <= v_prep.yc_start_date then extract(year from age(v_prep.yc_start_date, rider.birth_date))::integer end
      when coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'age',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'age',
          ''
        )
      ) ~ '^\d+$'
      then coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'age',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'age',
          ''
        )
      )::integer

      else null
    end as age_snapshot,

    case
      when v_prep.yc_is_stage_race is true then
        coalesce(rider.birth_date <= v_prep.yc_start_date and extract(year from age(v_prep.yc_start_date, rider.birth_date))::integer between 0 and 22, false)
      when coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'age',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'age',
          ''
        )
      ) ~ '^\d+$'
      then coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'age',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'age',
          ''
        )
      )::integer <= 21

      else false
    end as is_young_rider,

    coalesce(
      preparation_rider.start_number,

      row_number() over (
        order by
          preparation_rider.created_at,
          preparation_rider.rider_id
      )
    )::integer as start_number,

    coalesce(
      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'assigned_role',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'role_label',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'specialty',
        ''
      ),

      nullif(
        preparation_rider.race_role,
        ''
      ),

      'Rider'
    ) as role_snapshot,

    case
      when coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall',
          ''
        ),

        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall_rating',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall_rating',
          ''
        )
      ) ~ '^\d+$'
      then coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall',
          ''
        ),

        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall_rating',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall_rating',
          ''
        )
      )::integer

      else null
    end as overall_snapshot,

    false as can_view_exact_overall,

    case
      when coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall',
          ''
        ),

        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall_rating',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall_rating',
          ''
        )
      ) ~ '^\d+$'
      then
        case
          when coalesce(
            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'overall',
              ''
            ),

            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'overall_rating',
              ''
            ),

            nullif(
              to_jsonb(rider)
                ->> 'overall',
              ''
            ),

            nullif(
              to_jsonb(rider)
                ->> 'overall_rating',
              ''
            )
          )::integer >= 80
          then 'OVR 80+'

          when coalesce(
            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'overall',
              ''
            ),

            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'overall_rating',
              ''
            ),

            nullif(
              to_jsonb(rider)
                ->> 'overall',
              ''
            ),

            nullif(
              to_jsonb(rider)
                ->> 'overall_rating',
              ''
            )
          )::integer >= 60
          then 'OVR 60-80'

          else 'OVR 40-60'
        end

      else null
    end as overall_range_label

  from public.race_preparation_riders
    preparation_rider

  left join public.riders rider
    on rider.id =
      preparation_rider.rider_id

  where preparation_rider.race_preparation_id =
    v_prep.id

  order by
    preparation_rider.start_number nulls last,
    preparation_rider.created_at,
    preparation_rider.rider_id;


  get diagnostics
    v_inserted_riders = row_count;


  return jsonb_build_object(
    'success',
      true,

    'race_preparation_id',
      v_prep.id,

    'race_id',
      v_prep.race_id,

    'owner_club_id',
      v_prep.owner_club_id,

    'owner_club_name',
      v_prep.owner_club_name,

    'participating_club_id',
      v_prep.participating_club_id,

    'participating_club_name',
      v_prep.participating_club_name,

    'participant_team_synced',
      true,

    'removed_old_participant_team_rows',
      v_removed_teams,

    'removed_old_participant_rider_rows',
      v_removed_riders,

    'participant_riders_inserted',
      v_inserted_riders
  );
end;
$function$;
