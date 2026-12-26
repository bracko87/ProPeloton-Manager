insert into public.system_monitor_processes(process_key,label,category,source_kind,description,incident_severity,email_alerts_enabled)
values ('rider_training_integrity_v1','Rider training integrity','training','business_check','Checks recorded training exceptions and missing daily activity.','high',false)
on conflict(process_key) do nothing;

create or replace function public.monitor_rider_training_integrity_v1()
returns jsonb language plpgsql security definer
set search_path = pg_catalog, public, private
as $$
declare
 r record;
 k text;
 n integer := 0;
 t timestamptz := clock_timestamp();
begin
 if not pg_try_advisory_xact_lock(hashtextextended('rider_training_integrity_v1',0)) then
  return jsonb_build_object('status','busy');
 end if;
 for r in
  select game_date,operation,max(id) as latest_id,count(*) as failures
  from private.training_processor_failures_v1
  where recorded_at >= now()-interval '30 days'
  group by game_date,operation
 loop
  k := 'rider_training_integrity_v1:exception:'||r.game_date||':'||r.operation||':'||r.latest_id;
  if not exists(select 1 from public.system_incidents where dedupe_key=k) then
   perform public.raise_system_incident_v1('rider_training_integrity_v1','high','Training processor failure',r.operation||' failed on '||r.game_date,k,to_jsonb(r));
  end if;
 end loop;
 for r in select * from private.daily_training_coverage_v1 where diagnostic='review_missing_regular_activity' loop
  k := 'rider_training_integrity_v1:coverage:'||r.activity_date;
  if not exists(select 1 from public.system_incidents where dedupe_key=k) then
   perform public.raise_system_incident_v1('rider_training_integrity_v1','warning','Missing regular training activity','Review processed training date '||r.activity_date,k,to_jsonb(r));
  end if;
 end loop;
 select count(*) into n from public.system_incidents where process_key='rider_training_integrity_v1' and status in ('open','acknowledged');
 insert into public.system_monitor_runs(process_key,status,started_at,finished_at,summary,details)
 values ('rider_training_integrity_v1',case when n>0 then 'warning' else 'success' end,t,clock_timestamp(),'Training integrity scan',jsonb_build_object('open_incidents',n));
 return jsonb_build_object('status',case when n>0 then 'warning' else 'success' end,'open_incidents',n);
end;
$$;
revoke all on function public.monitor_rider_training_integrity_v1() from public,anon,authenticated;
grant execute on function public.monitor_rider_training_integrity_v1() to service_role;
