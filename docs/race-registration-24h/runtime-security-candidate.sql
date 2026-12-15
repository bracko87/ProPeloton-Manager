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

COMMIT;
