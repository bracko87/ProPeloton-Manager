-- Disable only the recurring stage planning report; preserve past inbox records and scheduler contract.
CREATE OR REPLACE FUNCTION public.process_stage_planning_daily_report_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date:=public.get_current_game_date_date();
  u record; v_rows jsonb; v_total int; v_open int; v_soon int; v_locked int; v_missing int; v_count int:=0;
begin
  -- A disabled report must not scan race plans or call the daily upsert.
  if not exists (select 1 from public.notification_types where code = 'STAGE_PLANNING_DAILY_REPORT' and is_active = true) then
    return jsonb_build_object('success', true, 'game_date', v_today, 'daily_reports_checked_or_created', 0, 'disabled', true);
  end if;
  for u in select distinct owner_user_id user_id from public.clubs where owner_user_id is not null and coalesce(club_type,'main')='main' and deleted_at is null loop
    with base as (
      select r.id race_id,r.name race_name,r.category,rs.id stage_id,rs.stage_number,rs.name stage_name,rs.stage_date::date stage_date,
        rsp.id plan_id,coalesce(rsp.status,'missing') plan_status,
        coalesce(rsp.opens_on_game_date,rp.rider_submission_deadline_on,r.start_date::date-4) open_on,
        (rs.stage_date::timestamp + make_interval(hours=>coalesce(nullif(to_jsonb(rs)->>'planned_start_hour_number','')::int,r.planned_start_hour_number,9),mins=>coalesce(nullif(to_jsonb(rs)->>'planned_start_minute','')::int,r.planned_start_minute,30))-interval '3 hours') lock_at
      from public.race_team_entries e join public.clubs c on c.id=e.club_id join public.races r on r.id=e.race_id
      join public.race_stages rs on rs.race_id=r.id
      left join public.race_preparations rp on rp.race_id=r.id and (rp.club_id=e.club_id or rp.participating_club_id=e.club_id)
      left join public.race_stage_plans rsp on rsp.race_id=r.id and rsp.stage_id=rs.id and (rp.id is null or rsp.race_preparation_id=rp.id)
      where c.owner_user_id=u.user_id and e.status='accepted' and rs.stage_date::date between v_today-1 and v_today+30
    ), items as (
      select *,case
        when plan_id is null and lock_at::date<=v_today then 'missing_at_lock'
        when plan_status='locked' and (coalesce(locked_date,lock_at::date)>=v_today-1) then 'locked'
        when plan_status<>'locked' and lock_at::date between v_today and v_today+2 then 'lock_soon'
        when plan_status<>'locked' and v_today>=open_on and v_today<lock_at::date then 'open'
        else null end report_state
      from (select b.*, (select rsp2.locked_at::date from public.race_stage_plans rsp2 where rsp2.id=b.plan_id) locked_date from base b) q
    )
    select count(*)::int,count(*) filter(where report_state='open')::int,count(*) filter(where report_state='lock_soon')::int,
      count(*) filter(where report_state='locked')::int,count(*) filter(where report_state='missing_at_lock')::int,
      coalesce(jsonb_agg(jsonb_build_object('race_id',race_id,'race_name',race_name,'category',category,'stage_id',stage_id,'stage_number',stage_number,'stage_name',stage_name,
        'stage_date',stage_date,'plan_status',plan_status,'opens_on',open_on,'lock_at',lock_at,'report_state',report_state)
        order by case report_state when 'missing_at_lock' then 0 when 'lock_soon' then 1 when 'open' then 2 else 3 end,stage_date,race_name,stage_number)
        filter(where report_state is not null),'[]'::jsonb)
    into v_total,v_open,v_soon,v_locked,v_missing,v_rows from items where report_state is not null;

    if coalesce(v_total,0)>0 then
      perform public.upsert_user_daily_game_notification_v1(u.user_id,'STAGE_PLANNING_DAILY_REPORT','Stage planning report',
        format('%s missing at lock · %s lock soon · %s open · %s locked/recent.',coalesce(v_missing,0),coalesce(v_soon,0),coalesce(v_open,0),coalesce(v_locked,0)),
        '/dashboard/race-preparation?tab=stagePlans',
        jsonb_build_object('game_date',v_today,'missing_at_lock_count',v_missing,'lock_soon_count',v_soon,'open_count',v_open,'locked_count',v_locked,'stages',v_rows,
          'image_url','https://okuravitxocyevkexfgi.supabase.co/storage/v1/object/public/Admin%20Staff/Event%20images/Stage%20plan%20open.png'),
        'stage_planning_daily:'||u.user_id::text||':'||v_today::text);
      v_count:=v_count+1;
    end if;
  end loop;
  return jsonb_build_object('success',true,'game_date',v_today,'daily_reports_checked_or_created',v_count);
end;
$function$;

update public.notification_types
set is_active = false
where code = 'STAGE_PLANNING_DAILY_REPORT';
