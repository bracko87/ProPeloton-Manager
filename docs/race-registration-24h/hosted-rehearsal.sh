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
