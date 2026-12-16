import test from 'node:test'
import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
const read = p => readFile(new URL('../' + p, import.meta.url), 'utf8')
const sql = await read('supabase/migrations/20261216160000_team_honours_and_application_summary.sql')
const ranking = await read('src/pages/dashboard/TeamRanking.tsx')
test('honours use final classifications of completed current-season races', () => {
  assert.match(sql, /r.status::text='completed'/)
  assert.match(sql, /x.classification_type::text='general'/)
  assert.match(sql, /IN \('points','mountain','young'\)/)
  assert.match(sql, /count\(DISTINCT \(x.race_id,x.classification_type\)\)/)
})
test('routine summaries are throttled and closing-soon reports remain daily', () => {
  assert.match(sql, /coalesce\(v_closing_count,0\)>0/)
  assert.match(sql, /race_application_summary:/)
  assert.match(sql, /pg_advisory_xact_lock/)
  assert.match(sql, /if p_type_code <> 'RACE_APPLICATION_DAILY_UPDATE'/)
})
test('ranking has both columns and normal-weight team names', async () => {
  assert.match(ranking, /t\('table.victories'\)/)
  assert.match(ranking, /t\('table.jerseys'\)/)
  assert.match(ranking, /truncate font-normal text-slate-900 hover:underline/)
  for (const lang of ['en','de','fr','es','it','hr','ru','sr-Latn']) {
    const { table } = JSON.parse(await read('src/i18n/locales/' + lang + '/teamRanking.json'))
    assert.ok(table.victories && table.jerseys)
  }
})

test('standings keep two header rows aligned over ten columns', () => {
  const head = ranking.split('<thead').find(part => part.split('</thead>')[0].includes("t('table.victories')")).split('</thead>')[0]
  assert.equal(head.match(/<tr\b/g).length, 2)
  assert.deepEqual([...head.split('</tr>')[0].matchAll(/t\('table\.(\w+)'\)/g)].map(m=>m[1]),
    ['position','team','country','victories','jerseys','races','points'])
  assert.equal(head.match(/rowSpan=\{2\}/g).length, 5)
  assert.match(head, /'stageWins', 'raceWins', 'pointsJersey', 'mountainJersey', 'youthJersey'/)
})
