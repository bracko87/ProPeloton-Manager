begin;
set local lock_timeout='3s';
-- 01-foundation.sql
-- Travel-only foundation. No shared function replacements or reservation objects.
-- Disposable database review only; feature remains disabled.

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


-- 02-fatigue-runtime.sql
-- Travel-only runtime candidate; no reservation objects or activation.

-- Disposable review only. No runtime writers or activation.

create table private.ppm_travel_fatigue_ledger_v1 (
 preparation_id uuid not null references private.ppm_race_travel_plans_v1(preparation_id) on delete restrict,
 rider_id uuid not null references public.riders(id) on delete restrict,
 departure_date date not null,
 travel_days smallint not null check(travel_days in (2,3)),
 daily_recovery_points smallint not null check(daily_recovery_points in (6,8,10,12)),
 actual_fatigue smallint not null check(actual_fatigue between 0 and 10),
 primary key(preparation_id,rider_id),
 unique(rider_id,departure_date)
);
create table private.ppm_travel_recovery_ledger_v1 (
 preparation_id uuid not null,
 rider_id uuid not null,
 recovery_date date not null,
 actual_recovery smallint not null check(actual_recovery between 0 and 12),
 primary key(preparation_id,rider_id,recovery_date),
 unique(rider_id,recovery_date),
 foreign key(preparation_id,rider_id) references private.ppm_travel_fatigue_ledger_v1(preparation_id,rider_id) on delete restrict
);
alter table private.ppm_travel_fatigue_ledger_v1 enable row level security;
alter table private.ppm_travel_recovery_ledger_v1 enable row level security;
revoke all on private.ppm_travel_fatigue_ledger_v1,private.ppm_travel_recovery_ledger_v1 from public,anon,authenticated;

-- Runtime contract: write actual post-clamp fatigue increment in the same
-- transaction as the rider update; use immutable departure snapshot.
-- Recovery writer must verify arrival, reservation, no race/travel activity,
-- eligible day, remaining half-load budget and actual post-floor reduction.
-- Duplicate ledger keys must not cause duplicate rider updates.
-- No historical backfill; do not activate until integration tests pass.

-- Local review only. No activation.

alter table private.ppm_race_travel_plans_v1
 add column actual_departure_game_at timestamp;
create or replace function private.ppm_record_departure_v1(p_preparation uuid,p_at timestamp)
returns boolean language plpgsql set search_path=pg_catalog as $$
begin
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return false; end if;
 update private.ppm_race_travel_plans_v1 t
 set actual_departure_game_at=p_at
 from public.race_preparations p,public.races r
 where t.preparation_id=p_preparation and p.id=t.preparation_id and r.id=p.race_id
 and t.actual_departure_game_at is null
 and p_at>=t.departure_game_at and p_at<t.race_start_game_at
 and p.status in ('submitted','locked','sent_to_engine')
 and r.status in ('scheduled','active')
 and exists(select 1 from public.race_preparation_riders s where s.race_preparation_id=t.preparation_id);
 return found;
end $$;
revoke all on function private.ppm_record_departure_v1(uuid,timestamp) from public,anon,authenticated;
create or replace function private.ppm_prevent_departure_rewrite_v1()
returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if old.actual_departure_game_at is not null and new.actual_departure_game_at is distinct from old.actual_departure_game_at then
 raise exception 'Recorded departure cannot be rewritten';
 end if;
 return new;
end $$;
revoke all on function private.ppm_prevent_departure_rewrite_v1() from public,anon,authenticated;
create trigger ppm_prevent_departure_rewrite_v1 before update on private.ppm_race_travel_plans_v1
for each row execute function private.ppm_prevent_departure_rewrite_v1();

-- Pending: trusted clock processor, missed departures, reschedule synchronization,
-- and atomic fatigue ledger integration. This helper alone does not record travel.


create or replace function private.ppm_apply_travel_recovery_v1(p_rider uuid,p_day date,p_before integer,p_delta integer,p_rest boolean)
returns integer language plpgsql set search_path = pg_catalog as $$
declare
  t record;
  n integer;
