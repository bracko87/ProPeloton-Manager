import assert from 'node:assert/strict'
import { build } from 'esbuild'
import { pathToFileURL } from 'node:url'
import { mkdtemp, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
const dir = await mkdtemp(join(tmpdir(), 'ppm-compact-'))
try {
  const out = join(dir, 'adapter.mjs')
  await build({entryPoints:['src/universal-race-engine/buildProductionRaceInput.ts'],bundle:true,platform:'node',format:'esm',outfile:out})
  const {restoreCompactEquipmentEffects: restore} = await import(pathToFileURL(out).href)
  const rider = {riderId:'r1',teamId:'t1',preparationModifiers:null}
  const input = {stage:{stageFormat:'road'},riders:[rider]}
  const row = {rider_id:'r1',team_id:'t1',preparation_applied:false,equipment_fatigue_reduction_pct:5,equipment_condition_factor:0.8,mechanical_incident_risk_multiplier:0.9,mechanical_time_loss_multiplier:0.9}
  const apply = (r, i=input) => restore(i,{riderModifiers:[r]})
  const result = apply(row)
  const m = result.riders[0].preparationModifiers
  assert.equal(m.postStageFatigueMultiplier,0.95)
  assert.equal(m.equipmentConditionPercent,80)
  assert.equal(m.mechanicalIncidentRiskMultiplier,0.9)
  assert.equal(m.mechanicalTimeLossMultiplier,0.9)
  assert.equal(m.performanceBonusPoints,0)
  assert.equal(m.supplyStagePerformancePct,0)
  assert.equal(input.riders[0].preparationModifiers,null)
  assert.deepEqual(apply(row,result),result)
  assert.equal(apply({...row,team_id:'other'}).riders[0],rider)
  assert.equal(apply({rider_id:'r1',preparation_applied:false,equipment_condition_factor:'',mechanical_incident_risk_multiplier:null}).riders[0],rider)
  assert.equal(apply({...row,preparation_applied:true}).riders[0],rider)
  console.log('PASS compact equipment restoration, neutral defaults, team isolation, snapshot preservation and idempotence')
} finally { await rm(dir,{recursive:true,force:true}) }
