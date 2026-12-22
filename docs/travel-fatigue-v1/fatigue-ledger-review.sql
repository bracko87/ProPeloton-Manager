-- Disposable review only. No runtime writers or activation.
begin;
create table private.ppm_travel_fatigue_ledger_v1 (
 preparation_id uuid not null references private.ppm_race_travel_plans_v1(preparation_id) on delete restrict,
 rider_id uuid not null references public.riders(id) on delete restrict,
 departure_date date not null,
 travel_days smallint not null check(travel_days in (2,3)),
 actual_fatigue smallint not null check(actual_fatigue between 0 and 10),
 primary key(preparation_id,rider_id),
 unique(rider_id,departure_date)
);
create table private.ppm_travel_recovery_ledger_v1 (
 preparation_id uuid not null,
 rider_id uuid not null,
 recovery_date date not null,
 actual_recovery smallint not null check(actual_recovery between 0 and 2),
 primary key(preparation_id,rider_id,recovery_date),
 unique(rider_id,recovery_date),
 foreign key(preparation_id,rider_id) references private.ppm_travel_fatigue_ledger_v1(preparation_id,rider_id) on delete restrict
);
alter table private.ppm_travel_fatigue_ledger_v1 enable row level security;
alter table private.ppm_travel_recovery_ledger_v1 enable row level security;
revoke all on private.ppm_travel_fatigue_ledger_v1,private.ppm_travel_recovery_ledger_v1 from public,anon,authenticated;
commit;
-- Runtime contract: write actual post-clamp fatigue increment in the same
-- transaction as the rider update; use immutable departure snapshot.
-- Recovery writer must verify arrival, reservation, no race/travel activity,
-- eligible day, remaining half-load budget and actual post-floor reduction.
-- Duplicate ledger keys must not cause duplicate rider updates.
-- No historical backfill; do not activate until integration tests pass.