begin
  if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return p_before; end if;
  -- Only finalized, reserved early departures qualify.
  select p.preparation_id,p.travel_days,coalesce(private.ppm_arrival_recovery_points_v1(f.flight_class,f.hotel_level),6) as daily_points into t
  from private.ppm_race_travel_plans_v1 p
  join public.race_preparation_riders s on s.race_preparation_id=p.preparation_id and s.rider_id=p_rider
  join public.race_preparations rp on rp.id=p.preparation_id
  join public.races r on r.id=rp.race_id
  left join lateral public.get_team_travel_fatigue_profile_v1(rp.club_id,coalesce(to_jsonb(r)->>'country_code',to_jsonb(r)->>'host_country_code')) f on true
  where p.departure_game_at::date=p_day
    and rp.status in ('submitted','locked','sent_to_engine')
    and r.status in ('scheduled','active')
  order by p.preparation_id limit 1;
  if found then
    insert into private.ppm_travel_fatigue_ledger_v1(preparation_id,rider_id,departure_date,travel_days,actual_fatigue,daily_recovery_points)
    values(t.preparation_id,p_rider,p_day,t.travel_days,greatest(0,least(10,p_delta)),t.daily_points)
    on conflict do nothing;
    return p_before;
  end if;
  if not coalesce(p_rest,false) or p_delta<>0 then return p_before; end if;
  select l.* into t from private.ppm_travel_fatigue_ledger_v1 l
  join private.ppm_race_travel_plans_v1 p on p.preparation_id=l.preparation_id
  join public.race_preparation_riders s on s.race_preparation_id=l.preparation_id and s.rider_id=p_rider
  join public.race_preparations rp on rp.id=p.preparation_id
  join public.races r on r.id=rp.race_id
  where l.rider_id=p_rider and p_day>l.departure_date and p_day<l.departure_date+l.travel_days
    and p_day<p.race_start_game_at::date and r.status in ('scheduled','active')
  order by l.departure_date desc limit 1;
  if not found then return p_before; end if;
  n:=least(greatest(0,p_before),private.ppm_fixed_arrival_recovery_v1(t.travel_days::integer,t.daily_recovery_points::integer,p_day-t.departure_date,p_before));
  insert into private.ppm_travel_recovery_ledger_v1(preparation_id,rider_id,recovery_date,actual_recovery)
  values(t.preparation_id,p_rider,p_day,n) on conflict do nothing;
  if found then return p_before-n; end if;
  return p_before;
end $$;
revoke all on function private.ppm_apply_travel_recovery_v1(uuid,date,integer,integer,boolean) from public,anon,authenticated;
do $$
declare d text; needle text := '    v_outcome := ''none'';'; replacement text;
begin
  select pg_get_functiondef('public.process_daily_fatigue()'::regprocedure) into d;
  if md5(d)<>'7bed556c59758ce1af2f1a90c4077e51' then raise exception 'daily fatigue definition changed'; end if;
  if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'unexpected integration anchor'; end if;
  replacement := '    v_new_fatigue := private.ppm_apply_travel_recovery_v1(r.id,v_processed_date,v_new_fatigue,least(v_travel_fatigue_delta, greatest(0,100-v_fatigue_before_travel)),v_rested and not coalesce(r.participated,false) and r.activity_source is distinct from ''race'' and v_travel_fatigue_delta=0);' || chr(10) || needle;
  d:=replace(d,needle,replacement);
  d:=replace(d,'  v_new_fatigue integer;','  v_new_fatigue integer;'||chr(10)||'  v_fatigue_before_travel integer;');
  d:=replace(d,'    if v_travel_fatigue_delta > 0 then','    v_fatigue_before_travel := v_new_fatigue;'||chr(10)||'    if v_travel_fatigue_delta > 0 then');
  execute d;
end $$;

-- Review only: reservation lifecycle, zero-load travel conflicts, concurrency and
-- actual departure confirmation must be validated before enabling the feature.

-- Disposable review only. Do not enable feature.

do $patch$
declare d text; needle text; replacement text;
begin
 d:=pg_get_functiondef('public.get_rider_travel_fatigue_impacts_for_date_v1(date)'::regprocedure);
 if md5(d) is distinct from 'bd54087a555ba8beb3c583d9dc279387' then raise exception 'Travel fatigue baseline changed'; end if;
 needle:='r.start_date = p_travel_date + 1';
 replacement:='(case when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then coalesce((select t.departure_game_at::date from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id),r.start_date::date-1) else r.start_date::date-1 end) = p_travel_date';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected travel date predicate'; end if;
 execute replace(d,needle,replacement);
end
$patch$;

-- Retains existing fatigue profile, daily recovery, aggregation and cap.
-- Before activation: verify missed departure, scheduler ordering, reschedules,
-- historical replay and exactly-once processing. Moving fatigue earlier alone
-- does not guarantee a benefit under linear recovery; balance separately.

