# Windows rehearsal only. No Supabase link, production credentials or deploy.
# Run from a private restored local Supabase stack at port 56422.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$psql = Join-Path $env:ProgramFiles 'PostgreSQL\17\bin\psql.exe'
if (!(Test-Path -LiteralPath $psql)) { throw 'PostgreSQL 17 psql not found.' }
$env:PGPASSWORD = 'postgres'
Remove-Item Env:PGOPTIONS,Env:PGHOSTADDR,Env:PGSERVICE,Env:PGSERVICEFILE,Env:PGSSLMODE -ErrorAction SilentlyContinue
function Run-Sql([string]$sql, [string]$label) {
    Write-Host "=== $label ==="
    $file = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($file,$sql,[Text.UTF8Encoding]::new($false))
        & $psql -h 127.0.0.1 -p 56422 -U postgres -d postgres -X -v ON_ERROR_STOP=1 -f $file
        if ($LASTEXITCODE -ne 0) { throw "$label failed (psql exit $LASTEXITCODE)" }
    } finally { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue }
}
function Read-Fixture([string]$name) {
    return ([IO.File]::ReadAllText((Join-Path $root "tests/sql/$name.sql"))).Replace("'guest_tier_migration_test'","'postgres'")
}
try {
Run-Sql @'
DO $guard$
BEGIN
 IF current_database() <> 'postgres' OR current_setting('server_version_num')::int/10000<>17
 OR to_regclass('public.clubs') IS NULL OR to_regclass('public.saturn_test_accounts_v1') IS NULL
 OR to_regclass('auth.users') IS NULL OR to_regclass('finance.transactions') IS NULL
 THEN RAISE EXCEPTION 'Expected restored local Supabase snapshot'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.clubs WHERE is_ai IS NOT TRUE)
 THEN RAISE EXCEPTION 'Refusing database containing real player identities or human clubs'; END IF;
 IF EXISTS(SELECT 1 FROM public.clubs WHERE id NOT IN ('20000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000003'))
 THEN RAISE EXCEPTION 'Unexpected club data'; END IF;
