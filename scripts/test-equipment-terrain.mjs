import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import { transform } from 'esbuild'

const source = await readFile(new URL('../src/pages/dashboard/equipment/equipmentTerrain.ts', import.meta.url), 'utf8')
const { code } = await transform(source, { loader: 'ts', format: 'esm' })
const { equipmentTerrainRoles, getEquipmentTerrainRole, getEquipmentTerrainStyle } =
  await import('data:text/javascript;base64,' + Buffer.from(code).toString('base64'))

for (const role of equipmentTerrainRoles) {
  assert.equal(getEquipmentTerrainRole({ metadata: { terrain_role: role } }), role)
  assert.equal(getEquipmentTerrainRole({ metadata: { market_role: role } }), role)
  assert.equal(getEquipmentTerrainRole({ terrain_role: role }), role)
  assert.ok(getEquipmentTerrainStyle({ terrain_role: role })?.backgroundColor)
}
assert.equal(getEquipmentTerrainRole({ metadata: { terrain_role: 'All-Round' }, effects: { flat_bonus_pct: 9 } }), 'all_round')
assert.equal(getEquipmentTerrainRole({ metadata: { terrain_role: 'Aero / Flat' } }), 'aero_flat')
assert.equal(getEquipmentTerrainRole({ metadata: { terrain_role: 'Time Trial' } }), 'time_trial')
assert.equal(getEquipmentTerrainRole({ metadata: { terrain_role: 'unknown', market_role: 'climbing' } }), 'climbing')
assert.equal(getEquipmentTerrainRole({ terrain_role: 'general', metadata: { terrain_role: 'aero_flat' } }), 'general')
assert.equal(getEquipmentTerrainRole({ effects: { flat_bonus_pct: 99 } }), 'general')
assert.equal(getEquipmentTerrainRole(null), 'general')
assert.equal(new Set(equipmentTerrainRoles.map(role => getEquipmentTerrainStyle({ terrain_role: role }).backgroundColor)).size, equipmentTerrainRoles.length)
assert.equal(getEquipmentTerrainStyle(null), undefined)
console.log('PASS: equipment terrain roles and color palette')
