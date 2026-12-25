-- Travel-only foundation. No shared function replacements or reservation objects.
-- Disposable database review only; feature remains disabled.
begin;
-- Review candidate only. Not an automatically deployed migration.
-- No existing functions, race records, or fatigue values are changed.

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

-- No plan-writing RPC or runtime consumer yet. Do not enable the flag.


-- Review candidate; apply after foundation-review.sql in disposable DB only.

create or replace function private.ppm_effective_composition_deadline_v1(
 p_preparation_id uuid, p_existing_lock timestamp without time zone
) returns timestamp without time zone
language sql stable set search_path = pg_catalog
as $$
 select case when p_existing_lock is null then null
 when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
 then least(p_existing_lock,coalesce((select composition_lock_game_at
 from private.ppm_race_travel_plans_v1 where preparation_id=p_preparation_id),p_existing_lock))
 else p_existing_lock end
$$;
revoke all on function private.ppm_effective_composition_deadline_v1(uuid,timestamp without time zone) from public,anon,authenticated;
-- Verify normal and disabled paths without modifying any race data.
do $$
begin
 if private.ppm_effective_composition_deadline_v1(null,timestamp '2000-02-19 14:30')
 is distinct from timestamp '2000-02-19 14:30' then
 raise exception 'Normal deadline changed'; end if;
 if private.ppm_effective_composition_deadline_v1(null,null) is not null then
 raise exception 'Missing deadline must remain missing'; end if;
end $$;

-- Not yet wired to quote/save/finalizer. Stored early lock must be preserved
-- across postponements; no plan writer or feature activation is authorized.


-- Review candidate only. Apply after team-deadline-review.sql in disposable DB.

create or replace function private.ppm_team_composition_deadline_v1(
 p_race_id uuid, p_club_id uuid, p_existing_lock timestamp without time zone
) returns timestamp without time zone
language plpgsql stable set search_path = pg_catalog
as $$
declare v_preparation_id uuid;
begin
 if p_existing_lock is null then return null; end if;
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
 then return p_existing_lock; end if;
 if p_race_id is null or p_club_id is null then return p_existing_lock; end if;
 if not private.registration_v2_enabled(p_race_id) then return p_existing_lock; end if;
 select rp.id into strict v_preparation_id
 from public.race_preparations rp
 where rp.race_id=p_race_id and rp.club_id=p_club_id;
 return private.ppm_effective_composition_deadline_v1(v_preparation_id,p_existing_lock);
exception when no_data_found then return p_existing_lock;
end;
$$;
revoke all on function private.ppm_team_composition_deadline_v1(uuid,uuid,timestamp without time zone) from public,anon,authenticated;
do $$
begin
 if private.ppm_team_composition_deadline_v1(null,null,timestamp '2000-02-19 14:30')
 is distinct from timestamp '2000-02-19 14:30' then raise exception 'Normal deadline changed'; end if;
end $$;

-- Integration prerequisite: verify unique race/club preparation identity and
-- actual live function definitions before replacing any existing caller.
-- This helper does not install hooks or activate early travel.



-- Supersedes the uninstalled percentage proposal.
create or replace function private.ppm_arrival_recovery_points_v1(p_flight text,p_hotel text)
returns integer language sql immutable set search_path=pg_catalog as $$
 select case
 when p_flight='first' and p_hotel='premium' then 12
 when p_flight='business' and p_hotel='premium' then 10
 when p_flight in ('premium_economy','business','first') and p_hotel in ('standard','premium') then 8
 else 6 end
$$;
create or replace function private.ppm_fixed_arrival_recovery_v1(p_days integer,p_daily_points integer,p_rest_day integer,p_current_fatigue integer)
returns integer language sql immutable strict set search_path=pg_catalog as $$
 select case when p_days in (2,3) and p_rest_day between 1 and p_days-1
 then greatest(0,least(p_current_fatigue,p_daily_points,12)) else 0 end
$$;
revoke all on function private.ppm_arrival_recovery_points_v1(text,text),private.ppm_fixed_arrival_recovery_v1(integer,integer,integer,integer) from public,anon,authenticated;
do $test$
begin
 if private.ppm_arrival_recovery_points_v1('economy','budget')<>6
 or private.ppm_arrival_recovery_points_v1('premium_economy','standard')<>8
 or private.ppm_arrival_recovery_points_v1('business','premium')<>10
 or private.ppm_arrival_recovery_points_v1('first','premium')<>12
 or private.ppm_fixed_arrival_recovery_v1(3,12,1,100)<>12
 or private.ppm_fixed_arrival_recovery_v1(3,12,2,60)<>12
 or private.ppm_fixed_arrival_recovery_v1(3,12,2,5)<>5
 or private.ppm_fixed_arrival_recovery_v1(1,12,1,100)<>0
 or private.ppm_fixed_arrival_recovery_v1(2,12,2,100)<>0
 or private.ppm_fixed_arrival_recovery_v1(3,12,3,100)<>0
 then raise exception 'Fixed recovery primitive mismatch'; end if;
end $test$;

select 'FIXED POINT BALANCE PRIMITIVES PASSED' as result;

commit;
