#!/usr/bin/env bash
# Native, disposable PostgreSQL >= 14, no production DSN, no network listener.
set -euo pipefail
cd "$(dirname "$0")"
BIN="${PG_BIN:-$(pg_config --bindir)}"
for cmd in postgres initdb pg_ctl psql; do test -x "$BIN/$cmd"; done
D=$(mktemp -d)
cleanup(){ "$BIN/pg_ctl" -D "$D/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$D"; }
trap cleanup EXIT
mkdir "$D/socket"
"$BIN/initdb" -D "$D/data" -A trust -U fixture --no-locale >/dev/null
start(){ "$BIN/pg_ctl" -D "$D/data" -l "$D/log" -o "-h '' -k $D/socket -p 55439" -w start >/dev/null; }
start
p(){ "$BIN/psql" -X -qAt -h "$D/socket" -p 55439 -U fixture -d postgres -v ON_ERROR_STOP=1 "$@"; }
q(){ p -c "$1"; }
check(){ if [[ "$1" != "$2" ]]; then echo "FAIL: expected $2, got $1" >&2; exit 1; fi; }
q 'select version()'
p -f install.sql
p -f test.sql
p -f adapter-fixture.sql
q "select ppm_workload_review.enqueue('race',0,now());select ppm_workload_review.enqueue('training',1,now()+interval '1 minute');" >/dev/null
q 'create table public.fixture_player_clock(tick int); insert into public.fixture_player_clock values(0);' >/dev/null
# Independent backend holds gate, second backend cannot block or sneak through.
p <<SQL >"$D/holder" &
BEGIN;
SELECT id FROM ppm_workload_review.gate FOR UPDATE;
\\! touch "$D/locked"
SELECT pg_sleep(3);
ROLLBACK;
SQL
holder=$!
for i in {1..100}; do test -f "$D/locked" && break; sleep .03; done
test -f "$D/locked"
check "$(q "set statement_timeout='500ms'; select ppm_workload_review.claim() is null;")" t
check "$(q "set statement_timeout='500ms'; do \$\$ begin for i in 1..100 loop update public.fixture_player_clock set tick=tick+1; end loop; end \$\$; select tick from public.fixture_player_clock;")" 100
wait "$holder"
echo 'PASS synthetic unrelated clock/player queries during gate lock'
echo 'PASS competing gate lock returns within 500ms'
# Independent connections contend for one persisted lease.
pids=()
for i in {1..40}; do
  q 'set role ppm_review_worker; select ppm_workload_review.claim() is not null;' >"$D/claim-$i" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid"; done
check "$(grep -hxc t "$D"/claim-* | awk '{s+=$1} END{print s}')" 1
check "$(q "select count(*) from ppm_workload_review.jobs where status='running'")" 1
echo 'PASS 40 concurrent native sessions, exactly one owner'
# Fence and checkpoint commit, restart with active lease, then actual elapsed buffer.
token=$(q "select token from ppm_workload_review.gate")
epoch=$(q "select epoch from ppm_workload_review.gate")
"$BIN/pg_ctl" -D "$D/data" -m immediate -w stop >/dev/null
start
check "$(q "select owner||':'||epoch||':'||token from ppm_workload_review.gate")" "race:$epoch:$token"
check "$(q "select ppm_workload_review.claim() is null")" t
check "$(q "select ppm_workload_review.heartbeat('race',$epoch,'$token')")" t
echo 'PASS abrupt native server restart preserved active lease'
p <<SQL
BEGIN;
SELECT ppm_workload_review.finish('race',$epoch,'$token','yield',12,decode('deadbeef','hex'));
SELECT pg_sleep(2);
SELECT ppm_workload_review.claim();
COMMIT;
SQL
check "$(q 'select pending_buffer from ppm_workload_review.gate')" 60
check "$(q 'select ppm_workload_review.claim() is null')" t
check "$(q "select next_at>=clock_timestamp()+interval '58 seconds' from ppm_workload_review.gate")" t
check "$(q 'select ppm_workload_review.claim() is null')" t
sleep 61
check "$(q "select ppm_workload_review.claim()->>'id'")" race
check "$(q "select checkpoint||':'||encode(payload,'hex') from ppm_workload_review.jobs where id='race'")" "12:deadbeef"
check "$(q "select ppm_workload_review.heartbeat('race',$epoch,'$token')")" f
echo 'PASS committed 60-second buffer, resumed checkpoint and stale fence'
# Expiry simulated, no automatic takeover; local test has no external workers.
q "update ppm_workload_review.gate set expires=clock_timestamp()-interval '1 second'" >/dev/null
check "$(q 'select ppm_workload_review.claim() is null')" t
check "$(q "select ppm_workload_review.recover_expired((select epoch from ppm_workload_review.gate),'disposable SQL-only worker terminated')")" t
check "$(q 'select ppm_workload_review.claim() is null')" t
check "$(q "select next_at>=clock_timestamp()+interval '118 seconds' from ppm_workload_review.gate")" t
check "$(q 'select ppm_workload_review.claim() is null')" t
sleep 121
check "$(q 'select ppm_workload_review.claim() is not null')" t
echo 'PASS expiry fails closed, supervised recovery and actual 120-second failure buffer'
p -f rollback.sql
check "$(q "select to_regnamespace('ppm_workload_review') is null")" t
echo 'PASS native rollback'
