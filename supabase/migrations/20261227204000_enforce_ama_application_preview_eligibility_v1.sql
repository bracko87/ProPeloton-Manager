-- Apply AMA Tier 4 eligibility consistently to application previews and submit RPCs.
begin;
create or replace function public.club_race_application_allowed_for_club_v1(p_race_id uuid,p_club_id uuid)
returns boolean language sql stable set search_path=public,pg_temp as $$
 select coalesce(public.club_race_application_allowed_v1(p_race_id),false)
   and exists (
     select 1 from public.races r join public.clubs c on c.id=p_club_id
     where r.id=p_race_id
       and (upper(trim(coalesce(r.category::text,''))) not in ('1.AMA','2.AMA') or c.club_tier::text='amateur')
   );
$$;
comment on function public.club_race_application_allowed_for_club_v1(uuid,uuid) is
'Combines existing race restrictions with AMA Tier 4-only eligibility for previews and application RPCs.';

CREATE OR REPLACE FUNCTION public.apply_for_race_v1(p_race_id uuid, p_club_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_user_id uuid;
  v_club_id uuid;
  v_race record;
  v_rule record;
  v_existing record;
  v_entry_id uuid;
  v_commitment_score integer := 50;
begin
  v_user_id := auth.uid();

  if v_user_id is null then
    return jsonb_build_object(
      'success', false,
      'error', 'auth_required'
    );
  end if;

  -- Saturn: a temporary manager can apply to official races only while the
  -- test account is active AND the supplied club belongs to this same UUID.
  -- Only fully converted and ordinary permanent players use the original path.
  if public.saturn_test_account_requires_guard_v1() then
    if not public.saturn_test_account_can_mutate_v1(
      coalesce(p_club_id,public.get_my_primary_club_id())
    ) then
      return jsonb_build_object('success',false,'error','test_account_ineligible_or_expired');
    end if;
  end if;

  v_club_id := p_club_id;

  if v_club_id is null then
    select public.get_my_primary_club_id()
    into v_club_id;
  end if;

  if v_club_id is null then
    return jsonb_build_object(
      'success', false,
      'error', 'club_not_found'
    );
  end if;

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

  if not public.club_race_application_allowed_for_club_v1(p_race_id,v_club_id) then
    return jsonb_build_object('success',false,'error','club_applications_not_allowed','can_apply',false,'race_id',p_race_id,'message',case when upper(coalesce(v_race.category,'')) in ('1.AMA','2.AMA') then 'AMA races are reserved for Tier 4 amateur teams.' else 'Club applications are unavailable for national qualifications, national championships and national-team competitions.' end);
  end if;

  if coalesce(v_race.status::text, 'scheduled') in ('active', 'completed', 'archived', 'cancelled') then
    return jsonb_build_object(
      'success', false,
      'error', 'race_locked',
      'race_status', v_race.status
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

  if coalesce(v_rule.applications_status::text, 'closed') <> 'open' then
    return jsonb_build_object(
      'success', false,
      'error', 'applications_not_open',
      'applications_status', v_rule.applications_status
    );
  end if;

  perform pg_advisory_xact_lock(
    hashtext(p_race_id::text),
    hashtext(v_club_id::text)
  );

  select coalesce(score, 50)
  into v_commitment_score
  from public.club_race_commitment_scores
  where club_id = v_club_id;

  v_commitment_score := coalesce(v_commitment_score, 50);

  select *
  into v_existing
  from public.race_team_entries
  where race_id = p_race_id
    and club_id = v_club_id
  order by created_at desc nulls last, id desc
  limit 1
  for update;

  if found then
    if v_existing.status in ('applied', 'accepted') then
      return jsonb_build_object(
        'success', true,
        'already_exists', true,
        'race_id', p_race_id,
        'club_id', v_club_id,
        'entry_id', v_existing.id,
        'entry_status', v_existing.status,
        'message', case
          when v_existing.status = 'accepted' then 'Already accepted.'
          else 'Application already submitted.'
        end
      );
    end if;

    if v_existing.status in ('withdrawn', 'cancelled') then
      update public.race_team_entries
      set
        status = 'applied',
        commitment_score_snapshot = v_commitment_score,
        acceptance_score = null,
        review_round = null,
        decision_reason = 'Application resubmitted by user',
        reviewed_at = null,
        final_decision_at = null,
        withdrawn_at = null,
        missed_startlist_at = null,
        updated_at = now()
      where id = v_existing.id
      returning id into v_entry_id;

      return jsonb_build_object(
        'success', true,
        'race_id', p_race_id,
        'club_id', v_club_id,
        'entry_id', v_entry_id,
        'entry_status', 'applied',
        'message', 'Application submitted.'
      );
    end if;

    return jsonb_build_object(
      'success', false,
      'error', 'cannot_apply_from_current_status',
      'entry_status', v_existing.status
    );
  end if;

  insert into public.race_team_entries (
    id,
    race_id,
    club_id,
    status,
    commitment_score_snapshot,
    acceptance_score,
    review_round,
    decision_reason,
    created_at,
    updated_at
  )
  values (
    gen_random_uuid(),
    p_race_id,
    v_club_id,
    'applied',
    v_commitment_score,
    null,
    null,
    'Application submitted by user',
    now(),
    now()
  )
  returning id into v_entry_id;

  return jsonb_build_object(
    'success', true,
    'race_id', p_race_id,
    'club_id', v_club_id,
    'entry_id', v_entry_id,
    'entry_status', 'applied',
    'message', 'Application submitted.'
  );
end;
$function$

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

  if not public.club_race_application_allowed_for_club_v1(p_race_id,v_club_id) then
    return jsonb_build_object('success',false,'error','club_applications_not_allowed','can_apply',false,'race_id',p_race_id,'message',case when upper(coalesce(v_race.category,'')) in ('1.AMA','2.AMA') then 'AMA races are reserved for Tier 4 amateur teams.' else 'Club applications are unavailable for national qualifications, national championships and national-team competitions.' end);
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
$function$

CREATE OR REPLACE FUNCTION public.quote_race_application_pre_uwt_policy_v1(p_race_id uuid, p_club_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_user_id uuid;
  v_club_id uuid;
  v_race record;
  v_rule record;
  v_existing record;
  v_commitment_score integer := 50;
  v_submitted_teams integer := 0;
  v_accepted_teams integer := 0;
  v_target_teams integer := 0;
  v_max_teams integer := 0;
  v_after_apply_teams integer := 0;
  v_target_ratio numeric := 1;
  v_pressure_penalty numeric := 0;
  v_acceptance_score numeric := 50;
  v_estimated_chance integer := 50;
  v_can_apply boolean := false;
  v_existing_status text := null;
  v_chance_label text := 'Medium';
  v_pressure_label text := 'Normal';
  v_open_label text := null;
  v_close_label text := null;
  v_team_list_label text := null;
  v_rider_deadline_label text := null;
begin
  v_user_id := auth.uid();

  if v_user_id is null then
    return jsonb_build_object(
      'success', false,
      'error', 'auth_required',
      'message', 'You need to be signed in to preview race applications.'
    );
  end if;

  v_club_id := p_club_id;

  if v_club_id is null then
    select public.get_my_primary_club_id()
    into v_club_id;
  end if;

  if v_club_id is null then
    return jsonb_build_object(
      'success', false,
      'error', 'club_not_found',
      'message', 'No club was found for the current user.'
    );
  end if;

  select *
  into v_race
  from public.races
  where id = p_race_id;

  if not found then
    return jsonb_build_object(
      'success', false,
      'error', 'race_not_found',
      'message', 'Race was not found.'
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
      'error', 'race_entry_rules_not_found',
      'message', 'Race entry rules were not found.'
    );
  end if;

  select *
  into v_existing
  from public.race_team_entries
  where race_id = p_race_id
    and club_id = v_club_id
  order by created_at desc nulls last, id desc
  limit 1;

  if found then
    v_existing_status := v_existing.status::text;
  end if;

  select coalesce(score, 50)
  into v_commitment_score
  from public.club_race_commitment_scores
  where club_id = v_club_id;

  v_commitment_score := coalesce(v_commitment_score, 50);

  select
    count(distinct club_id) filter (
      where status in ('applied', 'under_review', 'provisionally_accepted', 'accepted')
    )::integer,
    count(distinct club_id) filter (where status = 'accepted')::integer
  into
    v_submitted_teams,
    v_accepted_teams
  from public.race_team_entries
  where race_id = p_race_id;

  v_submitted_teams := coalesce(v_submitted_teams, 0);
  v_accepted_teams := coalesce(v_accepted_teams, 0);
  v_target_teams := coalesce(v_rule.target_teams, v_rule.max_teams, 0);
  v_max_teams := coalesce(v_rule.max_teams, v_target_teams, 0);

  v_after_apply_teams := v_submitted_teams + case
    when v_existing_status in ('applied', 'under_review', 'provisionally_accepted', 'accepted') then 0
    else 1
  end;

  if v_target_teams > 0 then
    v_target_ratio := least(1.25, greatest(0.15, v_target_teams::numeric / greatest(v_after_apply_teams, 1)));
    v_pressure_penalty := greatest(0, v_after_apply_teams - v_target_teams) * 2.0;
  else
    v_target_ratio := 1;
    v_pressure_penalty := 0;
  end if;

  v_acceptance_score :=
    (least(100, greatest(0, v_commitment_score)) * 0.70)
    + (least(1, v_target_ratio) * 30)
    - v_pressure_penalty;

  v_estimated_chance := round(least(95, greatest(5, v_acceptance_score)))::integer;

  if v_existing_status = 'accepted' then
    v_estimated_chance := 100;
  elsif v_existing_status in ('declined', 'missed_startlist') then
    v_estimated_chance := least(v_estimated_chance, 35);
  end if;

  v_chance_label := case
    when v_estimated_chance >= 85 then 'Very high chance'
    when v_estimated_chance >= 70 then 'High chance'
    when v_estimated_chance >= 45 then 'Medium chance'
    when v_estimated_chance >= 25 then 'Low chance'
    else 'Very low chance'
  end;

  v_pressure_label := case
    when v_target_teams <= 0 then 'Unknown pressure'
    when v_after_apply_teams <= v_target_teams then 'Low pressure'
    when v_after_apply_teams <= v_max_teams then 'Competitive field'
    else 'Over-subscribed'
  end;

  v_can_apply :=
    coalesce(v_rule.applications_status::text, 'closed') = 'open'
    and coalesce(v_race.status::text, 'scheduled') not in ('active', 'completed', 'archived', 'cancelled')
    and coalesce(v_existing_status, '') not in ('applied', 'under_review', 'provisionally_accepted', 'accepted')
    and public.club_race_application_allowed_for_club_v1(p_race_id,v_club_id);

  if v_rule.applications_open_season_number is not null
     and v_rule.applications_open_month_number is not null
     and v_rule.applications_open_day_number is not null then
    v_open_label := public.game_date_display_v1(
      v_rule.applications_open_season_number,
      v_rule.applications_open_month_number,
      v_rule.applications_open_day_number
    );
  end if;

  if v_rule.applications_close_season_number is not null
     and v_rule.applications_close_month_number is not null
     and v_rule.applications_close_day_number is not null then
    v_close_label := public.game_date_display_v1(
      v_rule.applications_close_season_number,
      v_rule.applications_close_month_number,
      v_rule.applications_close_day_number
    );
  end if;

  if v_rule.team_list_announcement_season_number is not null
     and v_rule.team_list_announcement_month_number is not null
     and v_rule.team_list_announcement_day_number is not null then
    v_team_list_label := public.game_date_display_v1(
      v_rule.team_list_announcement_season_number,
      v_rule.team_list_announcement_month_number,
      v_rule.team_list_announcement_day_number
    );
  end if;

  if v_rule.rider_submission_deadline_season_number is not null
     and v_rule.rider_submission_deadline_month_number is not null
     and v_rule.rider_submission_deadline_day_number is not null then
    v_rider_deadline_label := public.game_date_display_v1(
      v_rule.rider_submission_deadline_season_number,
      v_rule.rider_submission_deadline_month_number,
      v_rule.rider_submission_deadline_day_number
    );
  end if;

  return jsonb_build_object(
    'success', true,
    'race_id', p_race_id,
    'club_id', v_club_id,
    'race_name', v_race.name,
    'race_status', v_race.status,
    'applications_status', v_rule.applications_status,
    'existing_application_status', v_existing_status,
    'race_class_code', v_race.category,
    'race_format', case when coalesce(v_race.is_stage_race, false) then 'Stage race' else 'One day' end,
    'commitment_score', v_commitment_score,
    'acceptance_score_preview', round(v_acceptance_score)::integer,
    'estimated_acceptance_chance_pct', v_estimated_chance,
    'chance_label', v_chance_label,
    'chance_summary', case
      when v_existing_status = 'accepted' then 'Your team is already accepted.'
      when v_existing_status in ('applied', 'under_review', 'provisionally_accepted') then 'Your application is already submitted and waiting for review.'
      when v_can_apply then 'Estimated from your team commitment score, current applications, and available team slots. Final acceptance is decided when applications close.'
      else 'This race is not currently available for a new application.'
    end,
    'competition_pressure_label', v_pressure_label,
    'submitted_application_teams', v_submitted_teams,
    'applied_teams', v_submitted_teams,
    'accepted_teams', v_accepted_teams,
    'target_teams', v_target_teams,
    'min_teams', coalesce(v_rule.min_teams, 0),
    'max_teams', v_max_teams,
    'available_target_slots', greatest(0, v_target_teams - v_accepted_teams),
    'available_max_slots', greatest(0, v_max_teams - v_accepted_teams),
    'min_riders_per_team', v_rule.min_riders_per_team,
    'max_riders_per_team', v_rule.max_riders_per_team,
    'applications_open_label', v_open_label,
    'applications_close_label', v_close_label,
    'team_list_announcement_label', v_team_list_label,
    'rider_submission_deadline_label', v_rider_deadline_label,
    'can_apply', v_can_apply,
    'eligibility_message', case when upper(coalesce(v_race.category,'')) in ('1.AMA','2.AMA') and not public.club_race_application_allowed_for_club_v1(p_race_id,v_club_id) then 'AMA races are reserved for Tier 4 amateur teams.' else null end,
    'message', case
      when upper(coalesce(v_race.category,'')) in ('1.AMA','2.AMA') and not public.club_race_application_allowed_for_club_v1(p_race_id,v_club_id) then 'AMA races are reserved for Tier 4 amateur teams.'
      when v_can_apply then 'Application can be submitted.'
      when v_existing_status = 'accepted' then 'Team already accepted.'
      when v_existing_status in ('applied', 'under_review', 'provisionally_accepted') then 'Application already submitted.'
      when coalesce(v_rule.applications_status::text, 'closed') <> 'open' then 'Applications are not open.'
      else 'Application cannot be submitted right now.'
    end
  );
end;
$function$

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
    'team_tier_eligible', case when upper(trim(coalesce(r.category::text,''))) in ('1.AMA','2.AMA') then exists(select 1 from public.clubs c where c.id=p_club_id and c.club_tier::text='amateur') else true end,
    'eligibility_message', case when upper(coalesce(r.category,'')) in ('1.AMA','2.AMA') and not public.club_race_application_allowed_for_club_v1(p_race_id,p_club_id) then 'AMA races are reserved for Tier 4 amateur teams.' else null end,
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
$function$

commit;
