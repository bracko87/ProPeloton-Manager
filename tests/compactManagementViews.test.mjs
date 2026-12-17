import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { transformSync } from 'esbuild'
import { renderToStaticMarkup } from 'react-dom/server'
import React from 'react'

const read = p => readFileSync(new URL('../' + p, import.meta.url), 'utf8')
const source = read('src/components/shared/ManagementCompactTable.tsx')
const require = createRequire(import.meta.url)
const compiled = transformSync(source, { loader: 'tsx', format: 'cjs' }).code
const module = { exports: {} }
new Function('require', 'module', 'exports', compiled)(require, module, module.exports)
const { ManagementCompactTable, ManagementViewToggle } = module.exports

test('compact table renders column headers, pagination and only the first 50 rows', () => {
  const rows = Array.from({length: 55}, (_, i) => ({id: String(i), cells: ['Row ' + (i + 1)]}))
  const html = renderToStaticMarkup(React.createElement(ManagementCompactTable, { columns: ['Rider'], rows }))
  assert.match(html, /scope="col"/)
  assert.match(html, />Row 50</)
  assert.doesNotMatch(html, />Row 51</)
  assert.match(html, /1 \/ 2/)
})
test('view toggle exposes its active selection', () => {
  const html = renderToStaticMarkup(React.createElement(ManagementViewToggle, {value: 'compact', onChange() {}}))
  assert.match(html, /aria-pressed="true"/)
  assert.match(html, /aria-pressed="false"/)
})
test('all supported languages contain all compact management labels', () => {
  const en = JSON.parse(read('src/i18n/locales/en/common.json')).compactManagement
  for (const language of ['en','de','es','fr','it','hr','sr-Latn','ru']) {
    const labels = JSON.parse(read('src/i18n/locales/' + language + '/common.json')).compactManagement
    assert.deepEqual(Object.keys(labels).sort(), Object.keys(en).sort(), language)
    for (const label of Object.values(labels)) assert.ok(label.trim())
  }
})
test('training overview uses effective plans while detailed editing and premium checks remain intact', () => {
  const s = read('src/pages/dashboard/Training.tsx')
  assert.match(s, /regularView === 'compact'/)
  assert.match(s, /getEffectiveRegularTraining\(rider\)/)
  assert.match(s, /setCompactEditRiderId\(rider.rider_id\); setRegularView\('detailed'\)/)
  assert.match(s, /isPremium && clubId \? \(\s*<PremiumRiderDevelopmentPanel/)
  assert.match(s, /tutorialMode !== 'steps'/)
})
test('race preparation and stage equipment retain existing selection and capacity guards', () => {
  const s = read('src/pages/dashboard/RacePreparation.tsx')
  assert.match(s, /disabled=\{!canEdit \|\| Boolean\(blockedReason\) \|\| Boolean\(medicalReason\)\}/)
  assert.match(s, /onChange=\{\(\) => toggleRider\(option.rider_id\)\}/)
  assert.match(s, /equipmentSaveDisabled = saveDisabled \|\| capacityConflicts.length > 0/)
  assert.match(s, /equipmentView === 'compact'/)
})
test('transfer and inventory compact views use masked ratings and existing action guards', () => {
  const transfer = read('src/pages/dashboard/transfers/RiderTransferListPage.tsx').split("marketView === 'compact'")[1].split('paginatedUnifiedMarketRows.map((item)')[0]
  assert.match(transfer, /item.overall_label/)
  assert.match(transfer, /disabled=\{item.is_own_item \|\| countdown === expiredLabel \|\| item.is_user_active\}/)
  const inventory = read('src/pages/dashboard/equipment/components/EquipmentInventoryTab.tsx').split("inventoryView === 'compact'")[1].split('groupedItems.map')[0]
  assert.match(inventory, /disabled=\{!canRepair\(item\)\}/)
  assert.match(inventory, /disabled=\{!canRunAction\(item\)\}/)
  assert.match(inventory, /openActionModal\('sell',item\)/)
})
