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
if grep -Eq '^[0-9]+;[[:space:]]+[0-9]+[[:space:]]+[0-9]+[[:space:]]+(TABLE DATA|MATERIALIZED VIEW DATA|SEQUENCE SET|BLOB|BLOBS|BLOB DATA|BLOB COMMENTS|BLOB METADATA|LARGE OBJECT|LARGE OBJECT DATA|SUBSCRIPTION|SUBSCRIPTION TABLE|USER MAPPING)[[:space:]]' "$tmp/toc"; then
  echo 'Rejected archive: data or external-connection entries are present.' >&2
  exit 1
fi
# The credential-free host preflight already created the isolated target and
# validated pg_cron configuration. Check again before restoring any objects.
docker exec "$name" psql -X -U postgres -d registration_v2_rehearsal -v ON_ERROR_STOP=1 -Atc "select current_setting('cron.database_name',true)='registration_v2_rehearsal' and current_setting('cron.launch_active_jobs',true)='off';" | grep -qx t
echo 'PASS: disposable scheduler is disabled.'
# PostgreSQL may omit CREATE SCHEMA public from pg_dump because template0
# provides it. Only remove the template's schema when the archive recreates it.
if grep -Eq '^[0-9]+; [0-9]+ [0-9]+ SCHEMA - public ' "$tmp/toc"; then
  docker exec "$name" psql -X -U supabase_admin -d registration_v2_rehearsal -v ON_ERROR_STOP=1 -c 'DROP SCHEMA IF EXISTS public CASCADE;' >"$tmp/bootstrap" 2>&1 || { echo 'Local schema bootstrap failed.'; exit 1; }
fi
# Existing managed roles and non-login placeholders were verified in preflight.
# Restore with the disposable image's superuser so the original ownership and
# grants survive. Candidate SQL still runs with production's postgres role.
# Never use --no-owner or --no-acl: that would invalidate permission checks.
safe_diagnostics() {
  python3 - "$1" <<'PY'
import re, sys
from pathlib import Path
lines = Path(sys.argv[1]).read_text(errors="replace").splitlines()
# Only output fixed diagnostic categories and numeric TOC/line IDs.
# Raw messages, object names, SQL statements and hints can contain secrets.
categories = [
    ("foreign_key_violation", r'23503:|violates foreign key constraint'),
    ("not_null_violation", r'23502:|violates not-null constraint'),
    ("check_violation", r'23514:|violates check constraint'),
    ("missing_role", r'role .* does not exist'),
    ("role_membership", r'must be member of role|must be able to SET ROLE|permission denied to set role'),
    ("missing_extension", r'extension .* is not available|extension .* has no installation script|could not access file'),
    ("extension_permission", r'must be superuser to create|permission denied to create extension'),
    ("existing_object", r'already exists|duplicate key'),
    ("permission_denied", r'permission denied|must be owner|not owner|must be superuser'),
    ("missing_schema", r'schema .* does not exist'),
    ("missing_relation", r'relation .* does not exist'),
    ("missing_function", r'function .* does not exist'),
    ("missing_type", r'type .* does not exist'),
    ("missing_column", r'column .* does not exist'),
    ("dependency", r'depends on|dependent objects|cannot drop'),
    ("unsupported_parameter", r'unrecognized configuration parameter|invalid value for parameter'),
    ("baseline_guard", r'baseline changed|baseline mismatch|fingerprint|baseline definition|baseline guard'),
    ("scheduler_guard", r'scheduler baseline changed|scheduler configuration|rollout must remain disabled'),
    ("syntax", r'syntax error|unterminated|invalid input syntax'),
    ("connection", r'connection .* failed|could not connect|server closed the connection'),
]
errors = [l for l in lines if re.search(r'\b(ERROR|FATAL):', l, re.I)]
if errors:
    error = errors[0]
    kind = next((name for name, pattern in categories if re.search(pattern, error, re.I)), "unclassified")
    print("Safe diagnostic category:", kind)
    sqlstate = re.search(r"\b(?:ERROR|FATAL):\s+([0-9A-Z]{5}):", error)
    if sqlstate: print("SQLSTATE:", sqlstate.group(1))
    if kind == "missing_role":
        # These names were already captured in the read-only inventory and
        # are explicitly provisioned by the credential-free preflight.
        known_roles = {"anon","authenticated","authenticator","dashboard_user","pgbouncer","postgres","service_role","supabase_admin","supabase_auth_admin","supabase_etl_admin","supabase_functions_admin","supabase_privileged_role","supabase_read_only_user","supabase_realtime_admin","supabase_replication_admin","supabase_storage_admin","v4_historical_research_login","v4_historical_research_reader","v4_live_shadow_read_login"}
        missing = re.search(r'role "([^"]+)" does not exist', error, re.I)
        if missing:
            role = missing.group(1)
            if role in known_roles:
                print("Missing inventoried role:", role)
            else:
                import hashlib
                print("Missing role outside current inventory (SHA-256):", hashlib.sha256(role.encode()).hexdigest())
    source = re.search(r'psql:[^:]*:(\d+):', error)
    if source: print("SQL line:", int(source.group(1)))
else:
    print("Safe diagnostic category: no SQL error line available")
for line in lines:
    toc = re.search(r'from TOC entry (\d+);', line, re.I)
    if toc:
        print("Restore TOC entry:", int(toc.group(1)))
        break
PY
}
if ! docker exec "$name" pg_restore -U supabase_admin -d registration_v2_rehearsal --schema-only --single-transaction --exit-on-error --no-publications --no-subscriptions /tmp/registration-schema.dump >"$tmp/restore" 2>&1; then
  safe_diagnostics "$tmp/restore"
  echo 'Full-schema restore failed. Raw SQL diagnostics suppressed because this repository is public.' >&2
  exit 1
fi
docker exec "$name" rm -f /tmp/registration-schema.dump
echo 'PASS: full schema-only archive restored into isolated database.'
# Check the critical production security boundary in the restored schema.
# Never alter the restored ACLs to make these checks pass.
if ! docker exec "$name" psql -X -U supabase_admin -d registration_v2_rehearsal -v ON_ERROR_STOP=1 -Atc "select not has_schema_privilege('service_role','private','USAGE') and not has_schema_privilege('authenticated','private','USAGE') and not has_schema_privilege('anon','private','USAGE') and has_schema_privilege('postgres','private','USAGE');" >"$tmp/restored-acl" 2>&1 || ! grep -qx t "$tmp/restored-acl"; then
  echo 'Restored private-schema ACLs differ from the verified production boundary.' >&2
  exit 1
fi
echo 'PASS: restored private schema preserves production security boundary.'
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
  safe_diagnostics "$tmp/rehearsal"
  echo 'Full-schema candidate rehearsal failed. Raw SQL diagnostics suppressed in public CI.' >&2
  exit 1
fi
grep -E '^Rehearsing runtime-[a-z-]+-candidate.sql$' "$tmp/rehearsal" || true
docker exec "$name" psql -X -U postgres -d registration_v2_rehearsal -v ON_ERROR_STOP=1 -Atc "select to_regclass('private.registration_v2_rollout') is null;" | grep -qx t
echo 'PASS: all eight candidate files applied in one transaction, rollout stayed disabled, and rollback removed the installation.'
