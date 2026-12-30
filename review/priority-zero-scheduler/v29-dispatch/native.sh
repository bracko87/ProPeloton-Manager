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
test "$(ps -c "select dispatch(2,'2000-02-23','2000-02-10','2000-02-17 01:02')")" = daily
ps -c "update gate set completed_at=clock_timestamp()-interval '121 seconds'" >/dev/null
if ps -c "select dispatch(2,'2000-02-23','2000-02-10','2000-02-17 01:02',false,true)" >"$tmp/failure" 2>&1;then exit 1;fi
grep -q 'injected processing failure' "$tmp/failure"
test "$(ps -c "select dispatch(2,'2000-02-23','2000-02-10','2000-02-17 01:02')")" = daily
echo 'PASS failed checking transaction does not refresh marker, retry runs'
"$PG_BIN/pg_ctl" -D "$tmp/data" -m immediate stop >/dev/null
start
test "$(ps -c "select dispatch(2,'2000-02-23','2000-02-10','2000-02-17 01:03')")" = daily
echo 'PASS native restart bypasses persisted pre-restart marker'
# Hold the heavy-work lock plus gate row in a genuinely separate transaction.
ps <<SQL >/dev/null &
BEGIN;
SELECT pg_advisory_xact_lock(hashtextextended('weekly_rider_development',0));
SELECT * FROM gate FOR UPDATE;
\! touch $tmp/ready
SELECT pg_sleep(4);
COMMIT;
SQL
for n in $(seq 1 100); do [ -f "$tmp/ready" ] && break;sleep 0.02;done
test -f "$tmp/ready"
for n in $(seq 1 40); do ps -c "set statement_timeout='800ms'; select dispatch(2,'2000-02-23','2000-02-10','2000-02-17 01:04')" > "$tmp/cache.$n" & done
# Next-day work bypasses cooldown but returns busy, rather than waiting on gate row.
ps -c "set statement_timeout='800ms';select dispatch(2,'2000-02-23','2000-02-10','2000-02-18 00:00')" >"$tmp/busy"
wait
test "$(grep -Eh '^cached$' "$tmp"/cache.* | wc -l)" = 40
grep -q '^busy$' "$tmp/busy"
test "$(ps -c "select dispatch(2,'2000-02-23','2000-02-10','2000-02-18 00:00')")" = daily
echo 'PASS 40 cached clock-dispatch requests and one fresh-day busy request do not wait behind held workload/gate row; retry succeeds'
