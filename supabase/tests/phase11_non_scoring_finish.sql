-- Read-only regression for the Phase 11 point INSERT. Expect zero rows.
-- Compare the installed projection before exercising it with synthetic inputs.
with installed as (
  select prosrc as body
  from pg_proc
  where oid = 'public.universal_race_stage_finalize_core_survival_v1(uuid)'::regprocedure
),
checks as (
with cases(label,kind,pts,bonus,place,finish,run_id,awards,expected,expected_pts,expected_bonus) as (values
('zero finish','FINISH','[]','[]',1,'finished',1,'[]',1,0,0),
('zero row in output','FINISH','[]','[]',1,'finished',1,'[{"rank":1,"pointsAwarded":0}]',1,0,0),
('scoring','FINISH','[10]','[]',1,'finished',1,'[{"rank":1,"pointsAwarded":10}]',1,10,0),
('bonus','FINISH','[]','[3]',1,'finished',1,'[{"rank":1,"bonusSecondsAwarded":3}]',1,0,3),
('missing scoring','FINISH','[3]','[]',1,'finished',1,'[]',0,0,0),
('start','START','[]','[]',1,'finished',1,'[]',0,0,0),
('intermediate','KOM','[]','[]',1,'finished',1,'[]',0,0,0),
('dns','FINISH','[]','[]',1,'dns',1,'[]',0,0,0),
('dnf','FINISH','[]','[]',1,'dnf',1,'[]',0,0,0),
('other run','FINISH','[]','[]',1,'finished',2,'[]',0,0,0),
('second','FINISH','[]','[]',2,'finished',1,'[]',0,0,0)
)
select label, n=expected and p=expected_pts and b=expected_bonus pass from cases c
cross join lateral (select 1 id, 11 race_id, 22 stage_id, jsonb_build_object('publication',jsonb_build_object('pointResults',awards::jsonb)) v_output) v_run
cross join lateral (
 with results as (select 11 race_id,22 stage_id,'00000000-0000-0000-0000-000000000001'::uuid rider_id,'00000000-0000-0000-0000-000000000001'::uuid team_id,place rank,finish status,run_id simulation_run_id,'winner' rider_name_snapshot,'team' team_name_snapshot),
 gates as (select 22 stage_id,'00000000-0000-0000-0000-000000000001'::uuid id,kind point_type,pts::jsonb points_scheme,bonus::jsonb time_bonus_seconds)
 select count(*) n,coalesce(sum(points),0) p,coalesce(sum(seconds),0) b from (
  select
    v_run.race_id,
    v_run.stage_id,
    nullif(row ->> 'pointId', '')::uuid,
    nullif(row ->> 'riderId', '')::uuid,
    nullif(row ->> 'teamId', '')::uuid,
    nullif(row ->> 'rank', '')::integer,
    coalesce(nullif(row ->> 'pointsAwarded', '')::integer, 0),
    coalesce(nullif(row ->> 'bonusSecondsAwarded', '')::integer, 0),
    row ->> 'riderNameSnapshot',
    row ->> 'teamNameSnapshot',
    clock_timestamp()
  from jsonb_array_elements(coalesce(v_output #> '{publication,pointResults}', '[]'::jsonb)) row
  where coalesce(nullif(row ->> 'pointsAwarded', '')::integer, 0) <> 0
     or coalesce(nullif(row ->> 'bonusSecondsAwarded', '')::integer, 0) <> 0
  union all
  -- A non-scoring FINISH still needs one winner for authority validation.
  -- Use this run's official classified finisher, never replay order or a guessed rider.
  select sr.race_id, sr.stage_id, gate.id, sr.rider_id, sr.team_id, 1,
         0, 0, sr.rider_name_snapshot, sr.team_name_snapshot, clock_timestamp()
  from results sr
  join gates gate on gate.stage_id = sr.stage_id
  where sr.stage_id = v_run.stage_id
    and sr.race_id = v_run.race_id
    and sr.simulation_run_id = v_run.id
    and sr.rank = 1 and sr.status = 'finished' and sr.rider_id is not null
    and upper(gate.point_type) = 'FINISH'
    and jsonb_array_length(gate.points_scheme) = 0
    and jsonb_array_length(gate.time_bonus_seconds) = 0
 ) candidates(race_id,stage_id,point_id,rider_id,team_id,rank,points,seconds,rider_name,team_name,created_at)
) t
)
select label from checks where pass is not true
union all
select 'Review fixture against current publisher' from installed
where strpos(body, $sql$  select
    v_run.race_id,
    v_run.stage_id,
    nullif(row ->> 'pointId', '')::uuid,
    nullif(row ->> 'riderId', '')::uuid,
    nullif(row ->> 'teamId', '')::uuid,
    nullif(row ->> 'rank', '')::integer,
    coalesce(nullif(row ->> 'pointsAwarded', '')::integer, 0),
    coalesce(nullif(row ->> 'bonusSecondsAwarded', '')::integer, 0),
    row ->> 'riderNameSnapshot',
    row ->> 'teamNameSnapshot',
    clock_timestamp()
  from jsonb_array_elements(coalesce(v_output #> '{publication,pointResults}', '[]'::jsonb)) row
  where coalesce(nullif(row ->> 'pointsAwarded', '')::integer, 0) <> 0
     or coalesce(nullif(row ->> 'bonusSecondsAwarded', '')::integer, 0) <> 0
  union all
  -- A non-scoring FINISH still needs one winner for authority validation.
  -- Use this run's official classified finisher, never replay order or a guessed rider.
  select sr.race_id, sr.stage_id, gate.id, sr.rider_id, sr.team_id, 1,
         0, 0, sr.rider_name_snapshot, sr.team_name_snapshot, clock_timestamp()
  from public.race_stage_results sr
  join public.race_stage_points gate on gate.stage_id = sr.stage_id
  where sr.stage_id = v_run.stage_id
    and sr.race_id = v_run.race_id
    and sr.simulation_run_id = v_run.id
    and sr.rank = 1 and sr.status = 'finished' and sr.rider_id is not null
    and upper(gate.point_type) = 'FINISH'
    and jsonb_array_length(gate.points_scheme) = 0
    and jsonb_array_length(gate.time_bonus_seconds) = 0$sql$) = 0
   or strpos(body, $sql$'publication_pending', false$sql$) = 0;
