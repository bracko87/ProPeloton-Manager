#!/usr/bin/env bash
# Runs only on the GitHub-hosted disposable runner. No live credentials are used.
set -euo pipefail
name=ppm-registration-rehearsal
image="${REGISTRATION_PG_IMAGE:?pin the compatible Supabase PostgreSQL image}"
if [[ "${GITHUB_ACTIONS:-}" != true || "${RUNNER_OS:-}" != Linux ]]; then
  echo 'This rehearsal uses hosted Linux only. Do not run on the Windows workstation.' >&2
  exit 1
fi
if [[ "${1:-}" != preflight ]]; then
  echo 'Only the credential-free environment preflight is currently enabled.' >&2
  exit 1
fi
docker pull "$image"
docker run -d --name "$name" --network none \
  -e POSTGRES_PASSWORD=fixture-only-local -e PGPASSWORD=fixture-only-local \
  -e POSTGRES_DB=postgres -e POSTGRES_HOST=/var/run/postgresql \
  -e POSTGRES_PORT=5432 -e PGPORT=5432 \
  "$image" >/dev/null
for attempt in $(seq 1 60); do
  if docker exec "$name" pg_isready -U postgres -d postgres >/dev/null 2>&1; then
    break
  fi
  if [[ "$attempt" == 60 ]]; then
    echo 'Supabase PostgreSQL container did not become ready.' >&2
    docker logs --tail 60 "$name"
    exit 1
  fi
  sleep 2
done
# Use a fresh container only, without host port or external network access.
docker exec -i "$name" psql -X -U postgres -d postgres -v ON_ERROR_STOP=1 <<'SQL'
SELECT version(), current_database();
DO $check$
DECLARE extension_name text;
BEGIN
  IF current_setting('server_version_num')::integer / 10000 <> 17 THEN
    RAISE EXCEPTION 'Expected PostgreSQL 17';
  END IF;
  FOREACH extension_name IN ARRAY ARRAY['pg_cron','pg_net','pg_stat_statements','pgcrypto','supabase_vault','uuid-ossp'] LOOP
    IF NOT EXISTS(SELECT 1 FROM pg_available_extensions WHERE name=extension_name) THEN
      RAISE EXCEPTION 'Missing required extension %',extension_name;
    END IF;
    RAISE NOTICE 'PASS: extension available: %',extension_name;
  END LOOP;
END $check$;
SELECT name,default_version,installed_version FROM pg_available_extensions
WHERE name IN ('pg_cron','pg_net','pg_stat_statements','pgcrypto','supabase_vault','uuid-ossp')
ORDER BY name;
SQL
docker exec "$name" pg_dump --version
docker exec "$name" pg_restore --version
test "$(docker inspect -f '{{.HostConfig.NetworkMode}}' "$name")" = none
echo 'PASS: no container network access or published database port.'

# Exercise the exact restore bootstrap WITHOUT the protected schema archive.
# cron custom parameters do not exist until the library is preloaded. Write
# startup settings into the disposable container's auto.conf, not ALTER SYSTEM.
# Keep the existing preload list intact and never enable scheduled jobs.
data_dir="$(docker exec "$name" psql -X -U postgres -d postgres -Atc 'SHOW data_directory')"
preload="$(docker exec "$name" psql -X -U postgres -d postgres -Atc 'SHOW shared_preload_libraries')"
if [[ ! "$data_dir" =~ ^/[a-zA-Z0-9_./-]+$ || ! "$preload" =~ ^[a-zA-Z0-9_,.[:space:]-]*$ ]]; then
  echo 'Unexpected disposable server configuration.' >&2
  exit 1
fi
# If not already present, preserve existing libraries and add pg_cron.
if [[ ",${preload// /}," != *,pg_cron,* ]]; then
  preload="${preload:+$preload,}pg_cron"
fi
docker exec --user 0 "$name" sh -c '
  printf "\n# Disposable registration rehearsal only\nshared_preload_libraries = '\''%s'\''\ncron.database_name = '\''registration_v2_rehearsal'\''\ncron.launch_active_jobs = off\n" "$2" >> "$1/postgresql.auto.conf"
' sh "$data_dir" "$preload"
docker exec "$name" createdb -U postgres -T template0 registration_v2_rehearsal
docker restart "$name" >/dev/null
for attempt in $(seq 1 60); do
  if docker exec "$name" pg_isready -U postgres -d registration_v2_rehearsal >/dev/null 2>&1; then break; fi
  if [[ "$attempt" == 60 ]]; then echo 'Disposable database restart failed.' >&2; docker logs --tail 40 "$name"; exit 1; fi
  sleep 2
