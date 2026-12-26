-- Monitoring only: no training replay or skill mutations.
do $$
begin
 if not exists (select 1 from cron.job where jobname='rider-training-integrity-v1') then
  perform cron.schedule('rider-training-integrity-v1','8,23,38,53 * * * *','select public.monitor_rider_training_integrity_v1();');
 end if;
end;
$$;
