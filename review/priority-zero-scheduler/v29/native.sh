#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
cleanup(){ "$PG_BIN/pg_ctl" -D "$tmp/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$tmp"; }
trap cleanup EXIT
"$PG_BIN/initdb" -D "$tmp/data" -A trust --no-locale >/dev/null
"$PG_BIN/pg_ctl" -D "$tmp/data" -o "-h '' -k $tmp -p 55439" -l "$tmp/log" start >/dev/null
export PGHOST="$tmp" PGPORT=55439 PGDATABASE=postgres
"$PG_BIN/psql" -XAtc "select version()"
"$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -f "$(dirname "$0")/replay-native.sql"