done
docker exec -i "$name" psql -X -U postgres -d registration_v2_rehearsal -v ON_ERROR_STOP=1 <<'SQL'
DO $cron$
BEGIN
 IF current_setting('cron.database_name',true) IS DISTINCT FROM 'registration_v2_rehearsal'
    OR current_setting('cron.launch_active_jobs',true) IS DISTINCT FROM 'off' THEN
   RAISE EXCEPTION 'Disposable scheduler configuration not applied';
 END IF;
 RAISE NOTICE 'PASS: pg_cron preloaded, target database configured, active job launching disabled';
END $cron$;
SELECT current_user, rolsuper FROM pg_roles WHERE rolname=current_user;
SELECT current_database(), current_setting('cron.database_name'), current_setting('cron.launch_active_jobs');
SQL
echo 'PASS: disposable restore database bootstrapped without archive or production connection.'

# Restore administrative ownership using the built-in superuser of this isolated
# image only. Candidate installation later still runs as production's postgres.
# Never use this role to connect to the production database.
docker exec "$name" psql -X -U supabase_admin -d registration_v2_rehearsal -v ON_ERROR_STOP=1 -Atc "select rolsuper from pg_roles where rolname=current_user;" | grep -qx t
echo 'PASS: isolated restore administrator has superuser permissions.'
# All 19 non-pg_* production role names, verified through a read-only pg_roles
# inventory on 2026-12-15. pg_dump schema archives do not include global roles.
# Create missing roles ONLY in the isolated container. No passwords, login,
# elevated attributes or global memberships are copied. The archive restores
# the actual object ACLs. Existing managed role attributes remain unchanged.
docker exec -i "$name" psql -X -U supabase_admin -d registration_v2_rehearsal -v ON_ERROR_STOP=1 <<'SQL'
DO $roles$
DECLARE role_name text;
BEGIN
 FOREACH role_name IN ARRAY ARRAY[
  'anon','authenticated','authenticator','dashboard_user','pgbouncer','postgres','service_role','supabase_admin','supabase_auth_admin','supabase_etl_admin','supabase_functions_admin','supabase_privileged_role','supabase_read_only_user','supabase_realtime_admin','supabase_replication_admin','supabase_storage_admin','v4_historical_research_login','v4_historical_research_reader','v4_live_shadow_read_login'
 ] LOOP
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname=role_name) THEN
   -- Fail rather than fabricate core security roles which must be supplied
   -- by the Supabase image itself.
   IF role_name IN ('postgres','supabase_admin','anon','authenticated','service_role','authenticator') THEN
     RAISE EXCEPTION 'Missing core managed role in matching image';
   END IF;
   EXECUTE format('CREATE ROLE %I NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS NOINHERIT',role_name);
   RAISE NOTICE 'Provisioned non-login role placeholder: %',role_name;
  END IF;
 END LOOP;
 IF (SELECT count(*) FROM pg_roles WHERE rolname = ANY(ARRAY['anon','authenticated','authenticator','dashboard_user','pgbouncer','postgres','service_role','supabase_admin','supabase_auth_admin','supabase_etl_admin','supabase_functions_admin','supabase_privileged_role','supabase_read_only_user','supabase_realtime_admin','supabase_replication_admin','supabase_storage_admin','v4_historical_research_login','v4_historical_research_reader','v4_live_shadow_read_login'])) <> 19 THEN
   RAISE EXCEPTION 'Incomplete production role inventory';
 END IF;
 IF (SELECT count(*) FROM pg_roles WHERE rolname = ANY(ARRAY['anon','authenticated','dashboard_user','pgbouncer','postgres','service_role','supabase_auth_admin','supabase_functions_admin','supabase_realtime_admin','supabase_storage_admin','v4_historical_research_reader','v4_live_shadow_read_login'])) <> 12 THEN
   RAISE EXCEPTION 'Missing role referenced by production database objects';
 END IF;
 RAISE NOTICE 'PASS: all 19 production roles present, including all 12 referenced roles';
