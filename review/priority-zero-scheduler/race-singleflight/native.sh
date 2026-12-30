#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
cleanup(){ "$PG_BIN/pg_ctl" -D "$tmp/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$tmp"; }
trap cleanup EXIT
"$PG_BIN/initdb" -D "$tmp/data" -A trust --no-locale >/dev/null
start(){ "$PG_BIN/pg_ctl" -D "$tmp/data" -o "-h '' -k $tmp -p 55439" -l "$tmp/log" start >/dev/null; }
start
export PGHOST="$tmp" PGPORT=55439 PGDATABASE=postgres
ps(){ "$PG_BIN/psql" -XAt -v ON_ERROR_STOP=1 "$@"; }
ps -c 'select version()'
ps -f "$(dirname "$0")/fixture.sql"
for n in $(seq 1 40); do ps -c 'select watchdog()' > "$tmp/out.$n" & done
wait
test "$(grep -hxc scanned "$tmp"/out.* | awk '{n+=$1} END{print n}')" = 1
test "$(ps -c 'select count(*) from actual_checks')" = 1
test "$(grep -Eh '^(scanned|already_running|coalesced)$' "$tmp"/out.* | wc -l)" = 40
test "$(ps -c 'select watchdog()')" = coalesced
echo 'PASS 40 competing native PostgreSQL sessions; one scan, all others nonblocking or coalesced'
ps -c "update gate set completed_at=clock_timestamp()-interval '61 seconds'" >/dev/null
if ps -c 'select watchdog(true)' >"$tmp/failure" 2>&1; then echo 'Expected failure absent';exit 1;fi
grep -q 'injected scan failure' "$tmp/failure"
test "$(ps -c 'select count(*) from actual_checks')" = 1
test "$(ps -c 'select watchdog()')" = scanned
test "$(ps -c 'select count(*) from actual_checks')" = 2
echo 'PASS failed transaction cannot persist success; retry runs'
"$PG_BIN/pg_ctl" -D "$tmp/data" -m immediate stop >/dev/null
start
test "$(ps -c 'select watchdog()')" = scanned
test "$(ps -c 'select count(*) from actual_checks')" = 3
echo 'PASS abrupt server restart bypasses persisted pre-restart success marker'
ps -c "update gate set completed_at=clock_timestamp()-interval '61 seconds'" >/dev/null
test "$(ps -c 'select watchdog(false,true)')" = scanned
test "$(ps -c 'select completed_at is null from gate')" = t
test "$(ps -c 'select watchdog()')" = scanned
test "$(ps -c 'select count(*) from actual_checks')" = 5
echo 'PASS cap-saturated scan cannot suppress next scan'

# Exact production claim-lane key; owner holds a committed-observable native lock while 40 callers return busy.
ps -c "create function try_claim() returns text language plpgsql as \$\$ begin if not pg_try_advisory_xact_lock(hashtextextended('universal_race_single_active_calculation_v2',0)) then return 'worker_busy';end if;return 'claimed';end \$\$" >/dev/null
# A sentinel file is written only after the lock acquisition succeeds.
ps <<SQL >/dev/null &
BEGIN;
SELECT pg_advisory_xact_lock(hashtextextended('universal_race_single_active_calculation_v2',0));
\! touch $tmp/claim-ready
SELECT pg_sleep(4);
COMMIT;
SQL
owner=$!
for n in $(seq 1 100); do [ -f "$tmp/claim-ready" ] && break;sleep 0.02;done
test -f "$tmp/claim-ready"
for n in $(seq 1 40); do ps -c "set statement_timeout='800ms';select try_claim()" > "$tmp/claim.$n" & done
wait
test "$(grep -Eh '^worker_busy$' "$tmp"/claim.* | wc -l)" = 40
test "$(ps -c 'select try_claim()')" = claimed
echo 'PASS exact claim-lane key: 40 concurrent contenders return worker_busy within statement timeout; next claim after release succeeds'