-- Local review only. Requires all lifecycle patches.

create or replace function private.ppm_record_due_departures_v1(p_day date)
returns integer language plpgsql set search_path=pg_catalog as $$
declare t record; n integer:=0;
begin
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return 0; end if;
 for t in select preparation_id,departure_game_at from private.ppm_race_travel_plans_v1
 where actual_departure_game_at is null and departure_game_at::date=p_day
 order by preparation_id
 loop
 if private.ppm_record_departure_v1(t.preparation_id,t.departure_game_at) then n:=n+1; end if;
 end loop;
 return n;
end $$;
revoke all on function private.ppm_record_due_departures_v1(date) from public,anon,authenticated;
do $$
declare d text; needle text:='v_processed_date := (v_current_game_date - interval ''1 day'')::date;';
begin
 d:=pg_get_functiondef('public.process_daily_fatigue()'::regprocedure);
 if position('private.ppm_apply_travel_recovery_v1' in d)=0 then raise exception 'Missing fatigue integration'; end if;
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected daily date anchor'; end if;
 execute replace(d,needle,needle||chr(10)||'  perform private.ppm_record_due_departures_v1(v_processed_date);');
 d:=pg_get_functiondef('public.get_rider_travel_fatigue_impacts_for_date_v1(date)'::regprocedure);
 needle:='t.departure_game_at::date';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected travel date anchor'; end if;
 -- An early plan without recorded departure must not fall back to normal travel.
 needle:='coalesce((select t.departure_game_at::date from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id),r.start_date::date-1)';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected early travel fallback'; end if;
 execute replace(d,needle,'case when exists(select 1 from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id) then (select t.actual_departure_game_at::date from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id) else r.start_date::date-1 end');
 d:=pg_get_functiondef('private.ppm_apply_travel_recovery_v1(uuid,date,integer,integer,boolean)'::regprocedure);
 needle:='p.departure_game_at::date=p_day';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected fatigue ledger departure anchor'; end if;
 execute replace(d,needle,'p.actual_departure_game_at::date=p_day');
end $$;

-- Departure is recorded retrospectively by the daily processor, not in real time.
-- Missed departures, schedule changes, concurrent processing and actual
-- resource eligibility at departure still require functional verification.


-- 03-deadlines-and-lodging.sql
-- Travel deadline and lodging integration, current production fingerprint baseline.
-- Does not replace resource reservation rules. Local review only.

-- Review only. No public RPC or production activation.

create or replace function private.ppm_set_travel_option_v1(p_preparation_id uuid,p_days integer)
returns void language plpgsql set search_path=pg_catalog as $$
declare p public.race_preparations%rowtype; v_now timestamp; v_start timestamp; v_lock timestamp; v_new_lock timestamp;
begin
 if p_days is null or p_days not in (1,2,3) then raise exception 'Invalid travel option'; end if;
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then raise exception 'Early travel disabled'; end if;
 select * into strict p from public.race_preparations where id=p_preparation_id;
 perform pg_advisory_xact_lock(hashtextextended('regular-auto-lineup:' || p.club_id::text,0));
 perform 1 from public.race_team_entries where id=p.race_team_entry_id and status='accepted' for update;
 if not found then raise exception 'Accepted entry required'; end if;
 select * into strict p from public.race_preparations where id=p_preparation_id for update;
 if p.status is distinct from 'draft' or p.startlist_status is distinct from 'draft' or p.finance_transaction_id is not null then raise exception 'Preparation already finalised'; end if;
 if not private.registration_v2_enabled(p.race_id) then raise exception 'Registration V2 required'; end if;
 if not exists(select 1 from public.races where id=p.race_id and status='scheduled') then raise exception 'Race not scheduled'; end if;
 v_now:=public.get_current_game_timestamp() at time zone 'UTC';
 v_start:=private.registration_v2_stage1_at(p.race_id);
 v_lock:=public.get_exact_rider_submission_deadline_game_at_v1(p.race_id);
 if v_now is null or v_start is null or v_lock is null or v_lock>=v_start then raise exception 'Race clock unavailable'; end if;
 if v_now>=private.ppm_effective_composition_deadline_v1(p.id,v_lock) then raise exception 'Existing composition deadline passed'; end if;
 select composition_lock_game_at into v_new_lock from private.ppm_travel_schedule_v1(v_start,v_lock,p_days);
 if v_new_lock is null or v_now>=v_new_lock then raise exception 'Selected travel deadline passed'; end if;
 if exists(select 1 from private.ppm_race_travel_plans_v1 where preparation_id=p.id and actual_departure_game_at is not null) then raise exception 'Departure already recorded'; end if;
 if p_days=1 then delete from private.ppm_race_travel_plans_v1 where preparation_id=p.id;
 else insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values(p.id,p_days,v_start)
 on conflict(preparation_id) do update set travel_days=excluded.travel_days,race_start_game_at=excluded.race_start_game_at;
 end if;
 -- The existing reservation checker sees the proposed plan within this transaction.
 -- An exception rolls back the plan change together with any conflicting selection.
 if exists (
   select 1 from public.get_race_preparation_blocked_resources_v1(p.club_id,p.race_id,p.id) b
   where (b.resource_type='rider' and exists(select 1 from public.race_preparation_riders x where x.race_preparation_id=p.id and x.rider_id=b.resource_id))
      or (b.resource_type='staff' and exists(select 1 from public.race_preparation_staff x where x.race_preparation_id=p.id and x.staff_id=b.resource_id))
      or (b.resource_type='asset' and exists(select 1 from public.race_preparation_assets x where x.race_preparation_id=p.id and x.asset_id=b.resource_id))
 ) then raise exception 'Travel option conflicts with resources reserved for another race'; end if;
