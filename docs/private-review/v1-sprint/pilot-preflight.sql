-- Read-only. Must return one eligible row immediately before any approval.
with settings as (
  select public.get_current_game_timestamp()::timestamp game_now,
         typescript_calculation_lead_hours lead_hours,
         active_engine='typescript_v1' and typescript_lifecycle_enabled
           and typescript_execution_enabled and not legacy_execution_enabled ts_ready
  from public.race_engine_runtime_control_v1 where singleton_id
), stage as (
  select s.*,r.name race_name,public.race_stage_planned_start_game_at_v1(s.id)::timestamp start_game
  from public.race_stages s join public.races r on r.id=s.race_id
  where s.id='d5c73ef5-1124-4a32-ba71-464f9a98b608'
), checks as (
  select s.id,s.race_name,c.game_now,s.start_game,
    s.start_game-make_interval(hours=>c.lead_hours::integer) as due_game,
    c.ts_ready and c.lead_hours=5 as expected_runtime,
    s.race_id='37170a28-709b-44d2-b961-e119e29affc4' and s.stage_number=1
      and s.stage_format='road_race' and s.terrain_type='mountain'
      and s.finish_type='flat_finish' and s.is_summit_finish is false
      and s.weather_cancelled is false and s.elevation_gain_m=2860
      and s.start_game=timestamp '2000-02-01 12:30' as expected_stage,
    exists(select from pg_trigger where tgrelid='public.race_stage_simulation_runs'::regclass
      and tgname='pin_mountain_claim_v1' and tgenabled in ('O','A')) as binding_ready,
    not exists(select from private.mountain_approval_v1 where stage_id=s.id)
      and not exists(select from private.mountain_route_v1 where stage_id=s.id)
      and not exists(select from private.mountain_run_v1 where stage_id=s.id)
      and not exists(select from public.race_engine_mountain_pilot_audit_v1 where stage_id=s.id)
      as no_other_pilot,
    not exists(select from public.race_stage_simulation_runs where stage_id=s.id)
      and not exists(select from public.race_stage_authoritative_runs where stage_id=s.id)
      and not exists(select from public.race_stage_automation_state where stage_id=s.id)
      and not exists(select from public.race_stage_calculation_quarantine_v1 where stage_id=s.id)
      and not exists(select from public.race_engine_scenario_runs where stage_id=s.id)
      and not exists(select from public.race_stage_engine_upgrade_retry_budget_v1 where stage_id=s.id)
      and not exists(select from public.race_stage_results where stage_id=s.id)
      and not exists(select from public.race_stage_point_results where stage_id=s.id)
      as untouched,
    not exists(select from public.race_stage_safe_calculation_v1 where stage_id=s.id)
      and not exists(select from public.race_safe_checkpoint_shards_v1 where stage_id=s.id)
      and not exists(select from public.race_safe_checkpoint_frames_v1 where stage_id=s.id)
      and not exists(select from public.race_safe_checkpoint_transfer_chunks_v1 where stage_id=s.id)
      as no_checkpoints
  from stage s cross join settings c
)
select *, (expected_runtime and expected_stage and binding_ready and no_other_pilot and untouched
           and no_checkpoints and game_now<due_game) is true as eligible
from checks;
