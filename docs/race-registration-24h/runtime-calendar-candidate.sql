-- DRAFT ONLY. Apply to disposable DB after runtime-rollout-candidate.sql and before runtime-security-candidate.sql.
-- v2 uses exact canonical UTC game timestamps; legacy date ordinal (360-day) is unchanged.
BEGIN;
DO $baseline$
BEGIN
  IF md5(pg_get_functiondef('public.fill_race_ai_teams_v1(uuid)'::regprocedure)) IS DISTINCT FROM '5d97720280e2bca0001028d96354901a' THEN RAISE EXCEPTION 'Registration calendar baseline changed: fill_race_ai_teams_v1'; END IF;
  IF md5(pg_get_functiondef('public.finalize_race_team_list_announcement_v1(uuid)'::regprocedure)) IS DISTINCT FROM '713ab59cbf273bc7c17482006fe6692e' THEN RAISE EXCEPTION 'Registration calendar baseline changed: finalize_race_team_list_announcement_v1'; END IF;
  IF md5(pg_get_functiondef('public.get_race_application_preview_v1(uuid,uuid)'::regprocedure)) IS DISTINCT FROM 'a5486e3ca89b03d69c50244682cce6aa' THEN RAISE EXCEPTION 'Registration calendar baseline changed: get_race_application_preview_v1'; END IF;
  IF md5(pg_get_functiondef('public.process_backlog_application_deadlines_split_one_v1(date,integer)'::regprocedure)) IS DISTINCT FROM '1be5c3c5f6537c51add44a61bd22cff7' THEN RAISE EXCEPTION 'Registration calendar baseline changed: process_backlog_application_deadlines_split_one_v1'; END IF;
  IF md5(pg_get_functiondef('public.process_due_team_list_announcements_v1()'::regprocedure)) IS DISTINCT FROM '7bfca78f0a9eaf39ce9e20ccd0c0a48e' THEN RAISE EXCEPTION 'Registration calendar baseline changed: process_due_team_list_announcements_v1'; END IF;
  IF md5(pg_get_functiondef('public.process_race_application_deadlines_v1_legacy_before_preselectio()'::regprocedure)) IS DISTINCT FROM '656a350f465a2c1d3000d9e56dff729d' THEN RAISE EXCEPTION 'Registration calendar baseline changed: process_race_application_deadlines_v1_legacy_before_preselectio'; END IF;
  IF md5(pg_get_functiondef('public.submit_race_application_pre_uwt_policy_v1(uuid,uuid)'::regprocedure)) IS DISTINCT FROM '54ef61afb7a727e794d969864aca3b04' THEN RAISE EXCEPTION 'Registration calendar baseline changed: submit_race_application_pre_uwt_policy_v1'; END IF;
  IF md5(pg_get_functiondef('public.sync_race_application_statuses_v1()'::regprocedure)) IS DISTINCT FROM '41069ebcdc280a85b21086db961aa705' THEN RAISE EXCEPTION 'Registration calendar baseline changed: sync_race_application_statuses_v1'; END IF;