end $$;
revoke all on function private.ppm_set_travel_option_v1(uuid,integer) from public,anon,authenticated;

-- Internal routine only: requires authenticated ownership wrapper, supported
-- entry category checks, atomic reservation lifecycle and rescheduling protection.
-- Never expose directly to clients. No production execution authorized.


-- Disposable database review only. Requires all previous travel review files.
-- Do not apply to production or enable the feature: scheduler and reservations pending.

do $patch$
declare r record; d text; needle text; replacement text;
begin
 for r in select * from (values
 ('public.save_race_preparation_draft_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)','43c59ed48e0c0b12c352937e92d43ac7','v_exact_deadline'),
 ('public.submit_race_preparation_v1(uuid,uuid,text)','d2abba61b2b38814fe2b1bc0c1b7e80a','v_exact_deadline'),
 ('public.quote_race_preparation_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)','d75c57931c3074af8ae97a99729f0f52','v_v2_lock')
 ) as x(signature,expected_hash,variable_name)
 loop
  d:=pg_get_functiondef(to_regprocedure(r.signature));
  if d is null or md5(d) is distinct from r.expected_hash then
   raise exception 'Travel hook baseline mismatch: %',r.signature;
  end if;
  needle:=r.variable_name||' := public.get_exact_rider_submission_deadline_game_at_v1(p_race_id);';
  replacement:=r.variable_name||' := private.ppm_team_composition_deadline_v1(p_race_id,p_club_id,public.get_exact_rider_submission_deadline_game_at_v1(p_race_id));';
  if (length(d)-length(replace(d,needle,'')))/length(needle) <> 1 then
   raise exception 'Unexpected deadline assignment count: %',r.signature;
  end if;
  execute replace(d,needle,replacement);
 end loop;
end
$patch$;

-- Existing function ownership, signature and grants remain unchanged.
-- Requires regression testing of caller privileges, disabled path, and scheduler.


-- Disposable review only. Feature must remain disabled.

do $patch$
declare d text; needle text; replacement text;
begin
 d:=pg_get_functiondef('private.complete_regular_race_lineup_v1(uuid)'::regprocedure);
 if md5(d) is distinct from 'd69ee3d46af87b367b0b5a7872ddabc5' then raise exception 'Lineup baseline changed'; end if;
 needle:='>= rr.rider_submission_deadline_game_at';
 replacement:='>= private.ppm_team_composition_deadline_v1(e.race_id,e.club_id,rr.rider_submission_deadline_game_at)';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected lineup deadline count'; end if;
 execute replace(d,needle,replacement);
 d:=pg_get_functiondef('public.process_due_race_startlist_deadlines_v1()'::regprocedure);
 if md5(d) is distinct from 'b781b1e7a8a64a87dd5d292218a8a5d8' then raise exception 'Scheduler baseline changed'; end if;
 needle:='coalesce(rr.rider_submission_deadline_game_at,rr.rider_submission_deadline::date::timestamp)';
 replacement:='private.ppm_team_composition_deadline_v1(e.race_id,e.club_id,'||needle||')';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>3 then raise exception 'Unexpected reminder deadline count'; end if;
 d:=replace(d,needle,replacement);
 needle:='rer.rider_submission_deadline_game_at as rider_deadline_game_at';
 replacement:='private.ppm_team_composition_deadline_v1(rte.race_id,rte.club_id,rer.rider_submission_deadline_game_at) as rider_deadline_game_at';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected scheduler deadline count'; end if;
 execute replace(d,needle,replacement);
