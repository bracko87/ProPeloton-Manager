import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs/promises'
import { PRACTICE_TRANSLATIONS, createPracticeTranslator } from '../src/i18n/tutorialPracticeTranslations.mjs'
import { RIDERS, STAFF, ASSETS, STAGES, EQUIPMENT, TACTICS, ROLES, COMMANDS } from '../src/lib/tutorialRacePractice.mjs'

const supported = ['en','sr-Latn','de','hr','es','it','fr','ru']
const keys = Object.keys(PRACTICE_TRANSLATIONS.en)
const placeholderNames = text => [...text.matchAll(/\{\{(\w+)\}\}/g)].map(match=>match[1]).sort()

test('all eight languages contain every practice label and matching placeholders', () => {
  assert.deepEqual(Object.keys(PRACTICE_TRANSLATIONS).sort(), [...supported].sort())
  assert.equal(keys.length, 139)
  for(const lang of supported) {
    const dictionary = PRACTICE_TRANSLATIONS[lang]
    assert.deepEqual(Object.keys(dictionary), keys)
    for(const key of keys) {
      assert.ok(typeof dictionary[key]==='string' && dictionary[key].trim(), lang+': '+key)
      assert.deepEqual(placeholderNames(dictionary[key]), placeholderNames(key), lang+': '+key)
    }
    const tr = createPracticeTranslator(lang)
    const selection = tr('Selected {{count}} / {{max}} · minimum {{min}}',{count:4,max:6,min:6})
    assert.ok(selection.includes('4')&&selection.includes('6')&&!selection.includes('{{'))
    if(lang!=='en') {
      for(const key of ['Apply for practice race','Race process tutorial completed','Replenish missing practice supplies first.'])assert.notEqual(dictionary[key],key)
    }
  }
})

test('every canonical rider, role, equipment, resource and error label can be translated', async () => {
  const stateValues = [...RIDERS.flatMap(r=>[r.role,r.condition]),...STAFF,...ASSETS,...STAGES.map(s=>s.name),...EQUIPMENT,...TACTICS,...ROLES,...COMMANDS]
  const reducer = await fs.readFile(new URL('../src/lib/tutorialRacePractice.mjs',import.meta.url),'utf8')
  const errors = [...reducer.matchAll(/throw Error\('([^']+)'\)/g)].map(x=>x[1])
  for(const key of [...stateValues,...errors])assert.ok(keys.includes(key),key)
  assert.equal(createPracticeTranslator('de-DE')('Race Plan'),createPracticeTranslator('de')('Race Plan'))
  assert.equal(createPracticeTranslator('sr-Latn-RS')('Race Plan'),createPracticeTranslator('sr-Latn')('Race Plan'))
  assert.equal(createPracticeTranslator('unknown')('Race Plan'),'Race Plan')
  assert.equal(createPracticeTranslator('de')('unexpected internal exception'),createPracticeTranslator('de')('Practice action failed.'))
})

test('practice component uses localized labels while option values stay canonical and preview remains gated', async () => {
  const source=await fs.readFile(new URL('../src/components/tutorial/TutorialRacePractice.tsx',import.meta.url),'utf8')
  for(const match of source.matchAll(/\btr\((["'])(.*?)\1/g))assert.ok(keys.includes(match[2]),match[2])
  assert.equal((source.match(/<option key=\{x\} value=\{x\}>\{tr\(x\)\}<\/option>/g)||[]).length,5)
  assert.match(source,/import\.meta\.env\.DEV \? createPracticeTranslator/)
  assert.match(source,/import\.meta\.env\.DEV && new URLSearchParams/)
  assert.doesNotMatch(source,/>[A-Za-z][^<>{}\n]*</)
})
