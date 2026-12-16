CREATE OR REPLACE FUNCTION public.season_calendar_shift_json_v1(p_value jsonb, p_source_season integer, p_target_season integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
AS $function$
declare
  v_type text;
  v_result jsonb;
  v_text text;
  v_source_year text:=(1999+p_source_season)::text;
  v_target_year text:=(1999+p_target_season)::text;
begin
  if p_value is null then return null; end if;
  v_type:=jsonb_typeof(p_value);
  if v_type='object' then
    select coalesce(jsonb_object_agg(e.key,public.season_calendar_shift_json_v1(e.value,p_source_season,p_target_season)),'{}'::jsonb)
    into v_result from jsonb_each(p_value) e;
    return v_result;
  elsif v_type='array' then
    select coalesce(jsonb_agg(public.season_calendar_shift_json_v1(a.value,p_source_season,p_target_season)),'[]'::jsonb)
    into v_result from jsonb_array_elements(p_value) a;
    return v_result;
  elsif v_type='string' then
    v_text:=p_value#>>'{}';
    v_text:=replace(v_text,'Season '||p_source_season::text,'Season '||p_target_season::text);
    v_text:=replace(v_text,'S'||p_source_season::text||' ','S'||p_target_season::text||' ');
    v_text:=replace(v_text,v_source_year||'-',v_target_year||'-');
    return to_jsonb(v_text);
  end if;
  return p_value;
end;
$function$;
CREATE OR REPLACE FUNCTION public.process_race_application_daily_update_v1() RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"success":true,"fixture_daily_digest":true}'::jsonb $$;
-- Synthetic database only; exact baseline definitions from read-only catalog.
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
  v_current record; v_daily jsonb; u record; v_rule_count int:=0;
begin
  select * into v_current from public.get_current_game_date_parts() limit 1;
  if not found then return jsonb_build_object('success',false,'error','current_game_date_not_found'); end if;
  v_daily:=public.process_race_application_daily_update_v1();
  if v_current.month_number=1 and v_current.day_number=15 then
    for u in select distinct owner_user_id user_id from public.clubs where owner_user_id is not null and coalesce(club_type,'main')='main' and deleted_at is null loop
      perform public.create_user_game_notification_v1(u.user_id,'RACE_APPLICATION_RULE_CHANGE','Race application deadlines are changing',
        'Late-January races now close 3 days before the start. From February onward, applications close 7 days before each race. Review the calendar and apply early.',
        '/dashboard/calendar',jsonb_build_object('season_number',v_current.season_number,'rule','january_16_31_close_d3_february_onward_close_d7','preference_group','raceApplicationResults'),
        format('race_application_rule_change:s%s:jan15:%s',v_current.season_number,u.user_id),null);
      v_rule_count:=v_rule_count+1;
    end loop;
  end if;
  return jsonb_build_object('success',true,'daily_update',v_daily,'rule_change_users',v_rule_count);
end;
$function$;
