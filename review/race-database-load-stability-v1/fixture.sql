CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE SCHEMA private; CREATE SCHEMA cron; CREATE SCHEMA net; CREATE SCHEMA vault;
CREATE TABLE cron.job(jobid bigint PRIMARY KEY,active boolean,schedule text,command text);
INSERT INTO cron.job VALUES(60,true,'*/15 * * * *','select public.race_engine_due_stage_watchdog_run_v1();');
CREATE FUNCTION cron.alter_job(job_id bigint,command text) RETURNS void LANGUAGE sql AS $$ UPDATE cron.job j SET command=$2 WHERE j.jobid=$1 $$;
CREATE TABLE vault.decrypted_secrets(name text,decrypted_secret text);
INSERT INTO vault.decrypted_secrets VALUES('universal_race_worker_secret_v1','fixture-only');
CREATE TABLE private.fixture_clock(t timestamp);
INSERT INTO private.fixture_clock VALUES('2000-02-10 12:00');
CREATE FUNCTION public.get_current_game_timestamp() RETURNS timestamp LANGUAGE sql STABLE AS $$SELECT t FROM private.fixture_clock$$;
CREATE TABLE public.race_engine_runtime_control_v1(singleton_id boolean PRIMARY KEY,typescript_lifecycle_enabled boolean,typescript_activation_game_at timestamp,typescript_calculation_lead_hours integer);
INSERT INTO public.race_engine_runtime_control_v1 VALUES(true,true,'2000-02-01 00:00',3);
CREATE TABLE public.races(id uuid PRIMARY KEY,name text,planned_start_hour_number int,planned_start_minute int,planned_start_time_label text);
CREATE TABLE public.race_stages(id uuid PRIMARY KEY,race_id uuid,stage_number int,stage_date date,stage_format text,weather_cancelled boolean,planned_start_hour_number int,planned_start_minute int,planned_start_time_label text);
CREATE TABLE public.race_stage_authoritative_runs(stage_id uuid PRIMARY KEY);
CREATE TABLE public.race_stage_automation_state(stage_id uuid PRIMARY KEY,simulation_run_id uuid,last_status text,last_published_at timestamptz,details jsonb);
CREATE TABLE public.race_stage_simulation_runs(id uuid PRIMARY KEY,stage_id uuid,status text,engine_version text,simulation_mode text,result_summary_json jsonb,updated_at timestamptz,started_at timestamptz,created_at timestamptz);
CREATE TABLE public.race_stage_calculation_quarantine_v1(stage_id uuid PRIMARY KEY);
CREATE TABLE public.race_engine_due_stage_watchdog_v1(stage_id uuid PRIMARY KEY,race_id uuid,stage_start_game_at timestamp,calculation_due_game_at timestamp,last_checked_game_at timestamp,ready boolean,reason text,readiness jsonb,repair_result jsonb,first_blocked_at timestamptz,last_blocked_at timestamptz,blocked_check_count int,updated_at timestamptz);
CREATE TABLE public.race_engine_calculation_survival_audit_v1(stage_id uuid,race_id uuid,simulation_run_id uuid,action text,reason text,details jsonb);
CREATE TABLE private.fixture_calls(kind text,run_id uuid);
CREATE FUNCTION net.http_post(url text,headers jsonb,body jsonb,timeout_milliseconds int) RETURNS bigint LANGUAGE plpgsql AS $$BEGIN INSERT INTO private.fixture_calls VALUES(url,NULL); RETURN 1; END$$;
CREATE FUNCTION public.process_due_race_startlist_deadlines_v1() RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN INSERT INTO private.fixture_calls VALUES('deadline',NULL); RETURN '{"failed":[]}'::jsonb; END$$;
CREATE FUNCTION public.race_startlist_engine_readiness_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"ready":true}'::jsonb$$;
CREATE FUNCTION public.race_startlist_engine_self_heal_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE FUNCTION public.repair_race_startlist_consistency_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE FUNCTION public.finalize_race_team_list_announcement_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE FUNCTION public.finalize_race_startlist_captains_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE FUNCTION public.universal_race_stage_survival_recover_v1() RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE TABLE private.fixture_notification_failure(fail boolean); INSERT INTO private.fixture_notification_failure VALUES(false);
CREATE FUNCTION public.race_engine_create_results_summary_notifications_v1(uuid) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN IF (SELECT fail FROM private.fixture_notification_failure) THEN RAISE EXCEPTION 'injected notification failure'; END IF; INSERT INTO private.fixture_calls VALUES('notification',$1); RETURN '{"created_personalized_notification_count":1}'::jsonb; END$$;
INSERT INTO public.races SELECT md5('race'||i)::uuid,'race '||i,NULL,NULL,NULL FROM generate_series(1,1762) i;
INSERT INTO public.race_stages SELECT md5('stage'||i)::uuid,md5('race'||i)::uuid,1,
 CASE WHEN i<=80 THEN '2000-02-10'::date WHEN i<=140 THEN '2000-02-09'::date ELSE '2000-01-01'::date+(i%50) END,
 CASE WHEN i%11=0 THEN 'time_trial' ELSE 'road_race' END,i%13=0,
 CASE WHEN i<=80 THEN 11+(i%5) ELSE i%24 END,CASE WHEN i%7=0 THEN 45 ELSE 0 END,NULL
 FROM generate_series(1,1762) i;
INSERT INTO public.race_stage_authoritative_runs SELECT id FROM public.race_stages WHERE id IN (SELECT md5('stage'||i)::uuid FROM generate_series(1,1762) i WHERE i%17=0);
INSERT INTO public.race_stage_simulation_runs SELECT md5('run'||i)::uuid,md5('stage'||i)::uuid,'completed','race_engine_ts_v1','deterministic_road_race_v1',jsonb_build_object('calculation_contract','old','data',(SELECT string_agg(md5(i::text||':'||j::text),'') FROM generate_series(1,4096) j)) || CASE WHEN i<=135 THEN '{"results_summary_notification_processed_at":"2000-02-01"}'::jsonb ELSE '{}'::jsonb END,now(),now(),now() FROM generate_series(1,139) i;
INSERT INTO public.race_stage_automation_state SELECT stage_id,id,'published','2000-02-01'::timestamptz + row_number() over(order by id)*interval '1 minute','{}' FROM public.race_stage_simulation_runs;

CREATE INDEX ON public.race_stages(stage_date); CREATE INDEX ON public.race_stage_simulation_runs(stage_id); CREATE INDEX ON public.race_stage_simulation_runs(stage_id,created_at,id); ANALYZE;
UPDATE public.race_stages SET planned_start_hour_number=NULL,planned_start_time_label='12:30' WHERE id=md5('stage'||1)::uuid; UPDATE public.race_stages SET planned_start_hour_number=NULL,planned_start_time_label='29:59' WHERE id=md5('stage'||2)::uuid; UPDATE public.race_stages SET planned_start_hour_number=12,planned_start_minute=60 WHERE id=md5('stage'||3)::uuid;
