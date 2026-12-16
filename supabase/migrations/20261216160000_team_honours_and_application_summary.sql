-- Prepared for isolated validation. No production execution is implied.
-- Current-season race victories and final points, mountain and young classifications.
CREATE OR REPLACE FUNCTION public.team_ranking_honours_v1()
RETURNS TABLE(team_id uuid, victories integer, jerseys integer)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public', 'pg_temp'
AS $function$
WITH completed AS (
 SELECT r.id, max(s.stage_number) AS last_stage
 FROM public.races r JOIN public.race_stages s ON s.race_id=r.id
 WHERE r.status::text='completed' AND extract(year from r.start_date)=public.team_ranking_get_current_season_year_v1()
 GROUP BY r.id
), wins AS (
 SELECT x.team_id,count(DISTINCT x.race_id)::int AS victories
 FROM completed c JOIN public.race_stages s ON s.race_id=c.id AND s.stage_number=c.last_stage
 JOIN public.race_classification_standings x ON x.after_stage_id=s.id AND x.race_id=c.id AND x.rank=1
 WHERE x.classification_type::text='general' AND x.team_id IS NOT NULL GROUP BY x.team_id
), jerseys AS (
 SELECT x.team_id,count(DISTINCT (x.race_id,x.classification_type))::int AS jerseys
 FROM completed c JOIN public.race_stages s ON s.race_id=c.id AND s.stage_number=c.last_stage
 JOIN public.race_classification_standings x ON x.after_stage_id=s.id AND x.race_id=c.id AND x.rank=1
 WHERE x.classification_type::text IN ('points','mountain','young') AND x.team_id IS NOT NULL GROUP BY x.team_id
) SELECT coalesce(w.team_id,j.team_id) team_id,coalesce(w.victories,0) victories,coalesce(j.jerseys,0) jerseys FROM wins w FULL JOIN jerseys j ON j.team_id=w.team_id
$function$;
REVOKE ALL ON FUNCTION public.team_ranking_honours_v1() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.team_ranking_honours_v1() TO authenticated;