END $guard$;
'@ 'Local snapshot guard'
Run-Sql @'
BEGIN;
INSERT INTO public.countries(code,name) VALUES
('DE','Germany'),('IT','Italy'),('LI','Liechtenstein'),('CH','Switzerland'),('AT','Austria'),('SM','San Marino'),('PL','Poland'),('FR','France'),('GB','United Kingdom'),('NL','Netherlands'),('DK','Denmark'),('JP','Japan'),('US','United States') ON CONFLICT DO NOTHING;
INSERT INTO public.team_tier_balance_profiles
(tier_key,avg_overall_min,avg_overall_target,avg_overall_max,rider_min_overall,rider_max_overall,rare_cap_overall,potential_min,potential_max,normal_salary_min,normal_salary_max,leader_salary_min,leader_salary_max,squad_market_value_min,squad_market_value_max,starting_cash_user)
VALUES
('amateur',50,52,55,46,61,63,35,70,200,600,800,1200,500000,1000000,500000),
('continental',57,59,61,52,67,69,40,75,500,1300,1300,2000,1000000,3000000,1000000),
('proteam',64,66,68,59,75,77,45,80,1200,3000,2500,4000,3000000,10000000,1600000),
('worldteam',72,73,75,66,82,84,50,85,2500,6000,6000,15000,10000000,30000000,2500000)
ON CONFLICT DO NOTHING;
-- System accounts are catalog/ledger infrastructure, not copied balances.
INSERT INTO finance.accounts(system_code,currency,kind)
SELECT v.code,'CASH',v.kind FROM (VALUES
 ('TREASURY','main'),('SINK','main'),('TAX_AUTHORITY','main'),
 ('LENDER_OF_LAST_RESORT','main'),('race_penalty_sink','system')
) v(code,kind)
WHERE NOT EXISTS (SELECT 1 FROM finance.accounts a WHERE a.system_code=v.code AND a.currency='CASH' AND a.kind=v.kind);
INSERT INTO private.ppm_guest_auth_gate_v1(id,enabled,verified_at) VALUES(true,true,now()) ON CONFLICT(id) DO UPDATE SET enabled=true,verified_at=now();
INSERT INTO private.saturn_test_club_rollout_v1(id,enabled,verified_at) VALUES(true,true,now()) ON CONFLICT(id) DO UPDATE SET enabled=true,verified_at=now();
INSERT INTO private.ppm_public_registration_gate_v1(id,registration_open,registration_phase) VALUES(true,true,'prelaunch_test') ON CONFLICT(id) DO UPDATE SET registration_open=true,registration_phase='prelaunch_test';
INSERT INTO public.cycling_season_window_v1(id,phase) VALUES(true,'off') ON CONFLICT(id) DO UPDATE SET phase='off';
COMMIT;
'@ 'Reference balance and local rollout gates'
foreach ($name in @('saturn_calendar_fixture','saturn_roster_reference_fixture','saturn_starter_catalog_fixture','saturn_race_supplies_fixture','saturn_sponsor_reference_fixture','saturn_notification_reference_fixture')) {
    Run-Sql (Read-Fixture $name) $name
}
Run-Sql @'
BEGIN;
-- Auth application hooks are not captured by an application-schema dump.
CREATE OR REPLACE TRIGGER cycling_reject_new_session_during_migration_v1 BEFORE INSERT ON auth.sessions FOR EACH ROW EXECUTE FUNCTION public.cycling_reject_new_session_during_migration_v1();
CREATE OR REPLACE TRIGGER cycling_reject_signup_during_migration_v1 BEFORE INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.cycling_reject_signup_during_migration_v1();
CREATE OR REPLACE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
CREATE OR REPLACE TRIGGER on_auth_user_email_updated AFTER UPDATE OF email ON auth.users FOR EACH ROW EXECUTE FUNCTION public.sync_profile_email_from_auth();
CREATE OR REPLACE TRIGGER ppm_block_new_auth_accounts_until_launch_v1 BEFORE INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.ppm_block_new_auth_accounts_until_launch_v1();
CREATE OR REPLACE TRIGGER ppm_prevent_unverified_guest_signup_v1 BEFORE INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.ppm_prevent_unverified_guest_signup_v1();
-- Synthetic names and identities, not existing game teams. Both use the
-- DE name catalog; the test promotes the second club to World first.
INSERT INTO public.clubs(id,name,country_code,primary_color,secondary_color,world_tier,club_tier,amateur_division,is_ai,is_active,club_type,logo_path)
VALUES
('20000000-0000-4000-8000-000000000001','Rhein Valley Cycling','DE','#112233','#ffffff',4,'amateur',public.safe_get_amateur_division_for_country('DE'),true,true,'main','synthetic/rhein.png'),
('20000000-0000-4000-8000-000000000003','Elbe Coast Cycling','DE','#334455','#ffffff',4,'amateur',public.safe_get_amateur_division_for_country('DE'),true,true,'main','synthetic/atlantic.png')
ON CONFLICT(id) DO NOTHING;
COMMIT;
'@ 'Restore six application Auth hooks and seed synthetic clubs'
$migration = Join-Path $root 'supabase/migrations/20261227160000_saturn_automatic_guest_tier_benefit_migration_v1.sql'
Run-Sql ("BEGIN;"+[Environment]::NewLine+[IO.File]::ReadAllText($migration)+[Environment]::NewLine+"COMMIT;") 'Install candidate locally only'
# Existing fixtures explicitly seeded a profile because their baseline lacked
# the Auth hook. Preserve the username via an upsert rather than disabling it.
$world = Read-Fixture 'saturn_conversion_regression_v1'
$end = $world.IndexOf('ROLLBACK;')
if ($end -lt 0) { throw 'World scenario rollback missing' }
$world = $world.Substring(0,$end+9)
$profile = ",'saturnfixture','saturn-fixture@example.invalid',false);"
$replacement = ",'saturnfixture','saturn-fixture@example.invalid',false) ON CONFLICT(id) DO UPDATE SET username=excluded.username,email=excluded.email;"
Run-Sql ($world.Replace($profile,$replacement)) 'World vacancy, funding, roster, salaries, sponsors and retry idempotency'
Run-Sql ((Read-Fixture 'saturn_conversion_safety_v1').Replace($profile,$replacement)) 'Signed sponsor, Google identity and sponsor-failure retry'
Run-Sql @'
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.clubs WHERE is_ai IS NOT TRUE) THEN
 RAISE EXCEPTION 'Synthetic user fixtures did not roll back'; END IF;
END $$;
'@ 'Rollback verification'
Write-Host 'SNAPSHOT FUNCTIONAL REHEARSAL PASSED'
} finally { Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue }
