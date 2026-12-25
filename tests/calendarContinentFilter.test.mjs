import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { transformSync } from 'esbuild'
const read = path => readFileSync(new URL('../' + path, import.meta.url), 'utf8')
const calendar = read('src/pages/dashboard/CalendarPage.tsx')
const helper = calendar.slice(calendar.indexOf('function normalizeCountryCode'), calendar.indexOf('function getCountryDisplayName'))
const compiled = transformSync(helper + '\nexport {matchesCalendarContinent, CONTINENT_REGIONS}', {loader:'ts',format:'esm'}).code
const {matchesCalendarContinent: matches, CONTINENT_REGIONS} = await import('data:text/javascript;base64,' + Buffer.from(compiled).toString('base64'))
test('regional filtering including WorldTour', () => {
  for (const [country_code, region] of [['FR','150'],['US','019'],['JP','142'],['ZA','002'],['AU','009'],['UK','150']]) {
    for (const {code} of CONTINENT_REGIONS) assert.equal(matches({country_code,category:'2.1'},code),code===region)
  }
  for (const category of ['1.UWT','2.UWT','worldtour']) { assert.equal(matches({country_code:'JP',category},'150'),false); assert.equal(matches({country_code:'JP',category},'142'),true) }
  assert.equal(matches({country_code:null,category:'2.1'},'all'),true)
  assert.equal(matches({country_code:null,category:'2.1'},'150'),false)
})
test('country catalog coverage and unique assignments', () => {
  const codes = CONTINENT_REGIONS.flatMap(region=>region.countries.split(' '))
  assert.equal(new Set(codes).size,codes.length)
  for (const {country_code} of JSON.parse(read('countries.json'))) assert.ok(codes.includes(country_code),country_code)
})
test('filter state, reset and translations', () => {
  assert.match(calendar,/continent: 'all'/)
  assert.match(calendar,/matchesCalendarContinent\(race, premiumRaceFilters.continent\)/)
  assert.match(calendar,/premiumRaceFilters.continent !== 'all'/)
  for (const locale of ['en','de','es','fr','it','hr','sr-Latn','ru']) {
    const {filters}=JSON.parse(read('src/i18n/locales/'+locale+'/calendarPage.json'))
    assert.ok(filters.continent && filters.allContinents,locale)
  }
})
