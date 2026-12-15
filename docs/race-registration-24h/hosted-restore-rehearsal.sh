#!/usr/bin/env bash
# Full-schema archive restore on the isolated GitHub runner ONLY.
set -euo pipefail
umask 077
name=ppm-registration-rehearsal
archive="${1:?schema-only custom archive path required}"
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_OS:-}" == Linux ]]
[[ -f "$archive" ]]
test "$(docker inspect -f '{{.HostConfig.NetworkMode}}' "$name")" = none
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
docker cp "$archive" "$name:/tmp/registration-schema.dump" >/dev/null
# Never print the archive TOC or raw restore/SQL diagnostics in public CI logs.
docker exec "$name" pg_restore --list /tmp/registration-schema.dump > "$tmp/toc" 2>"$tmp/errors"
if grep -Eq '^[0-9]+;.* (TABLE DATA|SEQUENCE SET|BLOB|BLOBS|SUBSCRIPTION|USER MAPPING) ' "$tmp/toc"; then
  echo 'Rejected archive: data or external-connection entries are present.' >&2
  exit 1
fi
# Prevent job execution in the disposable database. Do not change any live system.
docker exec "$name" psql -X -U postgres -d postgres -v ON_ERROR_STOP=1 -c "ALTER SYSTEM SET cron.database_name = 'registration_v2_rehearsal';" >"$tmp/bootstrap" 2>&1 || { echo 'Local cron configuration failed.'; exit 1; }
docker exec "$name" psql -X -U postgres -d postgres -v ON_ERROR_STOP=1 -c "ALTER SYSTEM SET cron.launch_active_jobs = off;" >>"$tmp/bootstrap" 2>&1 || { echo 'Local cron disable failed.'; exit 1; }
docker restart "$name" >/dev/null
for attempt in $(seq 1 60); do
  if docker exec "$name" pg_isready -U postgres -d postgres >/dev/null 2>&1; then break; fi
  if [[ "$attempt" == 60 ]]; then echo 'Local database restart failed.'; exit 1; fi
  sleep 2
done
# Restore into a new empty database, not the image's bootstrap database.
docker exec "$name" createdb -U postgres -T template0 registration_v2_rehearsal >"$tmp/bootstrap" 2>&1 || { echo 'Local empty database creation failed.'; exit 1; }
# The template's public schema may already exist; the archive should restore it.
docker exec "$name" psql -X -U postgres -d registration_v2_rehearsal -v ON_ERROR_STOP=1 -c 'DROP SCHEMA IF EXISTS public CASCADE;' >>"$tmp/bootstrap" 2>&1 || { echo 'Local schema bootstrap failed.'; exit 1; }
# Existing managed roles must come from the matching image. No production passwords
# or global role dump. Any missing custom roles or incompatible ACLs must fail closed.
if ! docker exec "$name" pg_restore -U postgres -d registration_v2_rehearsal --schema-only --exit-on-error --no-publications --no-subscriptions /tmp/registration-schema.dump >"$tmp/restore" 2>&1; then
  echo 'Full-schema restore failed. Raw SQL diagnostics suppressed because this repository is public.' >&2
  exit 1
fi
docker exec "$name" rm -f /tmp/registration-schema.dump
echo 'PASS: full schema-only archive restored into isolated database.'
# Route the existing local-only rehearsal script's psql through docker exec.
# Its hard-coded 127.0.0.1 then refers to the isolated container, not production.
mkdir -p "$tmp/bin"
cat > "$tmp/bin/psql" <<'WRAPPER'
#!/usr/bin/env bash
exec docker exec -i ppm-registration-rehearsal psql -U postgres "$@"
WRAPPER
chmod 700 "$tmp/bin/psql"
if ! PATH="$tmp/bin:$PATH" REGISTRATION_V2_LOCAL_REHEARSAL=YES \
  node docs/race-registration-24h/rehearse-full-schema.mjs >"$tmp/rehearsal" 2>&1; then
  grep -E '^Rehearsing runtime-[a-z-]+-candidate.sql$' "$tmp/rehearsal" || true
  echo 'Full-schema candidate rehearsal failed. Raw SQL diagnostics suppressed in public CI.' >&2
  exit 1
fi
grep -E '^Rehearsing runtime-[a-z-]+-candidate.sql$' "$tmp/rehearsal" || true
docker exec "$name" psql -X -U postgres -d registration_v2_rehearsal -v ON_ERROR_STOP=1 -Atc "select to_regclass('private.registration_v2_rollout') is null;" | grep -qx t
echo 'PASS: all eight candidate files applied in one transaction, rollout stayed disabled, and rollback removed the installation.'
