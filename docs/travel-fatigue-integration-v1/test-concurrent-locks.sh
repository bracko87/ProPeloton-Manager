#!/bin/sh
set -eu
# Run only in the dedicated disposable concurrency container.
[ "$(hostname)" = 'travel-concurrency-only' ] || exit 1
db=postgres
psql -X -U postgres -d "$db" -v ON_ERROR_STOP=1 -f /tmp/test-lock-fixture.sql >/dev/null
for kind in club entry preparation; do
 case "$kind" in
 club) lock="select pg_advisory_xact_lock(hashtextextended('regular-auto-lineup:10000000-0000-0000-0000-000000000001',0));";;
 entry) lock="select id from public.race_team_entries where race_id='30000000-0000-0000-0000-000000000001' for update;";;
 preparation) lock="select id from public.race_preparations where id='40000000-0000-0000-0000-000000000001' for update;";;
 esac
 marker="/tmp/travel-lock-$$-$kind"
 (printf '%s\n' "begin;" "$lock" "\\! touch $marker" "select pg_sleep(8);" "rollback;" | psql -X -U postgres -d "$db" -v ON_ERROR_STOP=1 >/dev/null) &
 holder=$!
 i=0
 while [ ! -f "$marker" ]; do
  i=$((i+1)); [ "$i" -lt 100 ] || exit 1; sleep 0.1
 done
 rm "$marker"
 psql -X -U postgres -d "$db" -v ON_ERROR_STOP=1 <<'SQL'
set statement_timeout='2s';
do $test$
begin
 begin
 perform private.ppm_set_travel_option_v1('40000000-0000-0000-0000-000000000001',3);
 raise exception 'Unexpected successful concurrent change';
 exception when lock_not_available then null;
 end;
 if exists(select 1 from private.ppm_race_travel_plans_v1) then raise exception 'Rejected change persisted'; end if;
end $test$;
SQL
 wait "$holder"
 echo "$kind contention PASSED"
done
psql -X -U postgres -d "$db" -v ON_ERROR_STOP=1 <<'SQL'
do $test$
begin
 perform private.ppm_set_travel_option_v1('40000000-0000-0000-0000-000000000001',3);
 if not exists(select 1 from private.ppm_race_travel_plans_v1 where travel_days=3) then raise exception 'Retry failed'; end if;
end $test$;
SQL
echo 'CONCURRENT TRAVEL LOCK SAFETY PASSED'
