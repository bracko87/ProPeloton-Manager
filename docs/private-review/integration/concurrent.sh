#!/usr/bin/env bash
# Run only in the throwaway CI service after test.sql rolled back.
set -euo pipefail
cd "$(dirname "$0")"
export PGHOST=127.0.0.1 PGUSER=postgres PGDATABASE=postgres
db=(psql -X -qAt -v ON_ERROR_STOP=1)
# Reuse the synthetic schema and commit only inside the disposable service.
sed '/^\\ir claim.sql/,$d' test.sql | "${db[@]}" -f - -c 'commit'
"${db[@]}" -f install-disabled.sql
"${db[@]}" <<'SQL'
do $$
begin
  begin
    insert into private.mountain_approval_v1 values(gen_random_uuid(),now(),now());
    raise exception 'Unexpected approval';
  exception when check_violation then null;
  end;
end;
$$;
grant select on public.race_stage_simulation_runs to service_role;
set role service_role;
select 1 / (count(*)=1)::int from public.race_stage_simulation_runs r
where public.mountain_run_route_v1(r.stage_id,r.id)->>'lane'='existing_routing';
SQL
"${db[@]}" -f rollback-disabled.sql
[[ $("${db[@]}" -c "select count(*) from race_stage_simulation_runs") == 1 ]]
echo 'PASS disabled installation and pre-activation rollback'
"${db[@]}" -f install-disabled.sql
# Only this isolated fixture removes the approval block.
"${db[@]}" -c 'alter table private.mountain_approval_v1 drop constraint rollout_disabled'
id=00000000-0000-4000-8000-000000000001
"${db[@]}" -c "insert into race_stages(id,race_id) values('$id','$id');
insert into private.mountain_approval_v1 values('$id','2000-01-25','2000-01-26 12:15')"
insert="insert into race_stage_simulation_runs(stage_id,race_id) values('$id','$id');"
wait_for() {
  for i in {1..100}; do
    if [[ $("${db[@]}" -c "$1") == t ]]; then return; fi
    sleep .05
  done
  echo 'Concurrent session barrier timed out' >&2
  exit 1
}
tmp=$(mktemp -d)
mkfifo "$tmp/in"
PGAPPNAME=first "${db[@]}" < "$tmp/in" &
first=$!
exec 3>"$tmp/in"
echo "begin; $insert" >&3
wait_for "select exists(select from pg_stat_activity where application_name='first' and state='idle in transaction' and query like 'insert%')"
# A competing insert starts while the original pin is still uncommitted.
PGAPPNAME=second "${db[@]}" -c "$insert" 3>&- &
second=$!
wait_for "select exists(select from pg_stat_activity where application_name='second' and wait_event='transactionid')"
echo "delete from private.mountain_approval_v1 where stage_id='$id'; commit;" >&3
exec 3>&-
wait "$first"
wait "$second"
[[ $("${db[@]}" -c "select count(*) from race_stage_simulation_runs r where stage_id='$id'
and mountain_run_route_v1(stage_id,id)->>'lane'='mountain_rebalance_v1'") == 2 ]]
echo 'PASS competing run inserts reuse the first decision after approval removal'

# Reproduce the live lock sequence and duplicate-run check separately.
"${db[@]}" -f claim-order.sql
id=00000000-0000-4000-8000-000000000002
"${db[@]}" -c "insert into race_stages(id,race_id) values('$id','$id');
insert into private.mountain_approval_v1 values('$id','2000-01-25','2000-01-26 12:15')"
PGAPPNAME=holder "${db[@]}" < "$tmp/in" > "$tmp/holder" &
first=$!
exec 3>"$tmp/in"
echo "begin; select private.fixture_claim('$id');" >&3
wait_for "select exists(select from pg_stat_activity where application_name='holder' and state='idle in transaction' and query like 'select private.fixture_claim%')"
PGAPPNAME=contender "${db[@]}" -c "select private.fixture_claim('$id')" 3>&- > "$tmp/contender" &
second=$!
wait_for "select exists(select from pg_stat_activity where application_name='contender' and wait_event='advisory')"
echo 'commit;' >&3
exec 3>&-
wait "$first"
wait "$second"
grep -qx claimed "$tmp/holder"
grep -qx already_claimed "$tmp/contender"
[[ $("${db[@]}" -c "select count(*) from race_stage_simulation_runs where stage_id='$id'") == 1 ]]
[[ $("${db[@]}" -c "select count(*) from private.mountain_run_v1 where stage_id='$id'") == 1 ]]
echo 'PASS one claim and one run binding under competing claims'

"${db[@]}" -f pass1-test.sql
