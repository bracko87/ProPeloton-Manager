import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs/promises'
import { TUTORIAL_PREVIEW_TRANSLATIONS as translations, applyCalendarRouteTranslations, applyTutorialPreviewTranslations } from '../src/i18n/tutorialPreviewTranslations.mjs'

const supported = ['en','sr-Latn','de','hr','es','it','fr','ru']
const keys = Object.keys(translations.en)
test('all supported languages cover every changed preview tutorial string', () => {
  assert.deepEqual(Object.keys(translations).sort(), [...supported].sort())
  assert.equal(keys.length, 21)
  for (const language of supported) {
    assert.deepEqual(Object.keys(translations[language]).sort(), [...keys].sort())
    for (const key of keys) {
      assert.ok(translations[language][key].trim(), language + ': ' + key)
      if (language !== 'en') assert.notEqual(translations[language][key], translations.en[key], language + ': ' + key)
    }
    const rewards = translations[language]['menu.voteForUs.body']
    for (const amount of ['3','4','7','45','30','10','UTC','Coins']) assert.ok(rewards.includes(amount), language + ': ' + amount)
  }
})
test('preview translations overlay existing resources without changing unrelated keys', async () => {
  const resources = {}
  for (const lang of supported) {
    resources[lang] = {
      tutorials: JSON.parse(await fs.readFile(new URL('../src/i18n/locales/' + lang + '/tutorials.json', import.meta.url), 'utf8')),
      manual: { protected: true },
    }
  }
  const original = structuredClone(resources)
  const expected = structuredClone(original)
  for (const lang of supported) {
    for (const [key, value] of Object.entries(translations[lang])) {
      const parts = key.split('.')
      const leaf = parts.pop()
      let target = expected[lang].tutorials
      for (const part of parts) target = target[part] ??= {}
      target[leaf] = value
    }
  }
  applyTutorialPreviewTranslations(resources)
  assert.deepEqual(resources, expected)
  for (const lang of supported) {
    assert.deepEqual(resources[lang].tutorials.overview.welcome, original[lang].tutorials.overview.welcome)
    assert.deepEqual(resources[lang].manual, original[lang].manual)
  }
})
test('preview is applied before i18n initialization but never to production', async () => {
  const source = await fs.readFile(new URL('../src/i18n/index.ts', import.meta.url), 'utf8')
  assert.match(source, /if \(import\.meta\.env\.DEV\) applyTutorialPreviewTranslations\(resources\)/)
  assert.ok(source.indexOf('applyTutorialPreviewTranslations(resources)') < source.indexOf('.init({'))
})
test('canonical English literals remain synchronized with the tutorial code', async () => {
  const files = await Promise.all(['src/lib/tutorials.ts','src/pages/dashboard/Squad.tsx','src/pages/dashboard/CalendarPage.tsx','src/pages/dashboard/Infrastructure.tsx'].map(p => fs.readFile(new URL('../' + p, import.meta.url), 'utf8')))
  const source = files.join('\n').replaceAll('\\n', '\n')
  for (const value of Object.values(translations.en)) assert.ok(source.includes(value), value)
})

test('production route labels lead to Calendar and Team Ranking in all languages', async () => {
  for (const lang of supported) {
    const tutorials = JSON.parse(await fs.readFile(new URL('../src/i18n/locales/' + lang + '/tutorials.json', import.meta.url), 'utf8'))
    applyCalendarRouteTranslations({[lang]: {tutorials}})
    assert.equal(tutorials.squad.staff.primary, translations[lang]['squad.staff.primary'])
    assert.equal(tutorials.facilities.assets.primary, translations[lang]['facilities.assets.primary'])
  }
})