end
$patch$;

-- Existing automatic lineup eligibility and financial idempotency retained.
-- Before activation: enforce eligible early-plan writers, atomic reservations,
-- recheck deadline under entry lock, handle missed departure and postponement,
-- verify reminder deduplication and normal/early mixed-race fixtures.



create or replace function private.ppm_race_extra_lodging_days_v1(p_race uuid,p_club uuid)
returns integer language sql stable set search_path=pg_catalog as $$
 select case when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
 then coalesce((select t.travel_days-1 from private.ppm_race_travel_plans_v1 t join public.race_preparations p on p.id=t.preparation_id where p.race_id=p_race and p.club_id=p_club),0)
 else 0 end
$$;
revoke all on function private.ppm_race_extra_lodging_days_v1(uuid,uuid) from public,anon,authenticated;
do $patch$
declare d text; a text := '    v_race_days,'||chr(10)||'    v_rider_count,'||chr(10)||'    v_staff_count'||chr(10)||'  );';
begin
 select pg_get_functiondef('public.quote_race_preparation_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)'::regprocedure) into d;
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected race quote lodging anchor'; end if;
 d:=replace(d,a,replace(a,'v_race_days,','v_race_days + private.ppm_race_extra_lodging_days_v1(p_race_id,p_club_id),'));
 execute d;
end $patch$;

select 'EARLY TRAVEL LODGING QUOTE INSTALLED' as result;


-- 04-manager-calendar-api.sql
-- Local review only; fixed recovery API, no reservation changes.

create or replace function public.get_race_travel_option_v1(p_race_id uuid,p_club_id uuid)
returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $$
declare p_id uuid; p_status text; t record; v_start timestamp; v_lock timestamp; v_enabled boolean; v_fatigue integer; v_points integer;
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid()) then raise exception 'Not authorized' using errcode='42501'; end if;
 select enabled into v_enabled from private.ppm_travel_engine_config_v1 where singleton;
 select id,status into p_id,p_status from public.race_preparations where race_id=p_race_id and club_id=p_club_id;
 select * into t from private.ppm_race_travel_plans_v1 where preparation_id=p_id;
 v_start:=private.registration_v2_stage1_at(p_race_id);
 v_lock:=private.ppm_effective_composition_deadline_v1(p_id,public.get_exact_rider_submission_deadline_game_at_v1(p_race_id));
 if v_enabled then
 select f.net_travel_fatigue,private.ppm_arrival_recovery_points_v1(f.flight_class,f.hotel_level) into v_fatigue,v_points from public.races r cross join lateral public.get_team_travel_fatigue_profile_v1(p_club_id,coalesce(to_jsonb(r)->>'country_code',to_jsonb(r)->>'host_country_code')) f where r.id=p_race_id;
 select coalesce(max(l.daily_recovery_points),v_points) into v_points from private.ppm_travel_fatigue_ledger_v1 l where l.preparation_id=p_id;
 end if;
 return jsonb_build_object('estimated_travel_fatigue',v_fatigue,'potential_extra_recovery_two',v_points,'potential_extra_recovery_three',2*v_points,'enabled',coalesce(v_enabled,false),'preparation_id',p_id,'travel_days',coalesce(t.travel_days,1),'departure_game_at',coalesce(t.departure_game_at,v_start-interval '1 day'),'actual_departure_game_at',t.actual_departure_game_at,'composition_lock_game_at',v_lock,'editable',coalesce(v_enabled and p_status='draft' and t.actual_departure_game_at is null and exists(select 1 from public.race_preparations p where p.id=p_id and p.startlist_status='draft' and p.finance_transaction_id is null) and private.registration_v2_enabled(p_race_id) and public._get_current_game_clock_ts()<v_lock and exists(select 1 from public.race_team_entries where race_id=p_race_id and club_id=p_club_id and status='accepted'),false));
