-- Regression: clone production constraints into temporary tables; no player data is read or written.
-- Run after migrations; exercises the same conflict targets as the frontend save calls.
do $test$
declare f text;
begin
  create temporary table ppm_team_focus_probe (like public.club_regular_training_defaults including all) on commit drop;
  create temporary table ppm_rider_focus_probe (like public.rider_regular_training_plans including all) on commit drop;
  foreach f in array array['general', 'endurance', 'sprint', 'climbing', 'flat', 'time_trial', 'recovery', 'day_off', 'resistance', 'race_iq', 'teamwork'] loop
    insert into ppm_team_focus_probe(club_id,focus_code) values ('00000000-0000-0000-0000-000000000001',f) on conflict (club_id) do update set focus_code=excluded.focus_code;
    insert into ppm_rider_focus_probe(rider_id,club_id,focus_code) values ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001',f) on conflict (rider_id) do update set focus_code=excluded.focus_code;
    if f <> 'day_off' and not exists(select 1 from public.get_regular_training_focus_distribution(f)) then raise exception 'Missing engine support for %',f; end if;
  end loop;
  begin
    update ppm_team_focus_probe set focus_code='invalid_focus';
    raise exception 'Invalid team focus accepted';
  exception when check_violation then null; end;
  begin
    update ppm_rider_focus_probe set focus_code='invalid_focus';
    raise exception 'Invalid rider focus accepted';
  exception when check_violation then null; end;
end $test$;
select '22 valid focus upserts (11 per table), 2 invalid rejections, 10 engine distributions' as post_migration_passed;
