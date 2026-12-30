#!/usr/bin/env bash
# Disposable native postgres only, no production URLs/credentials/network listener.
set -euo pipefail
cd "$(dirname "$0")"
BIN="${PG_BIN:-$(pg_config --bindir)}"
D=$(mktemp -d)
cleanup(){ "$BIN/pg_ctl" -D "$D/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$D"; }
trap cleanup EXIT
mkdir "$D/socket"
"$BIN/initdb" -D "$D/data" -A trust -U fixture --no-locale >/dev/null
start(){ "$BIN/pg_ctl" -D "$D/data" -l "$D/log" -o "-h '' -k $D/socket -p 55439" -w start >/dev/null; }
start
p(){ "$BIN/psql" -X -qAt -h "$D/socket" -p 55439 -U fixture -d postgres -v ON_ERROR_STOP=1 "$@"; }
q(){ p -c "$1"; }
check(){ [[ "$1" == "$2" ]] || { echo "FAIL expected $2 got $1"; exit 1; }; }
q 'select version()'
p -f ../priority-zero-scheduler/install.sql
p -f install.sql
q "select ppm_workload_review.enqueue('race',0,now());select ppm_workload_review.enqueue('training',1,now()+interval '1 minute');" >/dev/null
pids=()
for i in {1..40}; do q "select ppm_workload_review.claim() is not null" >"$D/claim-$i" & pids+=("$!"); done
for pid in "${pids[@]}"; do wait "$pid"; done
check "$(grep -hxc t "$D"/claim-* | awk '{s+=$1} END{print s}')" 1
token=$(q "select token from ppm_workload_review.gate")
epoch=$(q "select epoch from ppm_workload_review.gate")
args="'race',$epoch,'$token'"
q "select ppm_workload_review.race_pages_begin($args,'a0000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000002','fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f',1,4,'{\"calculationInput\":{\"stage\":{\"stageId\":\"a0000000-0000-4000-8000-000000000001\"}},\"terrainPilotRunId\":\"a0000000-0000-4000-8000-000000000002\",\"selectedEngineSourceCommit\":\"fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f\",\"replayTimeline\":{}}')" >/dev/null
frames="ARRAY['{\"checkpointIndex\":0,\"checkpointId\":\"cp0\",\"riderStates\":[]}','{\"checkpointIndex\":1,\"checkpointId\":\"cp1\",\"riderStates\":[]}']"
frames2="ARRAY['{\"checkpointIndex\":2,\"checkpointId\":\"cp2\",\"riderStates\":[]}','{\"checkpointIndex\":3,\"checkpointId\":\"cp3\",\"riderStates\":[]}']"
check "$(q "select ppm_workload_review.race_pages_ingest($args,0,$frames)")" 2
check "$(q "select ppm_workload_review.race_pages_ingest($args,2,$frames2)")" 4
# Two backends attempt the same page. One commit; stale cursor/lock rejection for others.
pids=()
for i in {1..12}; do (q "select ppm_workload_review.race_pages_commit($args,1,0,0,2,$frames,false)" >"$D/commit-$i" 2>"$D/error-$i" || true) & pids+=("$!"); done
for pid in "${pids[@]}"; do wait "$pid"; done
check "$(grep -l 'committed' "$D"/commit-* | wc -l | tr -d ' ')" 1
check "$(q "select cursor||':'||output_cursor from ppm_workload_review.race_page_run")" '2:2'
check "$(q "select count(*) from ppm_workload_review.race_frame where pass_no=1")" 2
echo 'PASS native 40 claimants, 12 competing page commits, exactly one page/cursor'
# Database abruptly restarted mid-pass; committed pages and lease persist.
"$BIN/pg_ctl" -D "$D/data" -m immediate -w stop >/dev/null
start
check "$(q "select cursor||':'||output_cursor from ppm_workload_review.race_page_run")" '2:2'
check "$(q "select ppm_workload_review.claim() is null")" t
q "select ppm_workload_review.race_pages_commit($args,1,2,2,4,$frames2,true)" >/dev/null
check "$(q "select pass_no||':'||cursor from ppm_workload_review.race_page_run")" '2:0'
check "$(q "select pending_buffer from ppm_workload_review.gate")" 60
check "$(q "select ppm_workload_review.claim() is null")" t
check "$(q "select next_at>=clock_timestamp()+interval '58 seconds' from ppm_workload_review.gate")" t
if q "select ppm_workload_review.race_pages_read($args,false,0)" >/dev/null 2>&1; then echo 'FAIL stale lease'; exit 1; fi
echo 'PASS native crash recovery, stale fence, mandatory committed cooldown'
p -f rollback.sql
p -f ../priority-zero-scheduler/rollback.sql
echo 'PASS native disposable rollback'
