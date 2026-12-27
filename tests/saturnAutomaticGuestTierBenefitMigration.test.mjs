import { readFileSync } from 'node:fs'
import test from 'node:test'
import assert from 'node:assert/strict'

const read = path => readFileSync(new URL('../' + path, import.meta.url), 'utf8')
const sql = read('supabase/migrations/20261227160000_saturn_automatic_guest_tier_benefit_migration_v1.sql')
const email = read('supabase/migrations/20261120223000_saturn_finalize_same_uuid_email_conversion_v1.sql')
const google = read('supabase/migrations/20261120233000_saturn_finalize_same_uuid_google_conversion_v1.sql')
const ui = read('src/pages/TestAccountRegister.tsx')

test('conversion finalizers invoke one automatic migration orchestrator after verified same-UUID conversion', () => {
  assert.match(sql, /private\.saturn_process_converted_team_migration_v1\(v_uid\)/)
  assert.match(sql, /v_auth\.email_confirmed_at is null/)
  assert.match(sql, /auth\.identities i[\s\S]*i\.provider='google'/)
  assert.match(sql, /tier_migration',v_migration/)
  assert.match(sql, /revoke all on function private\.saturn_process_converted_team_migration_v1/)
  assert.match(sql, /grant execute on function public\.saturn_finalize_test_account_email_conversion_v1\(\)[\s\S]*to authenticated/)
  assert.match(sql, /grant execute on function public\.saturn_finalize_test_account_google_conversion_v1\(\)[\s\S]*to authenticated/)
  assert.match(email, /auth\.uid\(\)/)
  assert.match(google, /auth\.uid\(\)/)
})

test('placement precedes tier benefits and only a successful placement permits alignment', () => {
  const process = sql.slice(
    sql.indexOf('create or replace function private.saturn_process_converted_team_migration_v1'),
    sql.indexOf('-- Email conversion finalizer')
  )
  assert.match(process, /v_placement := public\.saturn_place_converted_test_team_v1\(\)/)
  assert.match(process, /private\.saturn_apply_converted_team_benefits_v1\([\s\S]*p_user_id,v_club\.id/)
  assert.match(process, /'moved_to_ai_slot','moved_to_approved_vacancy','already_placed'/)
  assert.ok(process.indexOf('v_placement :=') < process.indexOf('private.saturn_apply_converted_team_benefits_v1'))
})

test('rider skill alignment, destination salaries and market values are applied once', () => {
  assert.match(sql, /private\.saturn_align_converted_team_v1\(p_club_id\)/)
  assert.match(sql, /team_tier_balance_profiles/)
  assert.match(sql, /normal_salary_min/)
  assert.match(sql, /leader_salary_min/)
  assert.match(sql, /calculate_initial_rider_weekly_salary\(/)
  assert.match(sql, /calculate_rider_market_value_v1\(r\.id\)/)
  assert.match(sql, /asking_price_manual/)
  assert.match(sql, /saturn_converted_team_benefit_receipts_v1/)
  assert.match(sql, /status='applied'/)
})

test('starting-capital gap is calculated from original finance ledger, never current cash', () => {
  assert.match(sql, /private\.saturn_align_converted_team_v1\(p_club_id\)/)
  assert.match(sql, /finance\.accounts a[\s\S]*finance\.entries e[\s\S]*finance\.transactions t/)
  assert.match(sql, /t\.type='new_club_bonus'/)
  assert.match(sql, /t\.metadata->>'source'='team_tier_balance_profiles'/)
  assert.match(sql, /t\.metadata->>'reason'='new_club_starting_cash_delta'/)
  assert.match(sql, /t\.metadata->>'reason'='saturn_converted_starting_cash_v2'/)
  assert.match(sql, /finance\.transaction_voids tv[\s\S]*tv\.source_transaction_id=t\.id/)
  assert.match(sql, /v_delta:=greatest\(0,v_target-v_prior_funding\)/)
  assert.match(sql, /finance_credit_to_club\([\s\S]*'saturn_converted_starting_cash_v2:'/)
  assert.match(sql, /starting_cash_credited_before/)
  assert.doesNotMatch(sql, /_apply_new_club_starting_cash_v1/)
  assert.doesNotMatch(sql, /v_delta:=greatest\(0,v_target-floor\(v_club\.cash_balance\)\)/)
})

test('sponsor offers are deferred until next season without changing signed contracts', () => {
  assert.match(sql, /sponsor_target_season integer/)
  assert.match(sql, /v_sponsor_target_season\s*:=\s*coalesce\(v_sponsor_target_season,v_current_season\+1\)/)
  assert.match(sql, /if v_current_season < v_sponsor_target_season then/)
  assert.match(sql, /sponsor_generate_offers_core_v1\(p_club_id,true\)/)
  assert.match(sql, /o\.metadata->>'club_tier' is distinct from v_club\.club_tier::text/)
  assert.match(sql, /status='offered'/)
  assert.match(sql, /next_season_offers_already_match_destination_tier/)
  assert.match(sql, /sponsor_pending/)
  assert.match(sql, /v_benefits->>'status'='sponsor_pending'/)
  assert.doesNotMatch(sql, /update public\.club_sponsors/i)
  assert.doesNotMatch(sql, /delete from public\.club_sponsors/i)
  assert.doesNotMatch(sql, /update public\.club_technical_sponsor_benefits/i)
})

test('pending placement and sponsor work is durable and retried with a private scheduled worker', () => {
  assert.match(sql, /saturn_converted_team_migration_jobs_v1/)
  assert.match(sql, /race_commitment_pending/)
  assert.match(sql, /season_transition_pending/)
  assert.match(sql, /no_safe_higher_ai_slot/)
  assert.match(sql, /for update skip locked/)
  assert.match(sql, /set_config\('request\.jwt\.claim\.sub'/)
  assert.match(sql, /saturn_guest_tier_migration_retry_v1/)
  assert.match(sql, /\*\/30 \* \* \* \*/)
  assert.match(sql, /revoke all on function private\.saturn_retry_pending_guest_tier_migrations_v1/)
})

test('browser does not run placement a second time after the server finalizer', () => {
  assert.doesNotMatch(ui, /rpc\('saturn_place_converted_test_team_v1'\)/)
  assert.match(ui, /tierMigrationMessage\(result\?\.tier_migration\)/)
  assert.equal((ui.match(/tierMigrationMessage\(result\?\.tier_migration\)/g) || []).length, 2)
})

test.todo('isolated PostgreSQL: email finalization, placement, benefits and audit commit atomically')
test.todo('isolated PostgreSQL: Google finalization invokes the same package exactly once')
test.todo('isolated PostgreSQL: simultaneous conversions cannot consume the same AI reserve slot')
test.todo('isolated PostgreSQL: race/season lock leaves the team in Amateur and cron retry later promotes it')
test.todo('isolated PostgreSQL: duplicate Auth finalizer and cron retries do not duplicate funds or benefits')
test.todo('isolated PostgreSQL: sponsor generation failure retries without repeating rider/cash alignment')
test.todo('isolated PostgreSQL: salary/market value updates preserve rider IDs, roles, contract dates and roster links')
test.todo('isolated PostgreSQL: active sponsor contracts remain unchanged; only missing tier offers are generated')
test.todo('staging: verify full-schema finance ledger, rider contracts, sponsor offers and gameplay behavior')
