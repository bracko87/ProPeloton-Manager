-- Travel-only runtime candidate; no reservation objects or activation.
begin;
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

commit;