END $roles$;
-- Probe exact production extension installation and cross-owner restoration
-- without ever receiving the protected archive. Roll back all probe DDL.
BEGIN;
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE SCHEMA IF NOT EXISTS vault;
CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog VERSION '1.6.4';
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA public VERSION '0.19.5';
CREATE EXTENSION IF NOT EXISTS pg_stat_statements WITH SCHEMA extensions VERSION '1.11';
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions VERSION '1.3';
CREATE EXTENSION IF NOT EXISTS supabase_vault WITH SCHEMA vault VERSION '0.3.1';
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA extensions VERSION '1.1';
CREATE SCHEMA registration_restore_probe AUTHORIZATION supabase_auth_admin;
CREATE TABLE registration_restore_probe.probe(id integer);
ALTER TABLE registration_restore_probe.probe OWNER TO supabase_auth_admin;
-- Verify restore of ownership and ACL references across the complete observed set.
GRANT SELECT ON registration_restore_probe.probe TO anon,authenticated,dashboard_user,pgbouncer,postgres,service_role,supabase_auth_admin,supabase_functions_admin,supabase_realtime_admin,supabase_storage_admin,v4_historical_research_reader,v4_live_shadow_read_login;
ALTER TABLE registration_restore_probe.probe ENABLE ROW LEVEL SECURITY;
CREATE POLICY restore_probe_policy ON registration_restore_probe.probe FOR SELECT TO anon,authenticated,dashboard_user,pgbouncer,service_role,supabase_functions_admin,supabase_realtime_admin,supabase_storage_admin,v4_historical_research_reader,v4_live_shadow_read_login USING (true);
ROLLBACK;
SQL
echo 'PASS: all six production extension versions and cross-owner DDL work under isolated restore administrator.'
# Exercise custom-format restore with a harmless archive and preserved ownership.
docker exec -i "$name" psql -X -U supabase_admin -d registration_v2_rehearsal -v ON_ERROR_STOP=1 <<'SQL'
CREATE SCHEMA registration_restore_probe AUTHORIZATION supabase_auth_admin;
CREATE TABLE registration_restore_probe.probe(id integer);
ALTER TABLE registration_restore_probe.probe OWNER TO supabase_auth_admin;
-- Verify restore of ownership and ACL references across the complete observed set.
GRANT SELECT ON registration_restore_probe.probe TO anon,authenticated,dashboard_user,pgbouncer,postgres,service_role,supabase_auth_admin,supabase_functions_admin,supabase_realtime_admin,supabase_storage_admin,v4_historical_research_reader,v4_live_shadow_read_login;
ALTER TABLE registration_restore_probe.probe ENABLE ROW LEVEL SECURITY;
CREATE POLICY restore_probe_policy ON registration_restore_probe.probe FOR SELECT TO anon,authenticated,dashboard_user,pgbouncer,service_role,supabase_functions_admin,supabase_realtime_admin,supabase_storage_admin,v4_historical_research_reader,v4_live_shadow_read_login USING (true);
SQL
docker exec "$name" pg_dump -U supabase_admin -d registration_v2_rehearsal --schema=registration_restore_probe --schema-only --format=custom --file=/tmp/registration-probe.dump
docker exec "$name" psql -X -U supabase_admin -d registration_v2_rehearsal -v ON_ERROR_STOP=1 -c 'DROP SCHEMA registration_restore_probe CASCADE;'
docker exec "$name" pg_restore -U supabase_admin -d registration_v2_rehearsal --schema-only --exit-on-error --no-publications --no-subscriptions /tmp/registration-probe.dump
docker exec "$name" psql -X -U supabase_admin -d registration_v2_rehearsal -v ON_ERROR_STOP=1 -Atc "select pg_get_userbyid(relowner)='supabase_auth_admin' and relrowsecurity and (select bool_and(has_table_privilege(r,oid,'SELECT')) from unnest(ARRAY['anon','authenticated','dashboard_user','pgbouncer','postgres','service_role','supabase_auth_admin','supabase_functions_admin','supabase_realtime_admin','supabase_storage_admin','v4_historical_research_reader','v4_live_shadow_read_login']) r) and exists(select 1 from pg_policy where polrelid=pg_class.oid and polname='restore_probe_policy' and cardinality(polroles)=10) from pg_class where oid='registration_restore_probe.probe'::regclass;" | grep -qx t
docker exec "$name" psql -X -U supabase_admin -d registration_v2_rehearsal -v ON_ERROR_STOP=1 -c 'DROP SCHEMA registration_restore_probe CASCADE;'
docker exec "$name" rm -f /tmp/registration-probe.dump
echo 'PASS: synthetic custom archive restored with exact object owner, all referenced ACL roles and RLS policy preserved.'