END $baseline$;
CREATE OR REPLACE FUNCTION private.registration_v2_status_at(p_timeline jsonb,p_race_metadata jsonb,p_end date,p_now timestamp,p_existing text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog' AS $$
 SELECT CASE
   WHEN p_now IS NULL OR p_timeline->>'application_open_game_at' IS NULL OR p_timeline->>'application_close_game_at' IS NULL OR p_timeline->>'stage1_start_game_at' IS NULL THEN p_existing
   WHEN p_now::date>p_end THEN 'race_finished'
   WHEN p_now>=(p_timeline->>'stage1_start_game_at')::timestamp THEN 'race_active'
   WHEN coalesce(p_race_metadata->>'team_list_announcement_finalized','false') IN ('true','1','yes') THEN 'closed'
   WHEN p_now<(p_timeline->>'application_open_game_at')::timestamp THEN 'not_open'
   WHEN p_now<(p_timeline->>'application_close_game_at')::timestamp THEN 'open'
   ELSE 'closed' END
$$;
CREATE OR REPLACE FUNCTION private.registration_v2_can_fill(p_race_id uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path TO 'public','private','pg_temp' AS $$
 SELECT coalesce((SELECT
   (public.get_current_game_timestamp() AT TIME ZONE 'UTC') >= (rr.metadata #>> '{registration_v2,final_team_list_game_at}')::timestamp
   AND NOT EXISTS(SELECT 1 FROM public.race_team_entries e WHERE e.race_id=p_race_id AND e.entry_source='user'
       AND NOT e.is_ai_filler AND e.status IN ('applied','under_review','provisionally_accepted','submitted','pending','application_submitted'))
   FROM public.race_entry_rules rr WHERE rr.race_id=p_race_id),false)
$$;
REVOKE ALL ON FUNCTION private.registration_v2_status_at(jsonb,jsonb,date,timestamp,text),private.registration_v2_can_fill(uuid) FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION public.submit_race_application_pre_uwt_policy_v1(p_race_id uuid, p_club_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club_id uuid;
  v_race record;
  v_rule record;
  v_current record;
  v_today_ordinal integer;
  v_open_ordinal integer;
  v_close_ordinal integer;
  v_score integer;
  v_existing record;
  v_entry_id uuid;
begin
  v_club_id := p_club_id;
  if v_club_id is null then
    select public.get_my_primary_club_id() into v_club_id;
  end if;
  if v_club_id is null then
    return jsonb_build_object('success',false,'error','club_not_found');
  end if;

  -- Authenticated callers may submit only for an owned live club.
  if auth.uid() is null then
    return jsonb_build_object('success',false,'error','auth_required');
  end if;
  if public.saturn_test_account_requires_guard_v1()
      and not public.saturn_test_account_can_mutate_v1(v_club_id) then
    return jsonb_build_object('success',false,'error','test_account_ineligible_or_expired');
  end if;
  if not exists(select 1 from public.clubs c where c.id=v_club_id
      and c.owner_user_id=auth.uid() and c.deleted_at is null and c.is_active is true
      and c.is_ai is false) then
    return jsonb_build_object('success',false,'error','club_access_denied');
  end if;

  select * into v_race from public.races where id=p_race_id;
  if not found then return jsonb_build_object('success',false,'error','race_not_found'); end if;

  if not public.club_race_application_allowed_v1(p_race_id) then
    return jsonb_build_object('success',false,'error','club_applications_not_allowed','can_apply',false,'race_id',p_race_id,'message','Club applications are unavailable for national qualifications, national championships and national-team competitions.');
  end if;

  perform * from public.recalculate_race_entry_deadlines_v1(p_race_id);
  select * into v_rule from public.race_entry_rules where race_id=p_race_id limit 1;
  if not found then return jsonb_build_object('success',false,'error','race_entry_rules_not_found'); end if;

  select * into v_current from public.get_current_game_date_parts() limit 1;
  v_today_ordinal := public.game_date_ordinal_v1(v_current.season_number,v_current.month_number,v_current.day_number);
  v_open_ordinal := public.game_date_ordinal_v1(v_rule.applications_open_season_number,v_rule.applications_open_month_number,v_rule.applications_open_day_number);
  v_close_ordinal := public.game_date_ordinal_v1(v_rule.applications_close_season_number,v_rule.applications_close_month_number,v_rule.applications_close_day_number);

  if (private.registration_v2_enabled(p_race_id) and
       ((public.get_current_game_timestamp() AT TIME ZONE 'UTC') is null or
        (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < (v_rule.metadata #>> '{registration_v2,application_open_game_at}')::timestamp))
     or (not private.registration_v2_enabled(p_race_id) and v_today_ordinal < v_open_ordinal) then
    return jsonb_build_object(
      'success',false,'error','applications_not_open_yet',
      'applications_open',public.game_date_display_v1(
        v_rule.applications_open_season_number,v_rule.applications_open_month_number,v_rule.applications_open_day_number
      )
    );
  end if;

  if (private.registration_v2_enabled(p_race_id) and
       ((public.get_current_game_timestamp() AT TIME ZONE 'UTC') is null or
        (public.get_current_game_timestamp() AT TIME ZONE 'UTC') >= (v_rule.metadata #>> '{registration_v2,application_close_game_at}')::timestamp
        or v_rule.applications_status not in ('not_open','open','scheduled')))
     or (not private.registration_v2_enabled(p_race_id) and v_today_ordinal >= v_close_ordinal) then
    return jsonb_build_object(
      'success',false,'error','applications_closed',
      'applications_close',public.game_date_display_v1(
        v_rule.applications_close_season_number,v_rule.applications_close_month_number,v_rule.applications_close_day_number
      )
    );
  end if;

  select * into v_existing
  from public.race_team_entries
  where race_id=p_race_id and club_id=v_club_id
  limit 1;
  if found then
    return jsonb_build_object('success',false,'error','application_already_exists','status',v_existing.status);
  end if;

  v_score := public.get_or_create_club_race_commitment_score_v1(v_club_id);

  insert into public.race_team_entries(
    race_id,club_id,status,commitment_score_snapshot,decision_reason,created_at,updated_at
  ) values (
    p_race_id,v_club_id,'under_review',v_score,
    case
      when private.registration_v2_enabled(p_race_id) then 'Application received. Final selection follows the published registration timeline.'
      when lower(coalesce(v_race.metadata->>'application_preselection_completed','false')) in ('true','1','yes')
        then 'Application received after the 30-day preliminary review. This team is in the late waitlist pool and cannot displace protected provisional teams.'
      else 'Application received. Final decision will be made by the race application review process.'
    end,
    now(),now()
  ) returning id into v_entry_id;

  return jsonb_build_object(
    'success',true,
    'race_id',p_race_id,
    'club_id',v_club_id,
    'race_team_entry_id',v_entry_id,
    'status','under_review',
    'race_commitment_score',v_score,
    'preselection_already_completed',case when private.registration_v2_enabled(p_race_id) then coalesce((public.get_current_game_timestamp() AT TIME ZONE 'UTC') >= (v_rule.metadata#>>'{registration_v2,preliminary_game_at}')::timestamp,false) else lower(coalesce(v_race.metadata->>'application_preselection_completed','false')) in ('true','1','yes') end,
    'message','Race application submitted.'
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.sync_race_application_statuses_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current record;
  v_today_ordinal integer;
  v_future_races_reset integer := 0;
  v_application_rows_updated integer := 0;
begin
  select * into v_current
  from public.get_current_game_date_parts()
  limit 1;

  if not found then
    return jsonb_build_object('success',false,'error','current_game_date_not_found');
  end if;

  v_today_ordinal := public.game_date_ordinal_v1(
    v_current.season_number,
    v_current.month_number,
    v_current.day_number
  );

  with current_date_value as (
    select make_date(
      1999 + v_current.season_number,
      v_current.month_number,
      v_current.day_number
    ) as current_game_date
  )
  update public.races r
  set status='scheduled',updated_at=now()
  from current_date_value cd
  where r.start_date > cd.current_game_date
    and r.status in ('completed','finished','race_finished');

  get diagnostics v_future_races_reset = row_count;

  update public.race_entry_rules rer
  set applications_status = case
       when rer.metadata #>> '{registration_v2,version}'='2' and r.status in ('scheduled','active')
         then private.registration_v2_status_at(rer.metadata->'registration_v2',r.metadata,coalesce(r.end_date,r.start_date)::date,(public.get_current_game_timestamp() AT TIME ZONE 'UTC'),rer.applications_status)
      when lower(trim(coalesce(r.status::text,''))) in ('completed','finished','race_finished','complete')
        then 'race_finished'
      when v_today_ordinal > public.game_date_ordinal_v1(
        extract(year from coalesce(r.end_date,r.start_date))::integer-1999,
        extract(month from coalesce(r.end_date,r.start_date))::integer,
        extract(day from coalesce(r.end_date,r.start_date))::integer
      ) then 'race_finished'
      when public.get_current_game_timestamp()::timestamp without time zone >= coalesce(
        (
          select rs.stage_date::timestamp + make_interval(
            hours=>coalesce(rs.planned_start_hour_number,r.planned_start_hour_number,12),
            mins=>coalesce(rs.planned_start_minute,r.planned_start_minute,0)
          )
          from public.race_stages rs
          where rs.race_id=r.id
          order by rs.stage_number
          limit 1
        ),
        r.start_date::timestamp + make_interval(
          hours=>coalesce(r.planned_start_hour_number,12),
          mins=>coalesce(r.planned_start_minute,0)
        )
      )
      and v_today_ordinal >= public.game_date_ordinal_v1(
        extract(year from r.start_date)::integer-1999,
        extract(month from r.start_date)::integer,
        extract(day from r.start_date)::integer
      )
      and v_today_ordinal <= public.game_date_ordinal_v1(
        extract(year from coalesce(r.end_date,r.start_date))::integer-1999,
        extract(month from coalesce(r.end_date,r.start_date))::integer,
        extract(day from coalesce(r.end_date,r.start_date))::integer
      ) then 'race_active'
      when lower(coalesce(r.metadata->>'team_list_announcement_finalized','false')) in ('true','1','yes')
        then 'closed'
      when v_today_ordinal < public.game_date_ordinal_v1(
        rer.applications_open_season_number,
        rer.applications_open_month_number,
        rer.applications_open_day_number
      ) then 'not_open'
      when v_today_ordinal < public.game_date_ordinal_v1(
        rer.applications_close_season_number,
        rer.applications_close_month_number,
        rer.applications_close_day_number
      ) then 'open'
      else 'closed'
    end,
    updated_at=now()
  from public.races r
  where r.id=rer.race_id
    and rer.applications_open_season_number is not null
    and rer.applications_open_month_number is not null
    and rer.applications_open_day_number is not null
    and rer.applications_close_season_number is not null
    and rer.applications_close_month_number is not null
    and rer.applications_close_day_number is not null;

  get diagnostics v_application_rows_updated = row_count;

  return jsonb_build_object(
    'success',true,
    'current_game_date',public.game_date_display_v1(
      v_current.season_number,v_current.month_number,v_current.day_number
    ),
    'future_races_reset_to_scheduled',v_future_races_reset,
    'application_status_rows_updated',v_application_rows_updated,
    'close_day_is_first_closed_day',true
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_race_application_deadlines_v1_legacy_before_preselectio()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current record;
  v_today_ordinal integer;

  v_race record;
  v_review_result jsonb;
  v_ai_fill_result jsonb;

  v_status_updated integer := 0;

  v_checked_races integer := 0;
  v_reviewed_races integer := 0;
  v_not_due_races integer := 0;
  v_errors integer := 0;

  v_total_new_accepted integer := 0;
  v_total_new_declined integer := 0;

  v_ai_fill_checked_races integer := 0;
  v_ai_fill_races integer := 0;
  v_ai_entries_added integer := 0;

  v_results jsonb := '[]'::jsonb;
  v_ai_results jsonb := '[]'::jsonb;
begin
  select *
  into v_current
  from public.get_current_game_date_parts()
  limit 1;

  if not found then
    return jsonb_build_object(
      'success', false,
      'error', 'current_game_date_not_found'
    );
  end if;

  v_today_ordinal := public.game_date_ordinal_v1(
    v_current.season_number,
    v_current.month_number,
    v_current.day_number
  );

  -- Repair newly imported races with missing deadline fields.
  for v_race in
    select rer.race_id
    from public.race_entry_rules rer
    where rer.application_deadline_policy is null
       or rer.team_list_announcement_season_number is null
       or rer.team_list_announcement_month_number is null
       or rer.team_list_announcement_day_number is null
       or rer.rider_submission_deadline_season_number is null
       or rer.rider_submission_deadline_month_number is null
       or rer.rider_submission_deadline_day_number is null
       or rer.ai_fill_deadline_season_number is null
       or rer.ai_fill_deadline_month_number is null
       or rer.ai_fill_deadline_day_number is null
  loop
    perform *
    from public.recalculate_race_entry_deadlines_v1(v_race.race_id);
  end loop;

  -- Update frontend application status using current in-game date.
  update public.race_entry_rules rer
  set
    applications_status = case
       when rer.metadata #>> '{registration_v2,version}'='2' and r.status in ('scheduled','active')
         then private.registration_v2_status_at(rer.metadata->'registration_v2',r.metadata,coalesce(r.end_date,r.start_date)::date,(public.get_current_game_timestamp() AT TIME ZONE 'UTC'),rer.applications_status)
      -- Preserve lifecycle completion on the race end date.
      when lower(trim(coalesce(r.status::text, ''))) in (
        'completed', 'finished', 'race_finished', 'complete'
      ) then 'race_finished'
      when v_today_ordinal > public.game_date_ordinal_v1(
        extract(year from coalesce(r.end_date, r.start_date))::integer - 1999,
        extract(month from coalesce(r.end_date, r.start_date))::integer,
        extract(day from coalesce(r.end_date, r.start_date))::integer
      )
        then 'race_finished'

      when public.get_current_game_timestamp()::timestamp without time zone >= coalesce(
        (
          select rs.stage_date::timestamp
            + make_interval(
                hours => coalesce(rs.planned_start_hour_number, r.planned_start_hour_number, 12),
                mins => coalesce(rs.planned_start_minute, r.planned_start_minute, 0)
              )
          from public.race_stages rs
          where rs.race_id = r.id
          order by rs.stage_number
          limit 1
        ),
        r.start_date::timestamp
          + make_interval(
              hours => coalesce(r.planned_start_hour_number, 12),
              mins => coalesce(r.planned_start_minute, 0)
            )
      )
      and v_today_ordinal >= public.game_date_ordinal_v1(
        extract(year from r.start_date)::integer - 1999,
        extract(month from r.start_date)::integer,
        extract(day from r.start_date)::integer
      )
      and v_today_ordinal <= public.game_date_ordinal_v1(
        extract(year from coalesce(r.end_date, r.start_date))::integer - 1999,
        extract(month from coalesce(r.end_date, r.start_date))::integer,
        extract(day from coalesce(r.end_date, r.start_date))::integer
      )
        then 'race_active'

      when lower(coalesce(r.metadata ->> 'team_list_announcement_finalized', 'false')) in ('true', '1', 'yes')
        then 'closed'

      when v_today_ordinal < public.game_date_ordinal_v1(
        rer.applications_open_season_number,
        rer.applications_open_month_number,
        rer.applications_open_day_number
      )
        then 'not_open'

      when v_today_ordinal <= public.game_date_ordinal_v1(
        rer.applications_close_season_number,
        rer.applications_close_month_number,
        rer.applications_close_day_number
      )
        then 'open'

      else 'closed'
    end,
    updated_at = now()
  from public.races r
  where r.id = rer.race_id
    and rer.applications_open_season_number is not null
    and rer.applications_open_month_number is not null
    and rer.applications_open_day_number is not null
    and rer.applications_close_season_number is not null
    and rer.applications_close_month_number is not null
    and rer.applications_close_day_number is not null;

  get diagnostics v_status_updated = row_count;

  -- Review due user applications.
  for v_race in
    select
      r.id as race_id,
      r.name as race_name
    from public.races r
    join public.race_entry_rules rer
      on rer.race_id = r.id
    where (case when rer.metadata #>> '{registration_v2,version}'='2'
       then (public.get_current_game_timestamp() AT TIME ZONE 'UTC') >= (rer.metadata #>> '{registration_v2,final_team_list_game_at}')::timestamp
        and (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < (rer.metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp
       else public.game_date_ordinal_v1(
      rer.team_list_announcement_season_number,
      rer.team_list_announcement_month_number,
      rer.team_list_announcement_day_number
    ) <= v_today_ordinal end)
    and (case when rer.metadata #>> '{registration_v2,version}'='2'
       then (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < (rer.metadata #>> '{registration_v2,stage1_start_game_at}')::timestamp
       else public.game_date_ordinal_v1(
      extract(year from r.start_date)::integer - 1999,
      extract(month from r.start_date)::integer,
      extract(day from r.start_date)::integer
    ) > v_today_ordinal end)
    and exists (
      select 1
      from public.race_team_entries rte
      where rte.race_id = r.id
        and rte.status in ('applied', 'under_review')
        and coalesce(rte.is_ai_filler, false) is false
    )
    order by r.start_date, r.name
  loop
    v_checked_races := v_checked_races + 1;

    begin
      select public.review_race_applications_v1(v_race.race_id, false)
      into v_review_result;

      if coalesce((v_review_result ->> 'success')::boolean, false) then
        v_reviewed_races := v_reviewed_races + 1;
        v_total_new_accepted := v_total_new_accepted + coalesce((v_review_result ->> 'new_accepted')::integer, 0);
        v_total_new_declined := v_total_new_declined + coalesce((v_review_result ->> 'new_declined')::integer, 0);
      else
        v_not_due_races := v_not_due_races + 1;
      end if;

      v_results := v_results || jsonb_build_array(v_review_result);

    exception when others then
      v_errors := v_errors + 1;

      v_results := v_results || jsonb_build_array(
        jsonb_build_object(
          'success', false,
          'race_id', v_race.race_id,
          'race_name', v_race.race_name,
          'error', sqlerrm
        )
      );
    end;
  end loop;

  -- Fill AI teams for races whose final team list date has passed and race has not started.
  for v_race in
    select
      r.id as race_id,
      r.name as race_name
    from public.races r
    join public.race_entry_rules rer
      on rer.race_id = r.id
    where (case when rer.metadata #>> '{registration_v2,version}'='2'
       then (public.get_current_game_timestamp() AT TIME ZONE 'UTC') >= (rer.metadata #>> '{registration_v2,final_team_list_game_at}')::timestamp
        and (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < (rer.metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp
       else public.game_date_ordinal_v1(
      rer.team_list_announcement_season_number,
      rer.team_list_announcement_month_number,
      rer.team_list_announcement_day_number
    ) <= v_today_ordinal end)
    and (case when rer.metadata #>> '{registration_v2,version}'='2'
       then (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < (rer.metadata #>> '{registration_v2,stage1_start_game_at}')::timestamp
       else public.game_date_ordinal_v1(
      extract(year from r.start_date)::integer - 1999,
      extract(month from r.start_date)::integer,
      extract(day from r.start_date)::integer
    ) > v_today_ordinal end)
    and (
      select count(*)
      from public.race_team_entries rte
      where rte.race_id = r.id
        and rte.status = 'accepted'
    ) < coalesce(rer.target_teams, rer.min_teams, rer.max_teams, 12)
    order by r.start_date, r.name
  loop
    v_ai_fill_checked_races := v_ai_fill_checked_races + 1;

    begin
      select public.fill_race_ai_teams_v1(v_race.race_id)
      into v_ai_fill_result;

      if coalesce((v_ai_fill_result ->> 'success')::boolean, false) then
        v_ai_fill_races := v_ai_fill_races + 1;
        v_ai_entries_added := v_ai_entries_added + coalesce((v_ai_fill_result ->> 'ai_entries_added')::integer, 0);
      end if;

      v_ai_results := v_ai_results || jsonb_build_array(v_ai_fill_result);

    exception when others then
      v_errors := v_errors + 1;

      v_ai_results := v_ai_results || jsonb_build_array(
        jsonb_build_object(
          'success', false,
          'race_id', v_race.race_id,
          'race_name', v_race.race_name,
          'error', sqlerrm
        )
      );
    end;
  end loop;

  return jsonb_build_object(
    'success', true,
    'current_game_date', public.game_date_display_v1(
      v_current.season_number,
      v_current.month_number,
      v_current.day_number
    ),
    'application_status_rows_updated', v_status_updated,

    'checked_races', v_checked_races,
    'reviewed_races', v_reviewed_races,
    'not_due_races', v_not_due_races,
    'errors', v_errors,
    'new_accepted', v_total_new_accepted,
    'new_declined', v_total_new_declined,
    'review_results', v_results,

    'ai_fill_checked_races', v_ai_fill_checked_races,
    'ai_fill_races', v_ai_fill_races,
    'ai_entries_added', v_ai_entries_added,
    'ai_fill_results', v_ai_results
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_due_team_list_announcements_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current record;
  v_today_ordinal integer;

  v_closed_application_rows integer := 0;

  v_race record;
  v_review_result jsonb;
  v_ai_fill_result jsonb;
  v_trim_result jsonb;
  v_captain_finalization_result jsonb;

  v_accepted_after_review integer := 0;
  v_ai_after_review integer := 0;

  v_accepted_after integer := 0;
  v_ai_after integer := 0;

  v_checked_races integer := 0;
  v_reviewed_races integer := 0;
  v_ai_fill_races integer := 0;
  v_trimmed_races integer := 0;
  v_finalized_races integer := 0;
  v_finalization_failures integer := 0;

  v_results jsonb := '[]'::jsonb;
begin
  select *
  into v_current
  from public.get_current_game_date_parts()
  limit 1;

  if not found then
    return jsonb_build_object(
      'success', false,
      'error', 'current_game_date_not_found'
    );
  end if;

  v_today_ordinal := public.game_date_ordinal_v1(
    v_current.season_number,
    v_current.month_number,
    v_current.day_number
  );

  /*
   * Step 1:
   * Close applications for all scheduled races whose team-list
   * announcement date has been reached.
   */
  update public.race_entry_rules rules
  set
    applications_status = 'closed',
    updated_at = now()
  from public.races race
  where race.id = rules.race_id
    and race.status = 'scheduled'

    /*
     * Never regress lifecycle states such as race_active or race_finished
     * back to closed merely because races.status is still legacy-scheduled.
     */
    and lower(coalesce(rules.applications_status, 'not_open')) in (
      'not_open',
      'open'
    )

    /*
     * Team-list finalization is only valid before the race starts.
     */
    and (case when rules.metadata #>> '{registration_v2,version}'='2'
       then (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < (rules.metadata #>> '{registration_v2,stage1_start_game_at}')::timestamp
       else public.game_date_ordinal_v1(
      extract(year from race.start_date)::integer - 1999,
      extract(month from race.start_date)::integer,
      extract(day from race.start_date)::integer
    ) > v_today_ordinal end)

    and rules.team_list_announcement_season_number is not null
    and rules.team_list_announcement_month_number is not null
    and rules.team_list_announcement_day_number is not null
    and (case when rules.metadata #>> '{registration_v2,version}'='2'
       then (public.get_current_game_timestamp() AT TIME ZONE 'UTC') >= (rules.metadata #>> '{registration_v2,final_team_list_game_at}')::timestamp
        and (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < (rules.metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp
       else public.game_date_ordinal_v1(
      rules.team_list_announcement_season_number,
      rules.team_list_announcement_month_number,
      rules.team_list_announcement_day_number
    ) <= v_today_ordinal end);

  get diagnostics v_closed_application_rows = row_count;

  /*
   * Step 2:
   * Process due races that have not yet completed the official team-list
   * captain/number finalization.
   */
  for v_race in
    select
      race.id as race_id,
      race.name as race_name,
      rules.applications_status,
      rules.min_teams,
      rules.target_teams,
      rules.max_teams,

      count(entry.id) filter (
        where entry.status = 'accepted'
      )::integer as accepted_before,

      count(entry.id) filter (
        where entry.status = 'accepted'
          and coalesce(entry.is_ai_filler, false) = true
      )::integer as ai_before,

      count(entry.id) filter (
        where entry.entry_source = 'user'
          and entry.status in (
            'applied',
            'submitted',
            'pending',
            'application_submitted'
          )
          or (entry.entry_source='user' and rules.metadata #>> '{registration_v2,version}'='2' and entry.status in ('under_review','provisionally_accepted'))
      )::integer as unresolved_user_applications_before

    from public.races race

    join public.race_entry_rules rules
      on rules.race_id = race.id

    left join public.race_team_entries entry
      on entry.race_id = race.id

    where race.status = 'scheduled'

      /*
       * Only the actual post-announcement/pre-race state is eligible.
       * This excludes race_active and race_finished even when the legacy
       * races.status column still says scheduled.
       */
      and lower(coalesce(rules.applications_status, '')) = 'closed'

      and (case when rules.metadata #>> '{registration_v2,version}'='2'
       then (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < (rules.metadata #>> '{registration_v2,stage1_start_game_at}')::timestamp
       else public.game_date_ordinal_v1(
        extract(year from race.start_date)::integer - 1999,
        extract(month from race.start_date)::integer,
        extract(day from race.start_date)::integer
      ) > v_today_ordinal end)

      and rules.team_list_announcement_season_number is not null
      and rules.team_list_announcement_month_number is not null
      and rules.team_list_announcement_day_number is not null

      and (case when rules.metadata #>> '{registration_v2,version}'='2'
       then (public.get_current_game_timestamp() AT TIME ZONE 'UTC') >= (rules.metadata #>> '{registration_v2,final_team_list_game_at}')::timestamp
        and (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < (rules.metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp
       else public.game_date_ordinal_v1(
        rules.team_list_announcement_season_number,
        rules.team_list_announcement_month_number,
        rules.team_list_announcement_day_number
      ) <= v_today_ordinal end)

      and lower(
        coalesce(
          race.metadata ->> 'team_list_announcement_finalized',
          'false'
        )
      ) not in ('true', '1', 'yes')

    group by
      race.id,
      race.name,
      rules.applications_status,
      rules.min_teams,
      rules.target_teams,
      rules.max_teams

    order by
      race.start_date,
      race.name
    limit 1
  loop
    v_checked_races := v_checked_races + 1;

    /*
     * Step 3:
     * Review unresolved human/user applications before AI fill.
     */
    if coalesce(v_race.unresolved_user_applications_before, 0) > 0 then
      select public.review_race_applications_v1(
        v_race.race_id,
        true
      )
      into v_review_result;

      if private.registration_v2_enabled(v_race.race_id) and coalesce((v_review_result->>'success')::boolean,false) is not true then
        v_finalization_failures := v_finalization_failures+1;
        continue;
      end if;
      v_reviewed_races := v_reviewed_races + 1;
    else
      v_review_result := jsonb_build_object(
        'success', true,
        'skipped', true,
        'reason', 'no_unresolved_user_applications'
      );
    end if;

    /*
     * Step 4:
     * Recount after human review.
     */
    select
      count(entry.id) filter (
        where entry.status = 'accepted'
      )::integer,

      count(entry.id) filter (
        where entry.status = 'accepted'
          and coalesce(entry.is_ai_filler, false) = true
      )::integer

    into
      v_accepted_after_review,
      v_ai_after_review

    from public.race_team_entries entry
    where entry.race_id = v_race.race_id;

    /*
     * Step 5:
     * Fill AI only when still below target.
     *
     * fill_race_ai_teams_v1 assigns the AI riders before returning.
     */
    if v_accepted_after_review < coalesce(
      v_race.target_teams,
      v_race.max_teams,
      v_race.min_teams,
      0
    ) then
      select public.fill_race_ai_teams_v1(
        v_race.race_id
      )
      into v_ai_fill_result;

      v_ai_fill_races := v_ai_fill_races + 1;
    else
      /*
       * Even when no new team is required, make sure existing accepted AI
       * teams have their complete rider reservations before finalization.
       */
      select public.assign_ai_riders_to_race_v1(
        v_race.race_id
      )
      into v_ai_fill_result;
    end if;

    /*
     * Step 6:
     * Remove surplus AI filler teams after human decisions.
     */
    select public.trim_ai_filler_teams_to_target_v1(
      v_race.race_id
    )
    into v_trim_result;

    if coalesce(
      (v_trim_result ->> 'deleted_surplus_ai_entries')::integer,
      0
    ) > 0 then
      v_trimmed_races := v_trimmed_races + 1;
    end if;

    /*
     * Step 7:
     * Final recount after review, AI fill, rider assignment and trim.
     */
    select
      count(entry.id) filter (
        where entry.status = 'accepted'
      )::integer,

      count(entry.id) filter (
        where entry.status = 'accepted'
          and coalesce(entry.is_ai_filler, false) = true
      )::integer

    into
      v_accepted_after,
      v_ai_after

    from public.race_team_entries entry
    where entry.race_id = v_race.race_id;

    /*
     * Step 8 — NEW:
     * Final official captain and number assignment.
     *
     * This happens only after the complete team list and all rider rows are
     * ready. The finalizer verifies every accepted team and freezes the
     * result in races.metadata.
     */
    begin
      select public.finalize_race_team_list_announcement_v1(
        v_race.race_id
      )
      into v_captain_finalization_result;

      v_finalized_races := v_finalized_races + 1;

    exception
      when others then
        v_finalization_failures := v_finalization_failures + 1;

        v_captain_finalization_result := jsonb_build_object(
          'success', false,
          'race_id', v_race.race_id,
          'error', sqlerrm,
          'will_retry_on_next_scheduler_run', true
        );
    end;

    v_results :=
      v_results
      || jsonb_build_array(
        jsonb_build_object(
          'race_id', v_race.race_id,
          'race_name', v_race.race_name,
          'applications_status_after_close',
            v_race.applications_status,
          'min_teams', v_race.min_teams,
          'target_teams', v_race.target_teams,
          'max_teams', v_race.max_teams,

          'accepted_before', v_race.accepted_before,
          'ai_before', v_race.ai_before,
          'unresolved_user_applications_before',
            v_race.unresolved_user_applications_before,

          'review_result', v_review_result,
          'accepted_after_review', v_accepted_after_review,
          'ai_after_review', v_ai_after_review,

          'ai_fill_result', v_ai_fill_result,
          'trim_result', v_trim_result,

          'accepted_after', v_accepted_after,
          'ai_after', v_ai_after,

          'captain_finalization_result',
            v_captain_finalization_result
        )
      );
  end loop;

  return jsonb_build_object(
    'success', v_finalization_failures = 0,

    'current_game_date', public.game_date_display_v1(
      v_current.season_number,
      v_current.month_number,
      v_current.day_number
    ),

    'closed_application_rows', v_closed_application_rows,
    'checked_races', v_checked_races,
    'reviewed_races', v_reviewed_races,
    'ai_fill_races', v_ai_fill_races,
    'trimmed_races', v_trimmed_races,
    'finalized_races', v_finalized_races,
    'finalization_failures', v_finalization_failures,

    'results', v_results
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_backlog_application_deadlines_split_one_v1(p_game_date date, p_statement_timeout_seconds integer DEFAULT 45)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lock_key bigint := hashtext('public.process_backlog_application_deadlines_split_one_v1')::bigint;

  v_backlog public.game_daily_tick_backlog_v1%rowtype;
  v_original_state public.game_state%rowtype;

  v_season integer := public.season_from_game_date(p_game_date);
  v_month integer := extract(month from p_game_date)::integer;
  v_day integer := extract(day from p_game_date)::integer;
  v_today_ordinal integer;

  v_progress jsonb;
  v_done_ai_fill jsonb;

  v_missing_deadline_count integer := 0;
  v_status_updated integer := 0;

  v_race record;
  v_result jsonb;
  v_old_statement_timeout text;

  v_started_at timestamptz;
  v_finished_at timestamptz;
  v_error text := null;
  v_sqlstate text := null;

  v_remaining_review_races integer := 0;
  v_remaining_ai_fill_races integer := 0;

  v_child_steps jsonb;
  v_completed_count integer;
  v_step_order text[] := array[
    'assign_race_start_times',
    'repair_future_race_statuses',
    'process_race_application_deadlines',
    'process_rider_submission_deadlines',
    'backfill_ai_rider_reservations_for_closed_races',
    'cleanup_premature_ai_race_entries',
    'process_due_race_days',
    'process_completed_race_commitment_scores'
  ];
begin
  if not pg_try_advisory_xact_lock(v_lock_key) then
    return jsonb_build_object(
      'ok', false,
      'status', 'skipped_already_running'
    );
  end if;

  select *
  into v_backlog
  from public.game_daily_tick_backlog_v1
  where current_game_date = p_game_date
  for update;

  if not found then
    return jsonb_build_object(
      'ok', false,
      'status', 'backlog_day_not_found',
      'game_date', p_game_date
    );
  end if;

  if v_backlog.status = 'processed' then
    return jsonb_build_object(
      'ok', true,
      'status', 'already_processed',
      'game_date', p_game_date
    );
  end if;

  if coalesce((v_backlog.payload ->> 'process_daily_tick_ok')::boolean, false) is not true then
    return jsonb_build_object(
      'ok', false,
      'status', 'not_partial_success_day',
      'game_date', p_game_date
    );
  end if;

  v_today_ordinal := public.game_date_ordinal_v1(v_season, v_month, v_day);

  v_progress := coalesce(
    v_backlog.payload -> 'application_deadline_split_v1',
    '{}'::jsonb
  );

  v_done_ai_fill := coalesce(
    v_progress -> 'ai_fill_done',
    '{}'::jsonb
  );

  select *
  into v_original_state
  from public.game_state
  where id = true
  for update;

  if not found then
    raise exception 'game_state row not found';
  end if;

  update public.game_clock_config
  set is_paused = true
  where id = true;

  update public.game_state
  set
    season_number = v_season,
    month_number = v_month::smallint,
    day_number = v_day::smallint,
    hour_number = 0,
    minute_number = 0,
    tick_version = coalesce(v_backlog.tick_version, v_original_state.tick_version),
    last_advanced_at = clock_timestamp(),
    is_paused = true
  where id = true;


  -- =========================================================
  -- Phase A: repair missing race entry deadline fields once
  -- =========================================================

  if coalesce((v_progress ->> 'deadline_repair_done')::boolean, false) is not true then
    select count(*)::integer
    into v_missing_deadline_count
    from public.race_entry_rules rer
    where rer.application_deadline_policy is null
       or rer.team_list_announcement_season_number is null
       or rer.team_list_announcement_month_number is null
       or rer.team_list_announcement_day_number is null
       or rer.rider_submission_deadline_season_number is null
       or rer.rider_submission_deadline_month_number is null
       or rer.rider_submission_deadline_day_number is null
       or rer.ai_fill_deadline_season_number is null
       or rer.ai_fill_deadline_month_number is null
       or rer.ai_fill_deadline_day_number is null;

    for v_race in
      select rer.race_id
      from public.race_entry_rules rer
      where rer.application_deadline_policy is null
         or rer.team_list_announcement_season_number is null
         or rer.team_list_announcement_month_number is null
         or rer.team_list_announcement_day_number is null
         or rer.rider_submission_deadline_season_number is null
         or rer.rider_submission_deadline_month_number is null
         or rer.rider_submission_deadline_day_number is null
         or rer.ai_fill_deadline_season_number is null
         or rer.ai_fill_deadline_month_number is null
         or rer.ai_fill_deadline_day_number is null
      limit 25
    loop
      perform *
      from public.recalculate_race_entry_deadlines_v1(v_race.race_id);
    end loop;

    v_progress :=
      v_progress
      || jsonb_build_object(
        'deadline_repair_done', true,
        'missing_deadline_count_before', v_missing_deadline_count
      );

    update public.game_daily_tick_backlog_v1
    set
      updated_at = now(),
      last_error = null,
      payload = payload || jsonb_build_object(
        'application_deadline_split_v1', v_progress
      )
    where id = v_backlog.id;

    -- Restore real game clock exactly, keep paused.
    update public.game_state
    set
      season_number = v_original_state.season_number,
      month_number = v_original_state.month_number,
      day_number = v_original_state.day_number,
      hour_number = v_original_state.hour_number,
      minute_number = v_original_state.minute_number,
      tick_version = v_original_state.tick_version,
      is_paused = true,
      last_advanced_at = v_original_state.last_advanced_at
    where id = true;

    return jsonb_build_object(
      'ok', true,
      'status', 'substep_processed',
      'substep', 'deadline_repair',
      'missing_deadline_count_before', v_missing_deadline_count
    );
  end if;


  -- =========================================================
  -- Phase B: update application statuses once
  -- Includes race_active, so keep loose constraint for now.
  -- =========================================================

  if coalesce((v_progress ->> 'status_update_done')::boolean, false) is not true then
    update public.race_entry_rules rer
    set
      applications_status = case
       when rer.metadata #>> '{registration_v2,version}'='2' and r.status in ('scheduled','active')
         then private.registration_v2_status_at(rer.metadata->'registration_v2',r.metadata,coalesce(r.end_date,r.start_date)::date,p_game_date::timestamp,rer.applications_status)
      -- Preserve lifecycle completion on the race end date.
      when lower(trim(coalesce(r.status::text, ''))) in (
        'completed', 'finished', 'race_finished', 'complete'
      ) then 'race_finished'
        when v_today_ordinal > public.game_date_ordinal_v1(
          extract(year from coalesce(r.end_date, r.start_date))::integer - 1999,
          extract(month from coalesce(r.end_date, r.start_date))::integer,
          extract(day from coalesce(r.end_date, r.start_date))::integer
        )
          then 'race_finished'

        when v_today_ordinal >= public.game_date_ordinal_v1(
          extract(year from r.start_date)::integer - 1999,
          extract(month from r.start_date)::integer,
          extract(day from r.start_date)::integer
        )
        and v_today_ordinal <= public.game_date_ordinal_v1(
          extract(year from coalesce(r.end_date, r.start_date))::integer - 1999,
          extract(month from coalesce(r.end_date, r.start_date))::integer,
          extract(day from coalesce(r.end_date, r.start_date))::integer
        )
          then 'race_active'

        when v_today_ordinal < public.game_date_ordinal_v1(
          rer.applications_open_season_number,
          rer.applications_open_month_number,
          rer.applications_open_day_number
        )
          then 'not_open'

        when v_today_ordinal <= public.game_date_ordinal_v1(
          rer.applications_close_season_number,
          rer.applications_close_month_number,
          rer.applications_close_day_number
        )
          then 'open'

        else 'closed'
      end,
      updated_at = now()
    from public.races r
    where r.id = rer.race_id
      and rer.applications_open_season_number is not null
      and rer.applications_open_month_number is not null
      and rer.applications_open_day_number is not null
      and rer.applications_close_season_number is not null
      and rer.applications_close_month_number is not null
      and rer.applications_close_day_number is not null;

    get diagnostics v_status_updated = row_count;

    v_progress :=
      v_progress
      || jsonb_build_object(
        'status_update_done', true,
        'status_rows_updated', v_status_updated
      );

    update public.game_daily_tick_backlog_v1
    set
      updated_at = now(),
      last_error = null,
      payload = payload || jsonb_build_object(
        'application_deadline_split_v1', v_progress
      )
    where id = v_backlog.id;

    update public.game_state
    set
      season_number = v_original_state.season_number,
      month_number = v_original_state.month_number,
      day_number = v_original_state.day_number,
      hour_number = v_original_state.hour_number,
      minute_number = v_original_state.minute_number,
      tick_version = v_original_state.tick_version,
      is_paused = true,
      last_advanced_at = v_original_state.last_advanced_at
    where id = true;

    return jsonb_build_object(
      'ok', true,
      'status', 'substep_processed',
      'substep', 'status_update',
      'status_rows_updated', v_status_updated
    );
  end if;


  -- =========================================================
  -- Phase C: review one race with due human applications
  -- =========================================================

  select count(*)::integer
  into v_remaining_review_races
  from public.races r
  join public.race_entry_rules rer
    on rer.race_id = r.id
  where (case when rer.metadata #>> '{registration_v2,version}'='2'
       then p_game_date::timestamp >= (rer.metadata #>> '{registration_v2,final_team_list_game_at}')::timestamp
        and p_game_date::timestamp < (rer.metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp
       else public.game_date_ordinal_v1(
    rer.team_list_announcement_season_number,
    rer.team_list_announcement_month_number,
    rer.team_list_announcement_day_number
  ) <= v_today_ordinal end)
  and (case when rer.metadata #>> '{registration_v2,version}'='2'
       then p_game_date::timestamp < (rer.metadata #>> '{registration_v2,stage1_start_game_at}')::timestamp
       else public.game_date_ordinal_v1(
    extract(year from r.start_date)::integer - 1999,
    extract(month from r.start_date)::integer,
    extract(day from r.start_date)::integer
  ) > v_today_ordinal end)
  and exists (
    select 1
    from public.race_team_entries rte
    where rte.race_id = r.id
      and rte.status in ('applied', 'under_review')
      and coalesce(rte.is_ai_filler, false) is false
  );

  if v_remaining_review_races > 0 then
    select
      r.id as race_id,
      r.name as race_name
    into v_race
    from public.races r
    join public.race_entry_rules rer
      on rer.race_id = r.id
    where (case when rer.metadata #>> '{registration_v2,version}'='2'
       then p_game_date::timestamp >= (rer.metadata #>> '{registration_v2,final_team_list_game_at}')::timestamp
        and p_game_date::timestamp < (rer.metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp
       else public.game_date_ordinal_v1(
      rer.team_list_announcement_season_number,
      rer.team_list_announcement_month_number,
      rer.team_list_announcement_day_number
    ) <= v_today_ordinal end)
    and (case when rer.metadata #>> '{registration_v2,version}'='2'
       then p_game_date::timestamp < (rer.metadata #>> '{registration_v2,stage1_start_game_at}')::timestamp
       else public.game_date_ordinal_v1(
      extract(year from r.start_date)::integer - 1999,
      extract(month from r.start_date)::integer,
      extract(day from r.start_date)::integer
    ) > v_today_ordinal end)
    and exists (
      select 1
      from public.race_team_entries rte
      where rte.race_id = r.id
        and rte.status in ('applied', 'under_review')
        and coalesce(rte.is_ai_filler, false) is false
    )
    order by r.start_date, r.name
    limit 1;

    v_started_at := clock_timestamp();

    begin
      select public.review_race_applications_v1(v_race.race_id, false)
      into v_result;

      v_finished_at := clock_timestamp();

      update public.game_daily_tick_backlog_v1
      set
        updated_at = now(),
        last_error = null,
        payload = payload || jsonb_build_object(
          'application_deadline_split_v1',
          v_progress || jsonb_build_object(
            'last_review_result',
            jsonb_build_object(
              'race_id', v_race.race_id,
              'race_name', v_race.race_name,
              'duration_ms', round(extract(epoch from (v_finished_at - v_started_at)) * 1000),
              'result', v_result
            )
          )
        )
      where id = v_backlog.id;

      update public.game_state
      set
        season_number = v_original_state.season_number,
        month_number = v_original_state.month_number,
        day_number = v_original_state.day_number,
        hour_number = v_original_state.hour_number,
        minute_number = v_original_state.minute_number,
        tick_version = v_original_state.tick_version,
        is_paused = true,
        last_advanced_at = v_original_state.last_advanced_at
      where id = true;

      return jsonb_build_object(
        'ok', true,
        'status', 'substep_processed',
        'substep', 'review_one_race',
        'race_id', v_race.race_id,
        'race_name', v_race.race_name,
        'remaining_review_races_before', v_remaining_review_races,
        'duration_ms', round(extract(epoch from (v_finished_at - v_started_at)) * 1000)
      );

    exception when others then
      v_finished_at := clock_timestamp();

      update public.game_daily_tick_backlog_v1
      set
        updated_at = now(),
        last_error = concat_ws(': ', sqlstate, sqlerrm),
        payload = payload || jsonb_build_object(
          'application_deadline_split_v1',
          v_progress || jsonb_build_object(
            'last_failed_review_race',
            jsonb_build_object(
              'race_id', v_race.race_id,
              'race_name', v_race.race_name,
              'sqlstate', sqlstate,
              'error', sqlerrm,
              'duration_ms', round(extract(epoch from (v_finished_at - v_started_at)) * 1000)
            )
          )
        )
      where id = v_backlog.id;

      update public.game_state
      set
        season_number = v_original_state.season_number,
        month_number = v_original_state.month_number,
        day_number = v_original_state.day_number,
        hour_number = v_original_state.hour_number,
        minute_number = v_original_state.minute_number,
        tick_version = v_original_state.tick_version,
        is_paused = true,
        last_advanced_at = v_original_state.last_advanced_at
      where id = true;

      return jsonb_build_object(
        'ok', false,
        'status', 'substep_failed',
        'substep', 'review_one_race',
        'race_id', v_race.race_id,
        'race_name', v_race.race_name,
        'sqlstate', sqlstate,
        'error', left(sqlerrm, 300)
      );
    end;
  end if;


  -- =========================================================
  -- Phase D: AI-fill exactly one due race
  -- =========================================================

  select count(*)::integer
  into v_remaining_ai_fill_races
  from public.races r
  join public.race_entry_rules rer
    on rer.race_id = r.id
  where (case when rer.metadata #>> '{registration_v2,version}'='2'
       then p_game_date::timestamp >= (rer.metadata #>> '{registration_v2,final_team_list_game_at}')::timestamp
        and p_game_date::timestamp < (rer.metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp
       else public.game_date_ordinal_v1(
    rer.team_list_announcement_season_number,
    rer.team_list_announcement_month_number,
    rer.team_list_announcement_day_number
  ) <= v_today_ordinal end)
  and (case when rer.metadata #>> '{registration_v2,version}'='2'
       then p_game_date::timestamp < (rer.metadata #>> '{registration_v2,stage1_start_game_at}')::timestamp
       else public.game_date_ordinal_v1(
    extract(year from r.start_date)::integer - 1999,
    extract(month from r.start_date)::integer,
    extract(day from r.start_date)::integer
  ) > v_today_ordinal end)
  and (
    select count(*)
    from public.race_team_entries rte
    where rte.race_id = r.id
      and rte.status = 'accepted'
  ) < coalesce(rer.target_teams, rer.min_teams, rer.max_teams, 12)
  and not (v_done_ai_fill ? r.id::text);

  if v_remaining_ai_fill_races > 0 then
    select
      r.id as race_id,
      r.name as race_name,
      r.start_date
    into v_race
    from public.races r
    join public.race_entry_rules rer
      on rer.race_id = r.id
    where (case when rer.metadata #>> '{registration_v2,version}'='2'
       then p_game_date::timestamp >= (rer.metadata #>> '{registration_v2,final_team_list_game_at}')::timestamp
        and p_game_date::timestamp < (rer.metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp
       else public.game_date_ordinal_v1(
      rer.team_list_announcement_season_number,
      rer.team_list_announcement_month_number,
      rer.team_list_announcement_day_number
    ) <= v_today_ordinal end)
    and (case when rer.metadata #>> '{registration_v2,version}'='2'
       then p_game_date::timestamp < (rer.metadata #>> '{registration_v2,stage1_start_game_at}')::timestamp
       else public.game_date_ordinal_v1(
      extract(year from r.start_date)::integer - 1999,
      extract(month from r.start_date)::integer,
      extract(day from r.start_date)::integer
    ) > v_today_ordinal end)
    and (
      select count(*)
      from public.race_team_entries rte
      where rte.race_id = r.id
        and rte.status = 'accepted'
    ) < coalesce(rer.target_teams, rer.min_teams, rer.max_teams, 12)
    and not (v_done_ai_fill ? r.id::text)
    order by r.start_date, r.name
    limit 1;

    v_old_statement_timeout := current_setting('statement_timeout', true);

    perform set_config(
      'statement_timeout',
      greatest(20, least(coalesce(p_statement_timeout_seconds, 45), 80))::text || 's',
      true
    );

    v_started_at := clock_timestamp();

    begin
      select public.fill_race_ai_teams_v1(v_race.race_id)
      into v_result;

      v_finished_at := clock_timestamp();

      perform set_config(
        'statement_timeout',
        coalesce(nullif(v_old_statement_timeout, ''), '0'),
        true
      );

      v_done_ai_fill :=
        v_done_ai_fill || jsonb_build_object(
          v_race.race_id::text,
          jsonb_build_object(
            'status', 'ok',
            'race_name', v_race.race_name,
            'start_date', v_race.start_date,
            'duration_ms', round(extract(epoch from (v_finished_at - v_started_at)) * 1000),
            'result_summary',
              jsonb_build_object(
                'success', v_result ->> 'success',
                'ai_entries_added', v_result ->> 'ai_entries_added',
                'accepted_entries', v_result ->> 'accepted_entries',
                'target_teams', v_result ->> 'target_teams'
              )
          )
        );

      v_progress :=
        v_progress || jsonb_build_object(
          'ai_fill_done', v_done_ai_fill,
          'last_ai_fill_race_id', v_race.race_id,
          'last_ai_fill_race_name', v_race.race_name
        );

      update public.game_daily_tick_backlog_v1
      set
        updated_at = now(),
        last_error = null,
        payload = payload || jsonb_build_object(
          'application_deadline_split_v1', v_progress
        )
      where id = v_backlog.id;

      update public.game_state
      set
        season_number = v_original_state.season_number,
        month_number = v_original_state.month_number,
        day_number = v_original_state.day_number,
        hour_number = v_original_state.hour_number,
        minute_number = v_original_state.minute_number,
        tick_version = v_original_state.tick_version,
        is_paused = true,
        last_advanced_at = v_original_state.last_advanced_at
      where id = true;

      return jsonb_build_object(
        'ok', true,
        'status', 'substep_processed',
        'substep', 'ai_fill_one_race',
        'race_id', v_race.race_id,
        'race_name', v_race.race_name,
        'start_date', v_race.start_date,
        'remaining_ai_fill_races_before', v_remaining_ai_fill_races,
        'duration_ms', round(extract(epoch from (v_finished_at - v_started_at)) * 1000),
        'result_summary',
          jsonb_build_object(
            'success', v_result ->> 'success',
            'ai_entries_added', v_result ->> 'ai_entries_added',
            'accepted_entries', v_result ->> 'accepted_entries',
            'target_teams', v_result ->> 'target_teams'
          )
      );

    exception
      when query_canceled then
        v_finished_at := clock_timestamp();
        v_sqlstate := sqlstate;
        v_error := sqlerrm;

      when others then
        v_finished_at := clock_timestamp();
        v_sqlstate := sqlstate;
        v_error := sqlerrm;
    end;

    perform set_config(
      'statement_timeout',
      coalesce(nullif(v_old_statement_timeout, ''), '0'),
      true
    );

    update public.game_daily_tick_backlog_v1
    set
      updated_at = now(),
      last_error = concat_ws(': ', v_sqlstate, v_error),
      payload = payload || jsonb_build_object(
        'application_deadline_split_v1',
        v_progress || jsonb_build_object(
          'last_failed_ai_fill_race',
          jsonb_build_object(
            'race_id', v_race.race_id,
            'race_name', v_race.race_name,
            'start_date', v_race.start_date,
            'sqlstate', v_sqlstate,
            'error', v_error,
            'duration_ms', round(extract(epoch from (v_finished_at - v_started_at)) * 1000)
          )
        )
      )
    where id = v_backlog.id;

    update public.game_state
    set
      season_number = v_original_state.season_number,
      month_number = v_original_state.month_number,
      day_number = v_original_state.day_number,
      hour_number = v_original_state.hour_number,
      minute_number = v_original_state.minute_number,
      tick_version = v_original_state.tick_version,
      is_paused = true,
      last_advanced_at = v_original_state.last_advanced_at
    where id = true;

    return jsonb_build_object(
      'ok', false,
      'status', 'substep_failed',
      'substep', 'ai_fill_one_race',
      'race_id', v_race.race_id,
      'race_name', v_race.race_name,
      'start_date', v_race.start_date,
      'sqlstate', v_sqlstate,
      'error', left(coalesce(v_error, ''), 300),
      'duration_ms', round(extract(epoch from (v_finished_at - v_started_at)) * 1000)
    );
  end if;


  -- =========================================================
  -- Phase E: no remaining review/AI-fill work.
  -- Mark process_race_application_deadlines child step OK.
  -- =========================================================

  v_child_steps := coalesce(v_backlog.payload -> 'game_processor_child_steps', '{}'::jsonb);

  v_child_steps :=
    v_child_steps || jsonb_build_object(
      'process_race_application_deadlines',
      jsonb_build_object(
        'status', 'ok',
        'step', 'process_race_application_deadlines',
        'manual_split', true,
        'completed_at', now()
      )
    );

  select count(*)
  into v_completed_count
  from unnest(v_step_order) s
  where coalesce(v_child_steps #>> array[s, 'status'], '') = 'ok';

  update public.game_daily_tick_backlog_v1
  set
    status = 'pending',
    updated_at = now(),
    last_error = null,
    payload =
      payload
      || jsonb_build_object(
        'game_processor_child_steps', v_child_steps,
        'game_processor_child_steps_completed', v_completed_count,
        'game_processor_child_steps_total', array_length(v_step_order, 1),
        'application_deadline_split_v1',
          v_progress || jsonb_build_object(
            'complete', true,
            'completed_at', now(),
            'remaining_review_races', 0,
            'remaining_ai_fill_races', 0
          )
      )
  where id = v_backlog.id;

  update public.game_state
  set
    season_number = v_original_state.season_number,
    month_number = v_original_state.month_number,
    day_number = v_original_state.day_number,
    hour_number = v_original_state.hour_number,
    minute_number = v_original_state.minute_number,
    tick_version = v_original_state.tick_version,
    is_paused = true,
    last_advanced_at = v_original_state.last_advanced_at
  where id = true;

  return jsonb_build_object(
    'ok', true,
    'status', 'application_deadline_child_step_completed',
    'game_date', p_game_date,
    'completed_steps', v_completed_count,
    'total_steps', array_length(v_step_order, 1)
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.fill_race_ai_teams_v1(p_race_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_category text;
  v_individual_only boolean := false;
  v_primary jsonb := '{}'::jsonb;
  v_hierarchy jsonb := '{}'::jsonb;
begin
  if private.registration_v2_enabled(p_race_id) then
    perform 1 from public.race_entry_rules where race_id=p_race_id for update;
    if not private.registration_v2_can_fill(p_race_id) then
      return jsonb_build_object('success',false,'error','registration_v2_final_selection_not_ready');
    end if;
  end if;
  select category::text,
         coalesce(metadata->>'individual_only','false')='true'
  into v_category,v_individual_only
  from public.races
  where id=p_race_id;

  if not found then
    return jsonb_build_object('success',false,'error','race_not_found');
  end if;

  -- National/individual events build their own rider lists; no club AI filling.
  if v_individual_only or v_category in ('WRC','NC','NCQ') then
    return jsonb_build_object(
      'success',true,'skipped',true,
      'reason','individual_national_field_managed_by_championship',
      'ai_entries_added',0
    );
  end if;

  /*
   * Preserve the race-class-specific composition model as the primary policy.
   * The universal hierarchy only fills whatever shortage remains.
   */

  -- Nations entrants are assigned by the official group draw, not AI filler.
  if v_category in ('WNQ','WNF') then
    return jsonb_build_object(
      'success', true, 'skipped', true,
      'reason', 'nations_entries_managed_by_group_draw',
      'ai_entries_added', 0
    );
  end if;

  if v_category in ('1.UWT','2.UWT') then
    v_primary := public.fill_race_ai_teams_uwt_v1(p_race_id);
  else
    v_primary := public.fill_race_ai_teams_pre_uwt_policy_v1(p_race_id);
  end if;

  v_hierarchy := public.fill_race_ai_teams_hierarchy_v1(p_race_id);

  return coalesce(v_primary,'{}'::jsonb) || jsonb_build_object(
    'universal_hierarchy_fallback',v_hierarchy,
    'universal_hierarchy_policy','worldteam_proteam_continental_amateur_v1'
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.finalize_race_team_list_announcement_v1(p_race_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_team_count integer := 0;
  v_team_count_before_fill integer := 0;
  v_max_teams integer := 0;
  v_fill_result jsonb := '{}'::jsonb;
begin
  if private.registration_v2_enabled(p_race_id) then
    perform 1 from public.race_entry_rules where race_id=p_race_id for update;
    if not private.registration_v2_can_fill(p_race_id) then
      return jsonb_build_object('success',false,'error','registration_v2_final_selection_not_ready');
    end if;
  end if;
  select greatest(
           coalesce(rer.max_teams, rer.target_teams, rer.min_teams, 0),
           coalesce(rer.target_teams, rer.min_teams, 0)
         )::integer
  into v_max_teams
  from public.race_entry_rules rer
  where rer.race_id = p_race_id
  limit 1;

  if not found then
    raise exception 'Team-list announcement cannot be finalized: race % has no entry rules', p_race_id;
  end if;

  select count(distinct coalesce(
           entry.participating_club_id,
           entry.club_id
         ))::integer
  into v_team_count_before_fill
  from public.race_team_entries entry
  where entry.race_id = p_race_id
    and entry.status in ('accepted', 'confirmed');

  -- Final safety net: if normal review already reached target_teams but left
  -- unused max_teams capacity, fill those remaining places before freezing
  -- the official team-list announcement.
  if v_team_count_before_fill < v_max_teams then
    select public.fill_race_ai_teams_v1(p_race_id)
    into v_fill_result;

    if coalesce((v_fill_result ->> 'success')::boolean, false) is not true then
      raise exception
        'Team-list announcement cannot be finalized: AI max-field fill failed for race %: %',
        p_race_id,
        v_fill_result;
    end if;
  else
    v_fill_result := jsonb_build_object(
      'success', true,
      'skipped', true,
      'reason', 'already_at_or_above_max',
      'accepted_teams', v_team_count_before_fill,
      'max_teams', v_max_teams,
      'ai_entries_added', 0
    );
  end if;

  select count(distinct coalesce(
           entry.participating_club_id,
           entry.club_id
         ))::integer
  into v_team_count
  from public.race_team_entries entry
  where entry.race_id = p_race_id
    and entry.status in ('accepted', 'confirmed');

  if v_team_count = 0 then
    raise exception
      'Team-list announcement cannot be finalized: race % has no accepted teams',
      p_race_id;
  end if;

  update public.races race
  set
    metadata =
      coalesce(race.metadata, '{}'::jsonb)
      || jsonb_build_object(
        'team_list_announcement_finalized', true,
        'team_list_announcement_finalized_at', now(),
        'team_list_announcement_processed', true,
        'team_list_announcement_processed_at', now(),
        'team_list_announcement_team_count', v_team_count,
        'team_list_announcement_max_teams', v_max_teams,
        'team_list_announcement_fill_to_max_policy', true,
        'captains_pending_rider_deadline', true
      ),
    updated_at = now()
  where race.id = p_race_id;

  return jsonb_build_object(
    'success', true,
    'race_id', p_race_id,
    'team_count_before_max_fill', v_team_count_before_fill,
    'team_count', v_team_count,
    'max_teams', v_max_teams,
    'ai_entries_added', coalesce((v_fill_result ->> 'ai_entries_added')::integer, 0),
    'remaining_capacity', greatest(0, v_max_teams - v_team_count),
    'team_list_announced', true,
    'fill_to_max_policy', true,
    'ai_fill_result', v_fill_result,
    'captains_and_numbers_finalized', false,
    'captains_pending_rider_deadline', true
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_race_application_preview_v1(p_race_id uuid, p_club_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_score integer;
  v_existing_status text;
  v_payload jsonb;
begin
  v_score := public.get_or_create_club_race_commitment_score_v1(p_club_id);

  perform *
  from public.recalculate_race_entry_deadlines_v1(p_race_id);

  select rte.status
  into v_existing_status
  from public.race_team_entries rte
  where rte.race_id = p_race_id
    and rte.club_id = p_club_id
  limit 1;

  select jsonb_build_object(
    'race_id', r.id,
    'race_name', r.name,
    'race_class_code', r.category,
    'race_start_display', public.game_date_display_v1(
      extract(year from r.start_date)::integer - 1999,
      extract(month from r.start_date)::integer,
      extract(day from r.start_date)::integer
    ),
    'race_end_display', public.game_date_display_v1(
      extract(year from coalesce(r.end_date, r.start_date))::integer - 1999,
      extract(month from coalesce(r.end_date, r.start_date))::integer,
      extract(day from coalesce(r.end_date, r.start_date))::integer
    ),
    'applications_close_display', public.game_date_display_v1(
      rer.applications_close_season_number,
      rer.applications_close_month_number,
      rer.applications_close_day_number
    ),
    'team_list_announcement_display', public.game_date_display_v1(
      rer.team_list_announcement_season_number,
      rer.team_list_announcement_month_number,
      rer.team_list_announcement_day_number
    ),
    'rider_submission_deadline_display', public.game_date_display_v1(
      rer.rider_submission_deadline_season_number,
      rer.rider_submission_deadline_month_number,
      rer.rider_submission_deadline_day_number
    ),
    'deadline_policy', rer.application_deadline_policy,
    'registration_v2', rer.metadata->'registration_v2',
    'rider_submission_deadline_game_at', rer.rider_submission_deadline_game_at,
    'january_exception_note',
      case
        when rer.metadata #>> '{registration_v2,version}'='2' then null
        when rer.application_deadline_policy = 'january_early_extended'
          then 'January exception: because this race is close to the season start, applications close 1 day before the race and rider/startlist submission remains open until 3 in-game hours before Stage 1.'
        when rer.application_deadline_policy = 'january_late_3day'
          then 'January compressed schedule: applications close 3 days before the race and rider submission closes 1 day before the race.'
        else null
      end,
    'target_teams', rer.target_teams,
    'max_teams', rer.max_teams,
    'min_riders_per_team', rer.min_riders_per_team,
    'max_riders_per_team', rer.max_riders_per_team,
    'existing_application_status', v_existing_status,
    'race_commitment_score', v_score,
    'estimated_acceptance_chance',
      case
        when v_score >= 80 then 'Excellent'
        when v_score >= 50 then 'Good'
        when v_score >= 30 then 'Fair'
        else 'Low'
      end,
    'warning', case when rer.metadata #>> '{registration_v2,version}'='2'
      then 'Applying does not guarantee entry. If accepted, save your Race Plan before the exact lock time shown on the race timeline. The latest valid plan is automatically finalized.'
      else 'Applying does not guarantee entry. If accepted, you must assign enough riders before the rider submission deadline. Late withdrawal or missed rider submission will reduce your Race Commitment Score and may create a fine.' end
  )
  into v_payload
  from public.races r
  join public.race_entry_rules rer
    on rer.race_id = r.id
  where r.id = p_race_id
  limit 1;

  return coalesce(
    v_payload,
    jsonb_build_object(
      'error', 'race_not_found',
      'race_id', p_race_id
    )
  );
end;
$function$;
-- BEGIN registration_v2_schedule_safety
DO $schedule_baseline$
BEGIN
 IF md5(pg_get_functiondef('public.season_calendar_sanitize_metadata_v1(jsonb,integer,integer,text)'::regprocedure)) IS DISTINCT FROM '7776c52201de4c8af5383bfaf5c57f30'
 OR md5(pg_get_functiondef('public.process_race_application_window_notifications_v1()'::regprocedure)) IS DISTINCT FROM '5b3be8cdb82eaa5c7b1e98823366f16e'
 THEN RAISE EXCEPTION 'Registration v2 season or notification baseline changed'; END IF;
END $schedule_baseline$;
CREATE OR REPLACE FUNCTION public.season_calendar_sanitize_metadata_v1(p_metadata jsonb, p_source_season integer, p_target_season integer, p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
AS $function$
declare
  v jsonb:=public.season_calendar_shift_json_v1(coalesce(p_metadata,'{}'::jsonb),p_source_season,p_target_season);
begin
  if p_kind='race' then
    v:=v-array[
      'weather_all_stages_cancelled','weather_all_stages_have_completed_runs','weather_cancellation_status','weather_cancelled_stage_count',
      'weather_completed_run_count','weather_result_stage_count','weather_state_finalized_at','weather_total_stage_count',
      'captains_pending_rider_deadline','team_list_announcement_finalized','team_list_announcement_finalized_at','team_list_announcement_processed',
      'team_list_announcement_processed_at','team_list_announcement_team_count','race_startlist_captain_model_version','race_startlist_captains_finalized',
      'race_startlist_captains_finalized_at','race_startlist_expected_team_count','race_startlist_rider_count','ai_startlist_remaining_unfillable_team_count',
      'ai_startlist_replaced_team_count','ai_startlist_replacement_checked_at','historical_results_generated','forward_only_terminal_closure',
      'forward_only_terminal_closed_at','forward_only_terminal_closure_reason','forward_only_terminal_closed_on_game_date','archived_reason','merged_into_race_id',
      'removed_from_calendar','removed_from_calendar_at','removed_from_calendar_reason','duplicate_cleanup_completed'
    ];
    v:=v-'season_number';
  elsif p_kind='entry_rule' then
    v:=v-'registration_v2';
  elsif p_kind='stage' then
    v:=v-array['weather_cancelled','weather_cancellation_reason','weather_cancelled_at','simulation_run_id','authoritative_run_id','result_published_at'];
  end if;
  return v||jsonb_build_object('calendar_source_season',p_source_season,'calendar_target_season',p_target_season,'calendar_generated_v1',true);
end;
$function$;
CREATE OR REPLACE FUNCTION public.process_race_application_window_notifications_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current record; v_daily jsonb; u record; v_rule_count int:=0; v_mixed boolean:=false;
begin
  select * into v_current from public.get_current_game_date_parts() limit 1;
  if not found then return jsonb_build_object('success',false,'error','current_game_date_not_found'); end if;
  v_daily:=public.process_race_application_daily_update_v1();
  if v_current.month_number=1 and v_current.day_number=15 then
    select exists(select 1 from public.race_entry_rules e join public.races r on r.id=e.race_id
      where e.metadata#>>'{registration_v2,version}'='2' and r.status='scheduled'
        and extract(year from r.start_date)::integer=1999+v_current.season_number) into v_mixed;
    for u in select distinct owner_user_id user_id from public.clubs where owner_user_id is not null and coalesce(club_type,'main')='main' and deleted_at is null loop
      perform public.create_user_game_notification_v1(u.user_id,'RACE_APPLICATION_RULE_CHANGE','Race application deadlines are changing',
        case when v_mixed then 'Check each race in the calendar for its published application, final selection and rider-lock deadlines. Existing and early-January exceptions may retain different dates.'
        else 'Late-January races now close 3 days before the start. From February onward, applications close 7 days before each race. Review the calendar and apply early.' end,
        '/dashboard/calendar',jsonb_build_object('season_number',v_current.season_number,'rule',case when v_mixed then 'registration_v2_mixed_calendar' else 'january_16_31_close_d3_february_onward_close_d7' end,'preference_group','raceApplicationResults')||case when v_mixed then jsonb_build_object('registration_event_v2','mixed_rule_change') else '{}'::jsonb end,
        format('race_application_rule_change:s%s:jan15:%s',v_current.season_number,u.user_id),null);
      v_rule_count:=v_rule_count+1;
    end loop;
  end if;
  return jsonb_build_object('success',true,'daily_update',v_daily,'rule_change_users',v_rule_count);
end;
$function$;
-- Reconcile after all existing calendar propagation triggers, before COMMIT.
CREATE OR REPLACE FUNCTION private.registration_v2_refresh_schedule(p_race_id uuid)
RETURNS void LANGUAGE plpgsql SET search_path TO 'public','private','pg_temp' AS $$
DECLARE rr public.race_entry_rules%rowtype; r public.races%rowtype; v jsonb;
  n timestamp; s timestamp; old_s timestamp; old_l timestamp; l timestamp;
  o timestamp; c timestamp; pre timestamp; early boolean; new_early boolean; frozen boolean; unopened boolean;
BEGIN
  SELECT * INTO rr FROM public.race_entry_rules WHERE race_id=p_race_id FOR UPDATE;
  IF NOT FOUND OR rr.metadata#>>'{registration_v2,version}' IS DISTINCT FROM '2' THEN RETURN; END IF;
  SELECT * INTO r FROM public.races WHERE id=p_race_id;
  IF NOT FOUND OR r.status<>'scheduled' THEN RETURN; END IF;
  v:=rr.metadata->'registration_v2';
  old_s:=(v->>'stage1_start_game_at')::timestamp;
  s:=private.registration_v2_stage1_at(p_race_id);
  IF s IS NOT DISTINCT FROM old_s THEN RETURN; END IF;
  n:=public.get_current_game_timestamp() AT TIME ZONE 'UTC';
  old_l:=(v->>'rider_lock_game_at')::timestamp;
  o:=(v->>'application_open_game_at')::timestamp;
  c:=(v->>'application_close_game_at')::timestamp;
  pre:=(v->>'preliminary_game_at')::timestamp;
  IF n IS NULL OR s IS NULL OR old_s IS NULL OR old_l IS NULL OR o IS NULL OR c IS NULL
    OR s<=n OR s::date<>r.start_date::date THEN
    RAISE EXCEPTION 'Registration v2 reschedule requires a consistent future Stage 1'; END IF;
  early:=coalesce((v->>'early_january')::boolean,false);
  new_early:=extract(month FROM r.start_date)=1 AND extract(day FROM r.start_date)<=15;
  unopened:=n<o AND rr.applications_status IN ('not_open','scheduled')
    AND NOT EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=p_race_id)
    AND NOT EXISTS(SELECT 1 FROM public.race_preparations WHERE race_id=p_race_id);
  IF extract(year FROM old_s)<>extract(year FROM s) OR (early<>new_early AND NOT unopened)
  THEN RAISE EXCEPTION 'Registration v2 reschedule crosses an established policy boundary'; END IF;
  frozen:=n>=old_l OR EXISTS(SELECT 1 FROM public.race_preparations WHERE race_id=p_race_id
    AND status IN ('submitted','locked','sent_to_engine','auto_defaulted'));
  l:=s-CASE WHEN new_early THEN interval '3 hours' ELSE interval '24 hours' END;
  IF frozen THEN
    IF s<old_s THEN RAISE EXCEPTION 'Registration v2 cannot advance an already locked race'; END IF;
    l:=least(old_l,l);
  ELSIF l<=n THEN RAISE EXCEPTION 'Registration v2 reschedule would retroactively lock preparations'; END IF;
  -- Before an untouched window opens, a changed date can follow the new policy.
  -- Once open, retain the published application dates and all decisions.
  IF unopened AND old_s::date<>s::date THEN
    o:=greatest(date_trunc('year',r.start_date)::date,r.start_date::date-30);
    c:=greatest(date_trunc('year',r.start_date)::date,r.start_date::date-14);
    pre:=NULL;
    IF new_early THEN o:=date_trunc('year',r.start_date)::date; c:=r.start_date::date-1;
    ELSIF r.start_date::date-21>n::date AND r.start_date::date-21>o::date AND r.start_date::date-21<c::date THEN pre:=r.start_date::date-21; END IF;
    IF c<=n+interval '2 days' THEN RAISE EXCEPTION 'Registration v2 reschedule leaves insufficient application notice'; END IF;
  END IF;
  IF o>=c OR c>=l OR l>=s THEN RAISE EXCEPTION 'Registration v2 reschedule conflicts with published deadlines'; END IF;
  UPDATE public.race_entry_rules SET metadata=coalesce(metadata,'{}'::jsonb)||jsonb_build_object('registration_v2',
    v||jsonb_build_object('early_january',new_early,'application_open_game_at',o,'application_close_game_at',c,
      'preliminary_game_at',pre,'final_team_list_game_at',c,'rider_lock_game_at',l,'stage1_start_game_at',s,
      'grandfathered_final',NOT new_early AND c::date<>r.start_date::date-14,
      'reschedule_preserved_lock',frozen,'rescheduled_from_game_at',old_s))
    WHERE race_id=p_race_id;
END $$;
CREATE OR REPLACE FUNCTION private.registration_v2_schedule_trigger()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','private','pg_temp' AS $$
BEGIN
 IF TG_TABLE_NAME='races' THEN PERFORM private.registration_v2_refresh_schedule(NEW.id);
 ELSIF TG_OP='DELETE' THEN PERFORM private.registration_v2_refresh_schedule(OLD.race_id);
 ELSIF TG_OP='INSERT' THEN PERFORM private.registration_v2_refresh_schedule(NEW.race_id);
 ELSE
   PERFORM private.registration_v2_refresh_schedule(NEW.race_id);
   IF OLD.race_id IS DISTINCT FROM NEW.race_id THEN PERFORM private.registration_v2_refresh_schedule(OLD.race_id); END IF;
 END IF;
 RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER zzzz_registration_v2_race_schedule
AFTER UPDATE OF start_date,planned_start_hour_number,planned_start_minute ON public.races
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.registration_v2_schedule_trigger();
CREATE CONSTRAINT TRIGGER zzzz_registration_v2_stage_schedule
AFTER INSERT OR DELETE OR UPDATE OF race_id,stage_number,stage_date,planned_start_hour_number,planned_start_minute ON public.race_stages
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.registration_v2_schedule_trigger();
REVOKE ALL ON FUNCTION private.registration_v2_refresh_schedule(uuid),private.registration_v2_schedule_trigger() FROM PUBLIC,anon,authenticated,service_role;
-- END registration_v2_schedule_safety

COMMIT;