end $$;
create or replace function public.set_race_travel_option_v1(p_race_id uuid,p_club_id uuid,p_days integer)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare p_id uuid;
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid()) then raise exception 'Not authorized' using errcode='42501'; end if;
 if p_days is null or p_days not in (1,2,3) then raise exception 'Invalid travel option'; end if;
 select id into strict p_id from public.race_preparations where race_id=p_race_id and club_id=p_club_id;
 perform private.ppm_set_travel_option_v1(p_id,p_days);
 return public.get_race_travel_option_v1(p_race_id,p_club_id);
end $$;
revoke all on function public.get_race_travel_option_v1(uuid,uuid),public.set_race_travel_option_v1(uuid,uuid,integer) from public,anon,authenticated;
grant execute on function public.get_race_travel_option_v1(uuid,uuid),public.set_race_travel_option_v1(uuid,uuid,integer) to authenticated;

-- Owner-only first release; requires existing draft. Verify permissions, clock
-- equivalence, category eligibility and API behavior with fixtures before activation.


create or replace function public.get_club_travel_calendar_v1(p_club_id uuid,p_from date,p_to date)
returns table(race_id uuid,race_name text,travel_days smallint,departure_game_at timestamp,composition_lock_game_at timestamp,actual_departure_game_at timestamp)
language plpgsql stable security definer set search_path=pg_catalog as $$
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid()) then raise exception 'Not authorized' using errcode='42501'; end if;
 if p_from is null or p_to is null or p_to<p_from or p_to-p_from>62 then raise exception 'Invalid calendar period'; end if;
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return; end if;
 return query select r.id,r.name::text,t.travel_days,t.departure_game_at,private.ppm_effective_composition_deadline_v1(p.id,public.get_exact_rider_submission_deadline_game_at_v1(r.id)),t.actual_departure_game_at
 from private.ppm_race_travel_plans_v1 t join public.race_preparations p on p.id=t.preparation_id join public.races r on r.id=p.race_id
 where p.club_id=p_club_id and r.status in ('scheduled','active','completed')
 and t.composition_lock_game_at::date<=p_to and r.start_date::date>=p_from
 order by t.departure_game_at,r.id;
end $$;
revoke all on function public.get_club_travel_calendar_v1(uuid,date,date) from public,anon,authenticated;
grant execute on function public.get_club_travel_calendar_v1(uuid,date,date) to authenticated;


-- 05-reservation-window.sql
-- Local review only. Extend the existing reservation window, never create another reservation system.

create or replace function private.ppm_travel_reservation_start_v1(p_race uuid,p_club uuid,p_default date)
returns date language sql stable set search_path=pg_catalog as $$
 select case when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
 then least(p_default,coalesce((select t.composition_lock_game_at::date from private.ppm_race_travel_plans_v1 t join public.race_preparations p on p.id=t.preparation_id where p.race_id=p_race and p.club_id=p_club),p_default))
 else p_default end
$$;
revoke all on function private.ppm_travel_reservation_start_v1(uuid,uuid,date) from public,anon,authenticated;
do $patch$
declare d text; a text; b text;
begin
 d:=pg_get_functiondef('public.get_race_preparation_blocked_resources_v1(uuid,uuid,uuid)'::regprocedure);
 if md5(d) not in ('0584541f12d907021ee2b6daa79e5211','be7f0d7eac04b5b628dfff41392f3fd1') then raise exception 'Reservation baseline changed'; end if;
 for a,b in select * from (values
 ('r.start_date::date start_date','private.ppm_travel_reservation_start_v1(r.id,p_club_id,r.start_date::date) start_date'),
 ('and r.start_date::date<=tr.end_date','and private.ppm_travel_reservation_start_v1(r.id,p_club_id,r.start_date::date)<=tr.end_date')
 ) x(a,b) loop
 if (length(d)-length(replace(d,a,'')))/length(a) <> (case when a='r.start_date::date start_date' then 2 else 1 end) then raise exception 'Reservation anchor changed: %',a; end if;
 d:=replace(d,a,b);
 end loop;
 execute d;
end $patch$;

-- Selection-time conflict check and lock ordering must be integrated before activation.


-- 06-technical-delay.sql
-- Local review only. Preserve official race dates and normal travel.

