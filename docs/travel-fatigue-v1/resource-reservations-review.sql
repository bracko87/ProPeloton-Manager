-- Review candidate only; run after foundation-review.sql in isolated test DB.
-- Requires btree_gist in the test database. No live triggers or consumers installed.
begin;
create extension if not exists btree_gist;
create table private.ppm_travel_resource_reservations_v1 (
  preparation_id uuid not null references private.ppm_race_travel_plans_v1(preparation_id) on delete restrict,
  resource_type text not null check(resource_type in ('rider','staff','asset')),
  resource_id uuid not null,
  reserved_during tsrange not null check(not isempty(reserved_during) and not lower_inf(reserved_during) and not upper_inf(reserved_during) and lower_inc(reserved_during) and not upper_inc(reserved_during)),
  primary key(preparation_id,resource_type,resource_id),
  exclude using gist(resource_type with =,resource_id with =,reserved_during with &&)
);
alter table private.ppm_travel_resource_reservations_v1 enable row level security;
revoke all on private.ppm_travel_resource_reservations_v1 from public, anon, authenticated;
commit;
-- Integration contract:
-- Use [effective composition lock, actual race completion) with conservative
-- scheduled end until completion is confirmed; extend on delays.
-- Normal plans and national duties must also be checked transactionally.
-- The exclusion constraint protects rows in this table only. It does NOT
-- protect existing assignment paths until all writers share the same guard.
-- Lock acquisition, cancellation, rescheduling and release must be atomic.
-- Do not enable the feature before these integrations are verified.
