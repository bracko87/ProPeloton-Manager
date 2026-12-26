CREATE OR REPLACE FUNCTION private.national_country_riders_v1(text)
 RETURNS SETOF rider_statistics_page_view
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_catalog'
AS $function$ SELECT src.id,
    src.display_name,
    src.country_code,
    src.role,
        CASE
            WHEN saturn_acl.permitted THEN src.overall
            ELSE NULL::smallint
        END AS overall,
        CASE
            WHEN saturn_acl.permitted THEN src.potential
            ELSE NULL::smallint
        END AS potential,
        CASE
            WHEN saturn_acl.permitted THEN src.sprint
            ELSE NULL::smallint
        END AS sprint,
        CASE
            WHEN saturn_acl.permitted THEN src.climbing
            ELSE NULL::smallint
        END AS climbing,
        CASE
            WHEN saturn_acl.permitted THEN src.time_trial
            ELSE NULL::smallint
        END AS time_trial,
        CASE
            WHEN saturn_acl.permitted THEN src.endurance
            ELSE NULL::smallint
        END AS endurance,
        CASE
            WHEN saturn_acl.permitted THEN src.flat
            ELSE NULL::smallint
        END AS flat,
        CASE
            WHEN saturn_acl.permitted THEN src.recovery
            ELSE NULL::smallint
        END AS recovery,
        CASE
            WHEN saturn_acl.permitted THEN src.resistance
            ELSE NULL::smallint
        END AS resistance,
        CASE
            WHEN saturn_acl.permitted THEN src.race_iq
            ELSE NULL::smallint
        END AS race_iq,
        CASE
            WHEN saturn_acl.permitted THEN src.teamwork
            ELSE NULL::smallint
        END AS teamwork,
        CASE
            WHEN saturn_acl.permitted THEN src.morale
            ELSE NULL::smallint
        END AS morale,
    src.birth_date,
        CASE
            WHEN saturn_acl.permitted THEN src.market_value
            ELSE NULL::bigint
        END AS market_value,
        CASE
            WHEN saturn_acl.permitted THEN src.salary
            ELSE NULL::integer
        END AS salary,
        CASE
            WHEN saturn_acl.permitted THEN src.contract_expires_season
            ELSE NULL::integer
        END AS contract_expires_season,
        CASE
            WHEN saturn_acl.permitted THEN src.availability_status
            ELSE NULL::text
        END AS availability_status,
        CASE
            WHEN saturn_acl.permitted THEN src.fatigue
            ELSE NULL::smallint
        END AS fatigue,
    src.image_url,
    src.club_id,
    src.club_name,
    src.club_tier,
    src.club_is_ai,
    src.club_is_active,
    src.season_points_overall,
    src.season_points_sprint,
    src.season_points_climbing
   FROM ( SELECT r.id,
            r.display_name,
            r.country_code,
            r.role,
            r.overall,
            r.potential,
            r.sprint,
            r.climbing,
            r.time_trial,
            r.endurance,
            r.flat,
            r.recovery,
            r.resistance,
            r.race_iq,
            r.teamwork,
            r.morale,
            r.birth_date,
            r.market_value,
            r.salary,
            r.contract_expires_season,
            r.availability_status,
            r.fatigue,
            r.image_url,
            roster.club_id,
            club_current_display_name_v1(c.id, c.name) AS club_name,
            c.club_tier,
            c.is_ai AS club_is_ai,
            c.is_active AS club_is_active,
            COALESCE(NULLIF(to_jsonb(r.*) ->> 'season_points_overall'::text, ''::text)::integer, NULLIF(to_jsonb(r.*) ->> 'overall_points'::text, ''::text)::integer, NULLIF(to_jsonb(r.*) ->> 'points_overall'::text, ''::text)::integer, NULLIF(to_jsonb(r.*) ->> 'season_points'::text, ''::text)::integer, NULLIF(to_jsonb(r.*) ->> 'points'::text, ''::text)::integer, 0) AS season_points_overall,
            COALESCE(NULLIF(to_jsonb(r.*) ->> 'season_points_sprint'::text, ''::text)::integer, NULLIF(to_jsonb(r.*) ->> 'sprint_points'::text, ''::text)::integer, NULLIF(to_jsonb(r.*) ->> 'points_sprint'::text, ''::text)::integer, 0) AS season_points_sprint,
            COALESCE(NULLIF(to_jsonb(r.*) ->> 'season_points_climbing'::text, ''::text)::integer, NULLIF(to_jsonb(r.*) ->> 'climbing_points'::text, ''::text)::integer, NULLIF(to_jsonb(r.*) ->> 'points_climbing'::text, ''::text)::integer, NULLIF(to_jsonb(r.*) ->> 'mountain_points'::text, ''::text)::integer, 0) AS season_points_climbing
           FROM (
            SELECT *
            FROM public.riders
            WHERE upper(country_code) = $1
        ) r
             LEFT JOIN LATERAL ( SELECT cr.club_id
                   FROM club_roster cr
                  WHERE cr.rider_id = r.id
                 LIMIT 1) roster ON true
             LEFT JOIN clubs c ON c.id = roster.club_id AND c.deleted_at IS NULL) src
     CROSS JOIN LATERAL ( SELECT private.saturn_can_view_rider_private_v1(src.id) AS permitted
         OFFSET 0) saturn_acl;$function$