create or replace function private.ppm_travel_reservation_end_v1(p_race uuid,p_club uuid,p_default date)
returns date language sql stable set search_path=pg_catalog as $$
 select case when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
 and public.get_current_game_date_date()>p_default
 and exists(select 1 from private.ppm_race_travel_plans_v1 t
 join public.race_preparations p on p.id=t.preparation_id
 join public.races r on r.id=p.race_id
 where p.race_id=p_race and p.club_id=p_club
 and t.actual_departure_game_at is not null
 and r.status in ('scheduled','active')
 and p.status in ('submitted','locked','sent_to_engine','auto_defaulted'))
 then public.get_current_game_date_date() else p_default end
$$;
revoke all on function private.ppm_travel_reservation_end_v1(uuid,uuid,date) from public,anon,authenticated;
do $patch$
declare d text; a text:='coalesce(r.end_date::date,r.start_date::date)'; b text:='private.ppm_travel_reservation_end_v1(r.id,p_club_id,coalesce(r.end_date::date,r.start_date::date))';
begin
 d:=pg_get_functiondef('public.get_race_preparation_blocked_resources_v1(uuid,uuid,uuid)'::regprocedure);
 if position('private.ppm_travel_reservation_start_v1' in d)=0 or position('private.ppm_travel_reservation_end_v1' in d)>0 then raise exception 'Unexpected reservation baseline'; end if;
 if (length(d)-length(replace(d,a,'')))/length(a)<>3 then raise exception 'Reservation end anchors changed'; end if;
 execute replace(d,a,b);
end $patch$;


-- 07-overdue-future-bookings.sql
-- Local review only: overdue departed resources cannot be booked for future races.

do $patch$
declare
 d text;
 a text:='and private.ppm_travel_reservation_end_v1(r.id,p_club_id,coalesce(r.end_date::date,r.start_date::date))>=tr.start_date';
 b text:='and (private.ppm_travel_reservation_end_v1(r.id,p_club_id,coalesce(r.end_date::date,r.start_date::date))>=tr.start_date or private.ppm_travel_reservation_end_v1(r.id,p_club_id,coalesce(r.end_date::date,r.start_date::date))>coalesce(r.end_date::date,r.start_date::date))';
begin
 d:=pg_get_functiondef('public.get_race_preparation_blocked_resources_v1(uuid,uuid,uuid)'::regprocedure);
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected delay overlap baseline'; end if;
 execute replace(d,a,b);
end $patch$;


-- 08-departure-readiness.sql
-- Local candidate: capture actual in-game readiness, never backdate it.

alter table private.ppm_race_travel_plans_v1 add column finalized_game_at timestamp;
create function private.ppm_capture_travel_readiness_v1()
returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 if new.status in ('submitted','locked','sent_to_engine','auto_defaulted')
 and old.status not in ('submitted','locked','sent_to_engine','auto_defaulted') then
 update private.ppm_race_travel_plans_v1
 set finalized_game_at=public.get_current_game_timestamp() at time zone 'UTC'
 where preparation_id=new.id and finalized_game_at is null
 and coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false);
 end if;
 return new;
end $$;
revoke all on function private.ppm_capture_travel_readiness_v1() from public,anon,authenticated;
create trigger ppm_capture_travel_readiness_v1 after update of status on public.race_preparations
for each row execute function private.ppm_capture_travel_readiness_v1();
do $patch$
declare d text; a text:='and t.actual_departure_game_at is null';
begin
 d:=pg_get_functiondef('private.ppm_record_departure_v1(uuid,timestamp)'::regprocedure);
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected departure baseline'; end if;
 execute replace(d,a,a||' and t.finalized_game_at <= p_at');
end $patch$;


-- 09-missed-departure-fallback.sql
-- Local candidate: missed early departure uses ordinary travel day.

do $patch$
declare d text;
 a text:='(select t.actual_departure_game_at::date from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id)';
 b text:='(select case when t.actual_departure_game_at is not null then t.actual_departure_game_at::date when t.finalized_game_at is not null and t.finalized_game_at::date<=r.start_date::date-1 then r.start_date::date-1 else null end from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id)';
begin
 d:=pg_get_functiondef('public.get_rider_travel_fatigue_impacts_for_date_v1(date)'::regprocedure);
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected travel fatigue date baseline'; end if;
 execute replace(d,a,b);
end $patch$;


-- 10-travel-lock-safety.sql
-- Local candidate: fail fast on concurrent race preparation changes.