CREATE OR REPLACE FUNCTION public.upsert_user_daily_game_notification_v1(p_user_id uuid, p_type_code text, p_title text, p_message text, p_action_url text, p_payload_json jsonb, p_event_key text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type_id bigint;
  v_id bigint;
  v_payload jsonb;
  v_message text;
  v_changed boolean:=false;
begin
  if p_type_code='RACE_APPLICATION_DAILY_UPDATE' then
    perform pg_advisory_xact_lock(hashtextextended(p_user_id::text||':'||p_event_key,0));
  end if;
  select id into v_type_id from public.notification_types
  where code=p_type_code and is_active=true limit 1;
  if v_type_id is null then raise exception 'Notification type not found or inactive: %',p_type_code; end if;

  v_payload:=coalesce(p_payload_json,'{}'::jsonb)||jsonb_build_object('event_key',p_event_key,'type_code',p_type_code);
  v_message:=public.notification_daily_summary_message_v1(p_type_code,v_payload,p_message);

  select n.id into v_id
  from public.notifications n
  join public.user_notifications un on un.notification_id=n.id
  where un.user_id=p_user_id and un.deleted_at is null and n.payload_json->>'event_key'=p_event_key
  order by n.id desc limit 1;

  if v_id is null then
    insert into public.notifications(type_id,title,message,source,action_url,payload_json,created_at)
    values(v_type_id,p_title,v_message,'game',p_action_url,v_payload,now()) returning id into v_id;
    insert into public.user_notifications(user_id,notification_id,status,created_at)
    values(p_user_id,v_id,'unread',now());
  else
    select (n.type_id is distinct from v_type_id or n.title is distinct from p_title or n.message is distinct from v_message
      or n.action_url is distinct from p_action_url or n.payload_json is distinct from v_payload)
    into v_changed from public.notifications n where n.id=v_id;
    if v_changed then
      update public.notifications set type_id=v_type_id,title=p_title,message=v_message,action_url=p_action_url,payload_json=v_payload
      where id=v_id;
      if p_type_code <> 'RACE_APPLICATION_DAILY_UPDATE' then
        update public.user_notifications set status='unread',read_at=null
        where user_id=p_user_id and notification_id=v_id and deleted_at is null;
      end if;
    end if;
  end if;
  return v_id;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.process_race_application_daily_update_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date:=public.get_current_game_date_date();
  v_open jsonb; v_closing jsonb; v_pending jsonb;
  v_open_count int; v_closing_count int; v_pending_count int;
  v_created int:=0; u record; v_event_key text;
begin
  for u in
    select distinct c.owner_user_id as user_id
    from public.clubs c
    where c.owner_user_id is not null and coalesce(c.club_type,'main')='main' and c.deleted_at is null
  loop
    select count(*)::int,coalesce(jsonb_agg(jsonb_build_object(
      'race_id',r.id,'race_name',r.name,'category',r.category,'start_date',r.start_date::date,
      'applications_close',coalesce(rer.applications_close_game_date,public.make_game_rule_date_v1(rer.applications_close_season_number,rer.applications_close_month_number,rer.applications_close_day_number)),
      'days_until_close',coalesce(rer.applications_close_game_date,public.make_game_rule_date_v1(rer.applications_close_season_number,rer.applications_close_month_number,rer.applications_close_day_number))-v_today
    ) order by coalesce(rer.applications_close_game_date,public.make_game_rule_date_v1(rer.applications_close_season_number,rer.applications_close_month_number,rer.applications_close_day_number)),r.name),'[]'::jsonb)
    into v_open_count,v_open
    from public.races r join public.race_entry_rules rer on rer.race_id=r.id
    where r.status='scheduled' and rer.applications_status='open'
      and coalesce(rer.applications_open_game_date,public.make_game_rule_date_v1(rer.applications_open_season_number,rer.applications_open_month_number,rer.applications_open_day_number))<=v_today
      and coalesce(rer.applications_close_game_date,public.make_game_rule_date_v1(rer.applications_close_season_number,rer.applications_close_month_number,rer.applications_close_day_number))>v_today
      and r.start_date::date>v_today;

    select count(*)::int,coalesce(jsonb_agg(x.item order by x.close_on,x.race_name),'[]'::jsonb)
    into v_closing_count,v_closing
    from (
      select r.name race_name,
        coalesce(rer.applications_close_game_date,public.make_game_rule_date_v1(rer.applications_close_season_number,rer.applications_close_month_number,rer.applications_close_day_number)) close_on,
        jsonb_build_object('race_id',r.id,'race_name',r.name,'category',r.category,'start_date',r.start_date::date,
          'applications_close',coalesce(rer.applications_close_game_date,public.make_game_rule_date_v1(rer.applications_close_season_number,rer.applications_close_month_number,rer.applications_close_day_number)),
          'days_until_close',coalesce(rer.applications_close_game_date,public.make_game_rule_date_v1(rer.applications_close_season_number,rer.applications_close_month_number,rer.applications_close_day_number))-v_today) item
      from public.races r join public.race_entry_rules rer on rer.race_id=r.id
      where r.status='scheduled' and rer.applications_status='open'
        and coalesce(rer.applications_close_game_date,public.make_game_rule_date_v1(rer.applications_close_season_number,rer.applications_close_month_number,rer.applications_close_day_number)) between v_today+1 and v_today+3
    ) x;

    select count(*)::int,coalesce(jsonb_agg(jsonb_build_object('race_id',r.id,'race_name',r.name,'status',e.status,'start_date',r.start_date::date) order by r.start_date,r.name),'[]'::jsonb)
    into v_pending_count,v_pending
    from public.race_team_entries e
    join public.clubs c on c.id=e.club_id
    join public.races r on r.id=e.race_id
    where c.owner_user_id=u.user_id and e.status in ('applied','under_review','provisionally_accepted') and r.start_date::date>v_today;

    if coalesce(v_open_count,0)+coalesce(v_pending_count,0)>0 then
      -- Closing-soon summaries remain daily. Routine summaries are sent once per three game days.
      if coalesce(v_closing_count,0)>0 then
        v_event_key:='race_application_daily:'||u.user_id::text||':'||v_today::text;
      else
        v_event_key:='race_application_summary:'||u.user_id::text||':'||((v_today-date '2000-01-01')/3)::text;
        perform pg_advisory_xact_lock(hashtextextended(u.user_id::text||':race_application_summary',0));
        if exists (
          select 1 from public.user_notifications un
          join public.notifications n on n.id=un.notification_id
          join public.notification_types nt on nt.id=n.type_id
          where un.user_id=u.user_id and nt.code='RACE_APPLICATION_DAILY_UPDATE'
            and n.payload_json->>'game_date' >= (date '2000-01-01'+((v_today-date '2000-01-01')/3)*3)::text
            and n.payload_json->>'game_date' <= v_today::text
        ) then continue; end if;
      end if;
      perform public.upsert_user_daily_game_notification_v1(
        u.user_id,'RACE_APPLICATION_DAILY_UPDATE','Race applications update',
        format('%s application window%s open · %s closing within 3 days · %s application%s awaiting a decision.',
          coalesce(v_open_count,0),case when v_open_count=1 then '' else 's' end,coalesce(v_closing_count,0),coalesce(v_pending_count,0),case when v_pending_count=1 then '' else 's' end),
        '/dashboard/calendar',
        jsonb_build_object('game_date',v_today,'opened_or_open_count',v_open_count,'closing_soon_count',v_closing_count,'pending_count',v_pending_count,
          'open_races',v_open,'closing_soon_races',v_closing,'pending_applications',v_pending,
          'image_url','https://okuravitxocyevkexfgi.supabase.co/storage/v1/object/public/Admin%20Staff/Event%20images/Race%20Application%20are%20open.png'),
        v_event_key);
      v_created:=v_created+1;
    end if;
  end loop;
  return jsonb_build_object('success',true,'game_date',v_today,'daily_reports_checked_or_created',v_created);
end;
$function$
;
