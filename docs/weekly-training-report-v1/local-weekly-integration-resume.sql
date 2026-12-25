\set ON_ERROR_STOP on
do $$ begin if current_database() <> 'ppm_weekly_training_test' or inet_server_port() is distinct from 55432 then raise exception 'Isolated database required'; end if; end $$;
\ir backend-candidate.sql
begin;
insert into public.riders(id) values('00000000-0000-0000-0000-000000000001');
insert into public.rider_daily_activity values
('00000000-0000-0000-0000-000000000001','2000-01-31','regular_training','training','{"focus_code":"sprint"}','normal'),
('00000000-0000-0000-0000-000000000001','2000-02-01','camp','training_camp','{"focus_code":"endurance"}',null),
('00000000-0000-0000-0000-000000000001','2000-02-02','race','race','{}',null);
do $$
declare j jsonb;
begin
 j:=public.process_weekly_rider_development_for_window('2000-01-31','2000-02-06',false);
 if (select source_summary->'training_only_progress_v1' from public.rider_weekly_skill_changes where attribute_code='__summary__') is distinct from '["endurance","sprint"]'::jsonb then raise exception 'Training report mismatch'; end if;
 j:=public.process_weekly_rider_development_for_window('2000-01-31','2000-02-06',false);
 if j->>'reason' is distinct from 'already_processed' then raise exception 'Duplicate not skipped'; end if;
 if (select count(*) from public.rider_weekly_skill_changes where attribute_code='__summary__')<>1 then raise exception 'Duplicate report'; end if;
 raise notice 'PASS: actual weekly orchestration, training-only ranked report, duplicate protection';
end $$;
rollback;
-- Fixture schema remains in dedicated test database for inspection.