do $patch$
declare d text;
 a text:='perform pg_advisory_xact_lock(hashtextextended(''regular-auto-lineup:'' || p.club_id::text,0));';
 b text:='if not pg_try_advisory_xact_lock(hashtextextended(''regular-auto-lineup:'' || p.club_id::text,0)) then raise exception using errcode=''55P03'',message=''Race preparation busy; please retry''; end if;';
begin
 d:=pg_get_functiondef('private.ppm_set_travel_option_v1(uuid,integer)'::regprocedure);
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected club lock baseline'; end if;
 d:=replace(d,a,b);
 a:='and status=''accepted'' for update;';
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected entry lock baseline'; end if;
 d:=replace(d,a,'and status=''accepted'' for update nowait;');
 a:='where id=p_preparation_id for update;';
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected preparation lock baseline'; end if;
 d:=replace(d,a,'where id=p_preparation_id for update nowait;');
 execute d;
end $patch$;


-- 11-pilot-isolation.sql
-- Pilot isolation; install after 01-10, only while disabled and no plans exist.

do $$ begin
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false or exists(select 1 from private.ppm_race_travel_plans_v1) then raise exception 'Pilot requires disabled empty travel engine'; end if;
end $$;
create table private.ppm_travel_pilot_clubs_v1(club_id uuid primary key references public.clubs(id) on delete restrict);
alter table private.ppm_travel_pilot_clubs_v1 enable row level security;
revoke all on private.ppm_travel_pilot_clubs_v1 from public,anon,authenticated;
create function private.ppm_travel_pilot_club_v1(p_club uuid) returns boolean language sql stable set search_path=pg_catalog as $$
 select coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) and exists(select 1 from private.ppm_travel_pilot_clubs_v1 where club_id=p_club)
$$;
create function private.ppm_travel_pilot_preparation_v1(p_preparation uuid) returns boolean language sql stable set search_path=pg_catalog as $$
 select coalesce((select private.ppm_travel_pilot_club_v1(club_id) from public.race_preparations where id=p_preparation),false)
$$;
revoke all on function private.ppm_travel_pilot_club_v1(uuid),private.ppm_travel_pilot_preparation_v1(uuid) from public,anon,authenticated;
do $patch$
declare x record; d text;
begin
 for x in select * from (values
('private.ppm_effective_composition_deadline_v1(uuid,timestamp)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_preparation_v1(p_preparation_id)',1),
('private.ppm_team_composition_deadline_v1(uuid,uuid,timestamp)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(p_club_id)',1),
('private.ppm_set_travel_option_v1(uuid,integer)','select * into strict p from public.race_preparations where id=p_preparation_id;','select * into strict p from public.race_preparations where id=p_preparation_id; if not private.ppm_travel_pilot_club_v1(p.club_id) then raise exception ''Early travel disabled for club'' using errcode=''42501''; end if;',1),
('public.get_race_travel_option_v1(uuid,uuid)','select enabled into v_enabled from private.ppm_travel_engine_config_v1 where singleton;','v_enabled:=private.ppm_travel_pilot_club_v1(p_club_id);',1),
('public.get_club_travel_calendar_v1(uuid,date,date)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(p_club_id)',1),
('private.ppm_race_extra_lodging_days_v1(uuid,uuid)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(p_club)',1),
('private.ppm_travel_reservation_start_v1(uuid,uuid,date)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(p_club)',1),
('private.ppm_travel_reservation_end_v1(uuid,uuid,date)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(p_club)',1),
('private.ppm_record_departure_v1(uuid,timestamp)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_preparation_v1(p_preparation)',1),
('public.get_rider_travel_fatigue_impacts_for_date_v1(date)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(rp.club_id)',1),
('private.ppm_capture_travel_readiness_v1()','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(new.club_id)',1),
('private.ppm_apply_travel_recovery_v1(uuid,date,integer,integer,boolean)','join public.races r on r.id=rp.race_id','join public.races r on r.id=rp.race_id and private.ppm_travel_pilot_club_v1(rp.club_id)',2)
 ) v(signature,needle,replacement,n)
 loop
 d:=pg_get_functiondef(to_regprocedure(x.signature));
 if d is null or (length(d)-length(replace(d,x.needle,'')))/length(x.needle)<>x.n then raise exception 'Pilot anchor mismatch: %',x.signature; end if;
 execute replace(d,x.needle,x.replacement);
 end loop;
end $patch$;

do $$ begin if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false or exists(select 1 from private.ppm_travel_pilot_clubs_v1) then raise exception 'Installation must remain disabled'; end if; end $$;
commit;
