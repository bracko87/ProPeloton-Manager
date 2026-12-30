#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
BIN="${PG_BIN:-$(pg_config --bindir)}"
D=$(mktemp -d)
trap '"$BIN/pg_ctl" -D "$D/data" -m immediate stop >/dev/null 2>&1 || true;rm -rf "$D"' EXIT
mkdir "$D/socket"
"$BIN/initdb" -D "$D/data" -A trust -U fixture --no-locale >/dev/null
start(){ "$BIN/pg_ctl" -D "$D/data" -l "$D/log" -o "-h '' -k $D/socket -p 55439" -w start >/dev/null; }
start
p(){ "$BIN/psql" -X -qAt -h "$D/socket" -p 55439 -U fixture -d postgres -v ON_ERROR_STOP=1 "$@"; }
q(){ p -c "$1"; }
check(){ [[ "$1" == "$2" ]] || { echo "expected $2, got $1";exit 1; }; }
q 'select version()'
p -f install.sql
p -f fixture.sql
p -f test.sql
# First committed event survives abrupt restart.
q 'select public.fixture_tick()' >/dev/null
"$BIN/pg_ctl" -D "$D/data" -m immediate -w stop >/dev/null
start
check "$(q 'select count(*) from ppm_clock_review.advance_event')" 1
# Hold worker receipt transaction, unrelated clock still advances in 500ms.
p <<SQL >"$D/hold" &
BEGIN;
SELECT public.fixture_drain();
\\! touch "$D/ready"
SELECT pg_sleep(3);
COMMIT;
SQL
pid=$!
for i in {1..100}; do test -f "$D/ready" && break;sleep .03;done
test -f "$D/ready"
check "$(q "set statement_timeout='500ms';select public.fixture_tick();")" t
wait "$pid"
check "$(q 'select count(*) from ppm_clock_review.advance_event')" 2
check "$(q 'select count(*) from public.fixture_receipt')" 1
echo 'PASS native restart, independently committed clock during held receipt transaction'
