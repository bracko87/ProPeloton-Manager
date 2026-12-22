-- Review candidate only. Not an automatically deployed migration.
-- No existing functions, race records, or fatigue values are changed.
begin;
create table if not exists private.ppm_travel_engine_config_v1 (
  singleton boolean primary key default true check (singleton),
  enabled boolean not null default false
);
insert into private.ppm_travel_engine_config_v1(singleton,enabled)
values(true,false) on conflict(singleton) do nothing;
alter table private.ppm_travel_engine_config_v1 enable row level security;
revoke all on private.ppm_travel_engine_config_v1 from public, anon, authenticated;

create table if not exists private.ppm_race_travel_plans_v1 (
  preparation_id uuid primary key references public.race_preparations(id) on delete restrict,
  travel_days smallint not null check(travel_days in (2,3)),
  race_start_game_at timestamp without time zone not null,
  departure_game_at timestamp without time zone generated always as
    (race_start_game_at - travel_days * interval '1 day') stored,
  composition_lock_game_at timestamp without time zone generated always as
    (race_start_game_at - (travel_days + 1) * interval '1 day') stored,
  created_at timestamptz not null default now()
);
alter table private.ppm_race_travel_plans_v1 enable row level security;
revoke all on private.ppm_race_travel_plans_v1 from public, anon, authenticated;

-- Pure helper. Normal plans retain their existing authoritative lock.
create or replace function private.ppm_travel_schedule_v1(
  p_start timestamp without time zone,
  p_existing_lock timestamp without time zone,
  p_days integer
) returns table(departure_game_at timestamp without time zone,
                composition_lock_game_at timestamp without time zone)
language sql immutable strict set search_path = pg_catalog
as $$
 select p_start - p_days * interval '1 day',
 case when p_days = 1 then p_existing_lock
 else least(p_existing_lock, p_start - (p_days+1)*interval '1 day') end
 where p_days in (1,2,3) and p_existing_lock < p_start
$$;
revoke all on function private.ppm_travel_schedule_v1(timestamp without time zone,timestamp without time zone,integer) from public, anon, authenticated;
commit;
-- No plan-writing RPC or runtime consumer yet. Do not enable the flag.