;
REVOKE ALL ON FUNCTION private.national_country_riders_v1(text) FROM PUBLIC, anon, authenticated;
CREATE OR REPLACE FUNCTION public.get_my_national_team_squad_workspace_v1(p_cycle_key text DEFAULT 'season_main'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_ctx record;
  v_cycle text:=btrim(coalesce(p_cycle_key,'season_main'));
  v_today date:=public.get_current_game_date_date();
  v_response_days integer:=7;
  v_target date;
  v_final_deadline date;
  v_selection public.national_team_selection_cycles%rowtype;
  v_squad public.national_team_squads%rowtype;
begin
  if v_uid is null then
    raise exception 'Authentication required.';
  end if;

  select * into v_ctx
  from private.current_national_coach_context_v1(v_uid)
  limit 1;

  if v_ctx.association_id is null then
    return jsonb_build_object(
      'allowed',false,
      'reason','not_active_national_coach'
    );
  end if;

  if v_cycle='' or char_length(v_cycle)>80 then
    raise exception 'Invalid National Team cycle key.';
  end if;

  select coalesce(callup_response_days,7)::integer
  into v_response_days
  from public.national_association_config
  where id=true;

  v_target:=private.national_team_selection_target_event_date_v1(v_ctx.season_number,v_cycle);
  v_final_deadline:=case
    when v_target is null then null
    else v_target-3
  end;

  insert into public.national_team_selection_cycles(
    association_id,season_number,cycle_key,status,selected_rider_ids,
    target_event_date,final_squad_deadline,created_by_user_id,updated_by_user_id
  )
  values(
    v_ctx.association_id,v_ctx.season_number,v_cycle,'draft','{}'::uuid[],
    v_target,v_final_deadline,v_uid,v_uid
  )
  on conflict(association_id,season_number,cycle_key) do update
  set target_event_date=excluded.target_event_date,
      final_squad_deadline=excluded.final_squad_deadline,
      updated_at=now();

  perform private.refresh_national_team_selection_cycle_v1(
    v_ctx.association_id,v_ctx.season_number,v_cycle
  );

  select * into v_selection
  from public.national_team_selection_cycles
  where association_id=v_ctx.association_id
    and season_number=v_ctx.season_number
    and cycle_key=v_cycle;

  select * into v_squad
  from public.national_team_squads
  where association_id=v_ctx.association_id
    and season_number=v_ctx.season_number
    and cycle_key=v_cycle
  limit 1;

  return jsonb_build_object(
    'allowed',true,
    'association_id',v_ctx.association_id,
    'country_code',v_ctx.country_code,
    'season_number',v_ctx.season_number,
    'cycle_key',v_cycle,
    'current_game_date',v_today,
    'timeline',jsonb_build_object(
      'target_event_date',v_selection.target_event_date,
      'recommended_selection_lock_date',
        case
          when v_selection.target_event_date is null then null
          else v_selection.target_event_date-(coalesce(v_response_days,7)*2)
        end,
      'callup_response_days',coalesce(v_response_days,7),
      'response_deadline',v_selection.response_deadline,
      'final_squad_deadline',v_selection.final_squad_deadline
    ),
    'selection',jsonb_build_object(
      'selection_id',v_selection.id,
      'status',v_selection.status,
      'selected_rider_ids',to_jsonb(v_selection.selected_rider_ids),
      'selected_count',coalesce(cardinality(v_selection.selected_rider_ids),0),
      'locked_on',v_selection.locked_on_game_date,
      'response_deadline',v_selection.response_deadline,
      'replacement_round',v_selection.replacement_round
    ),
    'callups',coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'callup_id',c.id,
          'rider_id',c.rider_id,
          'rider_name',c.rider_name_snapshot,
          'club_id',c.club_id_snapshot,
          'club_name',c.club_name_snapshot,
          'club_owner_user_id',c.club_owner_user_id_snapshot,
          'status',c.status,
          'sent_on',c.sent_on_game_date,
          'response_deadline',c.response_deadline,
          'responded_on',c.responded_on_game_date,
          'selected',c.rider_id=any(v_selection.selected_rider_ids)
        )
        order by
          case c.status
            when 'accepted' then 0
            when 'auto_accepted' then 0
            when 'pending' then 1
            when 'declined' then 2
            else 3
          end,
          c.rider_name_snapshot
      )
      from public.national_team_callups c
      where c.association_id=v_ctx.association_id
        and c.season_number=v_ctx.season_number
        and c.cycle_key=v_cycle
    ),'[]'::jsonb),
    'squad',
      case
        when v_squad.id is null then null
        else jsonb_build_object(
          'squad_id',v_squad.id,
          'status',v_squad.status,
          'squad_size',v_squad.squad_size,
          'confirmed_on',v_squad.confirmed_on_game_date,
          'duty_start_date',v_squad.duty_start_date,
          'duty_end_date',v_squad.duty_end_date,
          'members',coalesce((
            select jsonb_agg(
              jsonb_build_object(
                'rider_id',m.rider_id,
                'rider_name',m.rider_name_snapshot,
                'club_id',m.club_id_snapshot,
                'club_name',m.club_name_snapshot,
                'squad_role',m.squad_role
              )
              order by m.rider_name_snapshot
            )
            from public.national_team_squad_members m
            where m.squad_id=v_squad.id
          ),'[]'::jsonb)
        )
      end,
    'riders',coalesce((
      with national_ranking as materialized (
        select rider_id, national_rank from public.preview_national_ranking_v1(v_ctx.country_code,v_today)
      )
      select jsonb_agg(
        jsonb_build_object(
          'rider_id',r.id,
          'rider_name',coalesce(
            nullif(concat_ws(' ',nullif(btrim(ri.first_name),''),nullif(btrim(ri.last_name),'')),''),
            r.display_name
          ),
          'image_url',r.image_url,
          'country_code',r.country_code,
          'role',r.role::text,
          'age_years',extract(year from age(v_today,r.birth_date))::integer,
          'club_id',r.club_id,
          'club_name',r.club_name,
          'club_country_code',(select c.country_code from public.clubs c where c.id=r.club_id),
          'club_is_ai',r.club_is_ai,
          'availability_status',r.availability_status,
          'fatigue',r.fatigue,
          'season_points',r.season_points_overall,
          'season_points_sprint',r.season_points_sprint,
          'season_points_climbing',r.season_points_climbing,
          'national_rank',rk.national_rank,
          'uci_rank',uci.international_rank,
          'overall_range',jsonb_build_object(
            'min',lower(private.national_coach_masked_overall_bounds_v1(
              r.id,r.overall::integer,v_ctx.season_number
            )),
            'max',upper(private.national_coach_masked_overall_bounds_v1(
              r.id,r.overall::integer,v_ctx.season_number
            ))-1
          ),
          'skills',jsonb_build_object(
            'sprint',r.sprint,
            'climbing',r.climbing,
            'time_trial',r.time_trial,
            'endurance',r.endurance,
            'flat',r.flat,
            'recovery',r.recovery,
            'resistance',r.resistance,
            'race_iq',r.race_iq,
            'teamwork',r.teamwork
          ),
          'selection_scores',jsonb_build_object(
            'overall',
              round((
                r.flat*0.12+
                r.climbing*0.14+
                r.time_trial*0.12+
                r.sprint*0.10+
                r.endurance*0.14+
                r.recovery*0.10+
                r.resistance*0.10+
                r.race_iq*0.10+
                r.teamwork*0.08
              )::numeric,1),
            'flat',
              round((
                r.flat*0.35+
                r.sprint*0.20+
                r.endurance*0.20+
                r.race_iq*0.15+
                r.teamwork*0.10
              )::numeric,1),
            'climbing',
              round((
                r.climbing*0.40+
                r.endurance*0.25+
                r.recovery*0.15+
                r.race_iq*0.10+
                r.teamwork*0.10
              )::numeric,1),
            'time_trial',
              round((
                r.time_trial*0.45+
                r.flat*0.20+
                r.endurance*0.20+
                r.resistance*0.15
              )::numeric,1)
          ),
          'race_condition',jsonb_build_object(
            'race_sharpness',rc.race_sharpness,
            'last_raced_on',rc.last_raced_on,
            'race_days_last_14',rc.race_days_last_14
          ),
          'selected',r.id=any(v_selection.selected_rider_ids)
        )
        order by uci.international_rank nulls last,r.season_points_overall desc nulls last,
          coalesce(
            nullif(concat_ws(' ',nullif(btrim(ri.first_name),''),nullif(btrim(ri.last_name),'')),''),
            r.display_name
          )
      )
      from private.national_country_riders_v1(
            v_ctx.country_code
        ) r
      join public.riders ri on ri.id=r.id
      left join public.rider_race_condition rc on rc.rider_id=r.id
      left join public.rider_international_points_by_season_v1 uci
        on uci.rider_id=r.id
       and uci.season_year=public.team_ranking_get_current_season_year_v1()
      left join national_ranking rk on rk.rider_id=r.id
      where upper(r.country_code)=v_ctx.country_code
        and not exists (
          select 1
          from public.national_association_race_team_identities nti
          where nti.technical_club_id=r.club_id
        )
    ),'[]'::jsonb)
  );
end;
$function$
;
