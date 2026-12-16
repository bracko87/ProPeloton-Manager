-- DRAFT ONLY. Apply to a disposable database after runtime-rollout-candidate.sql.
-- These are global ACL changes, not just v2: verify all scheduler/admin callers before release.
BEGIN;

-- Preserve the existing review algorithms. For opted-in races, even privileged
-- p_force callers cannot announce the final field ahead of the published cutoff.
-- Lock the same rule row as application submission and preliminary review.
DO $guard$
DECLARE name text; d text; anchor text:='  perform * from public.recalculate_race_entry_deadlines_v1(p_race_id);';
BEGIN
  FOREACH name IN ARRAY ARRAY['review_race_applications_pre_uwt_policy_v1','review_race_applications_uwt_v1']
  LOOP
    d:=pg_get_functiondef(('public.'||name||'(uuid,boolean)')::regprocedure);
    IF (length(d)-length(replace(d,anchor,'')))/length(anchor)<>1 THEN
      RAISE EXCEPTION 'Registration v2 final-review baseline changed: %',name;
    END IF;
    EXECUTE replace(d,anchor,$body$
  IF private.registration_v2_enabled(p_race_id) THEN
    PERFORM 1 FROM public.race_entry_rules WHERE race_id=p_race_id FOR UPDATE;
    IF NOT EXISTS (
      SELECT 1 FROM public.race_entry_rules rr JOIN public.races r ON r.id=rr.race_id
      WHERE rr.race_id=p_race_id AND r.status='scheduled'
        AND (public.get_current_game_timestamp() AT TIME ZONE 'UTC') >= (rr.metadata #>> '{registration_v2,final_team_list_game_at}')::timestamp
        AND (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < (rr.metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp
        AND coalesce(r.metadata->>'team_list_announcement_finalized','false') NOT IN ('true','1','yes')
    ) THEN RETURN jsonb_build_object('success',false,'error','registration_v2_final_review_not_due_or_already_finalized'); END IF;
    p_force:=false;
  END IF;
$body$||anchor);
  END LOOP;
END $guard$;

-- Revoke direct browser access from privileged lifecycle and notice writers.
REVOKE EXECUTE ON FUNCTION public.process_race_application_preselection_v1() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.process_race_application_preselection_v1() TO service_role;
REVOKE EXECUTE ON FUNCTION public.process_race_application_deadlines_v1() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.process_race_application_deadlines_v1() TO service_role;
REVOKE EXECUTE ON FUNCTION public.process_race_application_deadlines_v1_legacy_before_preselectio() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.process_race_application_deadlines_v1_legacy_before_preselectio() TO service_role;
REVOKE EXECUTE ON FUNCTION public.process_due_team_list_announcements_v1() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.process_due_team_list_announcements_v1() TO service_role;
REVOKE EXECUTE ON FUNCTION public.process_backlog_application_deadlines_split_one_v1(date,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.process_backlog_application_deadlines_split_one_v1(date,integer) TO service_role;
REVOKE EXECUTE ON FUNCTION public.review_race_applications_v1(uuid,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.review_race_applications_v1(uuid,boolean) TO service_role;
REVOKE EXECUTE ON FUNCTION public.review_race_applications_pre_uwt_policy_v1(uuid,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.review_race_applications_pre_uwt_policy_v1(uuid,boolean) TO service_role;
REVOKE EXECUTE ON FUNCTION public.review_race_applications_uwt_v1(uuid,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.review_race_applications_uwt_v1(uuid,boolean) TO service_role;
REVOKE EXECUTE ON FUNCTION public.auto_fill_race_ai_team_applications_v1(uuid,text,date) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.auto_fill_race_ai_team_applications_v1(uuid,text,date) TO service_role;
REVOKE EXECUTE ON FUNCTION public.auto_fill_race_ai_team_applications_season_v1(uuid,text,integer,integer,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.auto_fill_race_ai_team_applications_season_v1(uuid,text,integer,integer,integer) TO service_role;
REVOKE EXECUTE ON FUNCTION public.fill_race_ai_teams_hierarchy_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.fill_race_ai_teams_hierarchy_v1(uuid) TO service_role;
REVOKE EXECUTE ON FUNCTION public.fill_race_ai_teams_impl_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.fill_race_ai_teams_impl_v1(uuid) TO service_role;
REVOKE EXECUTE ON FUNCTION public.fill_race_ai_teams_pre_uwt_policy_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.fill_race_ai_teams_pre_uwt_policy_v1(uuid) TO service_role;
REVOKE EXECUTE ON FUNCTION public.fill_race_ai_teams_uwt_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.fill_race_ai_teams_uwt_v1(uuid) TO service_role;
REVOKE EXECUTE ON FUNCTION public.fill_race_ai_teams_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.fill_race_ai_teams_v1(uuid) TO service_role;
REVOKE EXECUTE ON FUNCTION public.mark_race_preparation_missed_startlist_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.mark_race_preparation_missed_startlist_v1(uuid,uuid,text) TO service_role;
REVOKE EXECUTE ON FUNCTION public.process_due_race_preparation_notifications_core_v1() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.process_due_race_preparation_notifications_core_v1() TO service_role;
REVOKE EXECUTE ON FUNCTION public.process_race_application_window_notifications_v1() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.process_race_application_window_notifications_v1() TO service_role;
REVOKE EXECUTE ON FUNCTION public.sync_race_application_statuses_v1() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.sync_race_application_statuses_v1() TO service_role;
REVOKE EXECUTE ON FUNCTION public.create_race_application_decision_notification_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.create_race_application_decision_notification_v1(uuid) TO service_role;
REVOKE EXECUTE ON FUNCTION public.create_user_game_notification_v1(uuid,text,text,text,text,jsonb,text,timestamp with time zone) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.create_user_game_notification_v1(uuid,text,text,text,text,jsonb,text,timestamp with time zone) TO service_role;
REVOKE EXECUTE ON FUNCTION public.finalize_race_team_list_announcement_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.finalize_race_team_list_announcement_v1(uuid) TO service_role;
-- Fail if inherited grants accidentally leave browser access.
DO $acl$
DECLARE sig text; f regprocedure;
BEGIN
  FOREACH sig IN ARRAY ARRAY['public.process_race_application_preselection_v1()',
'public.process_race_application_deadlines_v1()',
'public.process_race_application_deadlines_v1_legacy_before_preselectio()',
'public.process_due_team_list_announcements_v1()',
'public.process_backlog_application_deadlines_split_one_v1(date,integer)',
'public.review_race_applications_v1(uuid,boolean)',
'public.review_race_applications_pre_uwt_policy_v1(uuid,boolean)',
'public.review_race_applications_uwt_v1(uuid,boolean)',
'public.auto_fill_race_ai_team_applications_v1(uuid,text,date)',
'public.auto_fill_race_ai_team_applications_season_v1(uuid,text,integer,integer,integer)',
'public.fill_race_ai_teams_hierarchy_v1(uuid)',
'public.fill_race_ai_teams_impl_v1(uuid)',
'public.fill_race_ai_teams_pre_uwt_policy_v1(uuid)',
'public.fill_race_ai_teams_uwt_v1(uuid)',
'public.fill_race_ai_teams_v1(uuid)',
'public.mark_race_preparation_missed_startlist_v1(uuid,uuid,text)',
'public.process_due_race_preparation_notifications_core_v1()',
'public.process_race_application_window_notifications_v1()',
'public.sync_race_application_statuses_v1()',
'public.create_race_application_decision_notification_v1(uuid)',
'public.create_user_game_notification_v1(uuid,text,text,text,text,jsonb,text,timestamp with time zone)',
'public.finalize_race_team_list_announcement_v1(uuid)']
  LOOP
    f:=sig::regprocedure;
    IF has_function_privilege('anon',f,'EXECUTE') OR has_function_privilege('authenticated',f,'EXECUTE')
       OR NOT has_function_privilege('service_role',f,'EXECUTE') THEN
      RAISE EXCEPTION 'Registration scheduler ACL validation failed: %',sig;
    END IF;
  END LOOP;
END $acl$;
-- Avoid competing finalizers and preserve automatic eligible-rider fallback for marked races.
DO $guard_legacy$
BEGIN
 IF md5(pg_get_functiondef('public.process_due_race_preparation_deadlines_v1()'::regprocedure)) IS DISTINCT FROM 'd1eb71715ac010c29d0c38559aa15dea'
 THEN RAISE EXCEPTION 'Registration v2 legacy finalizer baseline changed'; END IF;
END $guard_legacy$;
CREATE OR REPLACE FUNCTION public.process_due_race_preparation_deadlines_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'finance'
AS $function$
declare
  v_current_game_date date;
  v_current_game_at timestamp without time zone;
  v_row record;
  v_deadline date;
  v_result jsonb;
  v_processed jsonb := '[]'::jsonb;
  v_failed jsonb := '[]'::jsonb;
begin
  v_current_game_date := public.get_current_game_date_date();
  v_current_game_at := public.get_current_game_timestamp()::timestamp without time zone;

  for v_row in
    select
      rp.id as race_preparation_id,
      rp.race_id,
      rp.club_id,
      r.name as race_name,
      rp.status,
      rp.startlist_status,
      rer.rider_submission_deadline_game_at as rider_deadline_game_at,
      coalesce(
        rer.rider_submission_deadline::date,
        make_date(
          1999 + rer.rider_submission_deadline_season_number::int,
          rer.rider_submission_deadline_month_number::int,
          rer.rider_submission_deadline_day_number::int
        ),
        r.start_date::date - interval '3 days'
      )::date as rider_deadline
    from public.race_preparations rp
    join public.races r
      on r.id = rp.race_id
    left join public.race_entry_rules rer
      on rer.race_id = rp.race_id
    where coalesce(rp.status, 'draft') = 'draft'
      and coalesce(rp.startlist_status, 'draft') = 'draft'
      -- Registration v2 uses the single authoritative startlist processor, including eligible-rider fallback.
      and not private.registration_v2_enabled(rp.race_id)
  loop
    v_deadline := v_row.rider_deadline;

    if v_row.rider_deadline_game_at is not null then
      if v_current_game_at < v_row.rider_deadline_game_at then continue; end if;
    elsif v_deadline is null or v_current_game_date < v_deadline then
      continue;
    end if;

    begin
      v_result := public.submit_race_preparation_v1(
        v_row.race_id,
        v_row.club_id,
        'auto-deadline-finalise-' || v_row.race_preparation_id::text
      );

      v_processed := v_processed || jsonb_build_array(
        jsonb_build_object(
          'race_preparation_id', v_row.race_preparation_id,
          'race_id', v_row.race_id,
          'race_name', v_row.race_name,
          'deadline', v_deadline,
          'result', v_result
        )
      );
    exception
      when others then
        v_failed := v_failed || jsonb_build_array(
          jsonb_build_object(
            'race_preparation_id', v_row.race_preparation_id,
            'race_id', v_row.race_id,
            'race_name', v_row.race_name,
            'deadline', v_deadline,
            'error', sqlerrm
          )
        );
    end;
  end loop;

  return jsonb_build_object(
    'success', true,
    'current_game_date', v_current_game_date,
    'processed', v_processed,
    'failed', v_failed
  );
end;
$function$;
REVOKE EXECUTE ON FUNCTION public.process_due_race_preparation_deadlines_v1() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.process_due_race_preparation_deadlines_v1() TO service_role;
DO $legacy_acl$
BEGIN
 IF has_function_privilege('anon','public.process_due_race_preparation_deadlines_v1()','EXECUTE')
 OR has_function_privilege('authenticated','public.process_due_race_preparation_deadlines_v1()','EXECUTE')
 OR NOT has_function_privilege('service_role','public.process_due_race_preparation_deadlines_v1()','EXECUTE')
 THEN RAISE EXCEPTION 'Registration v2 legacy finalizer ACL validation failed'; END IF;
END $legacy_acl$;

-- BEGIN registration_v2_access_guard
-- Existing browser paths use authenticated SECURITY DEFINER application/cancel
-- RPCs. Do not let table-level writes bypass sporting review or exact deadlines.
-- This is intentionally a global direct-write restriction, including legacy races;
-- trusted owner/service writers and public SELECT remain unchanged.
DO $access_baseline$
BEGIN
 IF md5(pg_get_functiondef('public.cancel_race_application_v1(uuid,uuid)'::regprocedure)) IS DISTINCT FROM '9bb9fcf9ae44e1c5ab56818af16df6d0' THEN
   RAISE EXCEPTION 'Registration v2 cancellation baseline changed';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.race_team_entries'::regclass AND relrowsecurity) THEN
   RAISE EXCEPTION 'Race entry RLS must already be enabled';
 END IF;
END $access_baseline$;
CREATE POLICY registration_v2_rpc_only_insert ON public.race_team_entries AS RESTRICTIVE FOR INSERT TO anon,authenticated WITH CHECK (false);
CREATE POLICY registration_v2_rpc_only_update ON public.race_team_entries AS RESTRICTIVE FOR UPDATE TO anon,authenticated USING (false) WITH CHECK (false);
CREATE POLICY registration_v2_rpc_only_delete ON public.race_team_entries AS RESTRICTIVE FOR DELETE TO anon,authenticated USING (false);
REVOKE INSERT,UPDATE,DELETE,TRUNCATE ON public.race_team_entries FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION public.cancel_race_application_v1(p_race_id uuid, p_club_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_user_id uuid;
  v_club_id uuid;
  v_race record;
  v_existing record;
  v_deleted_riders integer := 0;
  v_rule_metadata jsonb;
  v_marked boolean := false;
  v_now_game timestamp;
  v_lock_game timestamp;
begin
  v_user_id := auth.uid();

  if v_user_id is null then
    return jsonb_build_object(
      'success', false,
      'error', 'auth_required'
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
      'error', 'club_not_found'
    );
  end if;

  -- A temporary test manager may withdraw only an application for the
  -- precise club attached to its own ACTIVE 14-day lifecycle. This rejects
  -- expired test users and cross-club references. Permanent-user behavior
  -- remains untouched for compatibility with existing game workflows.
  if public.saturn_test_account_requires_guard_v1()
     and not public.saturn_test_account_can_mutate_v1(v_club_id) then
    return jsonb_build_object(
      'success',false,'error','test_account_ineligible_or_expired'
    );
  end if;

  -- Same owned, active, non-AI club boundary as the application RPC.
  if not exists (
    select 1 from public.clubs c where c.id=v_club_id
      and c.owner_user_id=v_user_id and c.deleted_at is null
      and c.is_active is true and c.is_ai is false
  ) then
    return jsonb_build_object('success',false,'error','club_access_denied');
  end if;

  -- Serialize cancellation with rule activation and final selection.
  select metadata into v_rule_metadata from public.race_entry_rules
    where race_id=p_race_id for update;
  v_marked := coalesce(v_rule_metadata#>>'{registration_v2,version}'='2',false);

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

  if coalesce(v_race.status::text, 'scheduled') in ('active', 'completed', 'archived', 'cancelled') then
    return jsonb_build_object(
      'success', false,
      'error', 'race_locked',
      'race_status', v_race.status
    );
  end if;

  perform pg_advisory_xact_lock(
    hashtext(p_race_id::text),
    hashtext(v_club_id::text)
  );

  select *
  into v_existing
  from public.race_team_entries
  where race_id = p_race_id
    and club_id = v_club_id
  order by created_at desc nulls last, id desc
  limit 1
  for update;

  if not found then
    return jsonb_build_object(
      'success', true,
      'already_cancelled', true,
      'race_id', p_race_id,
      'club_id', v_club_id,
      'entry_status', null,
      'message', 'No application found.'
    );
  end if;

  if v_marked then
    -- Re-read the clock after waiting for the rule and entry locks.
    v_now_game := public.get_current_game_timestamp() AT TIME ZONE 'UTC';
    v_lock_game := (v_rule_metadata#>>'{registration_v2,rider_lock_game_at}')::timestamp;
    if v_now_game is null or v_lock_game is null or v_now_game >= v_lock_game then
      return jsonb_build_object('success',false,'error','race_locked');
    end if;
    if v_existing.status in ('applied','under_review','provisionally_accepted')
      and ((v_rule_metadata#>>'{registration_v2,application_close_game_at}') is null
        or v_now_game >= (v_rule_metadata#>>'{registration_v2,application_close_game_at}')::timestamp)
    then return jsonb_build_object('success',false,'error','applications_closed'); end if;
    -- Never cancel an already financially finalized preparation.
    if exists(select 1 from public.race_preparations rp where rp.race_id=p_race_id and rp.club_id=v_club_id
      and (rp.finance_transaction_id is not null or rp.status in ('submitted','locked','sent_to_engine'))) then
      return jsonb_build_object('success',false,'error','race_locked');
    end if;
  end if;

  if v_existing.status not in ('applied', 'accepted')
     and not (v_marked and v_existing.status in ('under_review','provisionally_accepted')) then
    return jsonb_build_object(
      'success', true,
      'already_cancelled', true,
      'race_id', p_race_id,
      'club_id', v_club_id,
      'entry_id', v_existing.id,
      'entry_status', v_existing.status,
      'message', 'Application is already not active.'
    );
  end if;

  update public.race_team_entries
  set
    status = 'withdrawn',
    decision_reason = 'Application cancelled by user',
    withdrawn_at = now(),
    updated_at = now()
  where id = v_existing.id;

  if to_regclass('public.race_participant_riders') is not null then
    delete from public.race_participant_riders
    where race_id = p_race_id
      and team_id = case when v_marked then coalesce(v_existing.participating_club_id,v_club_id) else v_club_id end;

    get diagnostics v_deleted_riders = row_count;
  end if;

  return jsonb_build_object(
    'success', true,
    'race_id', p_race_id,
    'club_id', v_club_id,
    'entry_id', v_existing.id,
    'entry_status', 'withdrawn',
    'deleted_riders', v_deleted_riders,
    'message', 'Application cancelled.'
  );
end;
$function$;
-- Preserve authenticated application cancellation through its existing Edge/RPC.
REVOKE EXECUTE ON FUNCTION public.cancel_race_application_v1(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.cancel_race_application_v1(uuid,uuid) TO authenticated,service_role;
DO $access_post$
BEGIN
 IF has_table_privilege('authenticated','public.race_team_entries','INSERT,UPDATE,DELETE,TRUNCATE')
 OR has_table_privilege('anon','public.race_team_entries','INSERT,UPDATE,DELETE,TRUNCATE')
 OR NOT has_table_privilege('authenticated','public.race_team_entries','SELECT')
 OR NOT has_function_privilege('authenticated','public.cancel_race_application_v1(uuid,uuid)','EXECUTE')
 OR has_function_privilege('anon','public.cancel_race_application_v1(uuid,uuid)','EXECUTE')
 THEN RAISE EXCEPTION 'Registration entry direct-write/cancellation ACL validation failed'; END IF;
END $access_post$;
-- END registration_v2_access_guard

COMMIT;
