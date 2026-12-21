import {normalizeWorkerStep9} from './normalize.mjs'
import assert from 'node:assert/strict'

// Mirrors the individual Safe Resume calculations on the saved input.
// Run the strict check before normalization, since step 9 adds commentary.
export function simulate(c,input,sourceInput,roles,details=false) {
  const readiness=c.calculateAllRiderReadiness(input.riders);
  const classification=c.classifyStage(input.stage);
  const difficulty=c.calculateDifficulty(input,c.analyzeTerrain(input.stage));
  const suitability=c.calculateRiderSuitabilityScores(input,readiness,c.calculateStageSkillModel(input.stage));
  const commands=c.buildRoadCommandResolution(input,readiness);
  const p1=c.resolveRoadPhase1Opening(input,readiness,commands);
  const p2=c.resolveRoadPhase2Development(input,readiness,suitability,commands,p1);
  const p3=c.resolveRoadPhase3Decisive(input,readiness,suitability,commands,p2);
  const road=c.resolveRoadPhase4Finish(input,readiness,suitability,commands,p3);
  const plan=c.buildUniversalIntermediatePointPlan(input,commands,road);
  const battles=c.buildUniversalIntermediatePointBattles(input,readiness,road,plan);
  const finalization=c.buildUniversalIntermediatePointFinalization(input,readiness,commands,plan,battles);
  const grouping=c.buildUniversalPhase5GroupingSummary(input,difficulty,readiness,suitability,road);
  const finish=c.resolveUniversalFinishResolution({input,stageClassification:classification,riderReadiness:readiness,riderSuitability:suitability,roadCommandResolution:commands,roadRaceResolution:road,groupAndTimeResolution:grouping});
  const replay=c.buildUniversalReplayTimeline(input,readiness,commands,road,battles,finalization,grouping,finish,groupsAtKm=>{const p=c.buildUniversalIntermediatePointPlan(input,commands,road,groupsAtKm);const b=c.buildUniversalIntermediatePointBattles(input,readiness,road,p);return {battles:b,finalization:c.buildUniversalIntermediatePointFinalization(input,readiness,commands,p,b)};});
  const phase9=c.buildUniversalPhase9ModifierSummary(sourceInput);
  const incidents=c.resolveUniversalPhase10Incidents({input,sourceInput,phase9,riderReadiness:readiness,roadCommandResolution:commands,baseFinishResolution:finish,baseReplayTimeline:replay});
  const correctedBattles=c.reconcileFinishLineIntermediatePointBattlesV1(input,battles,incidents.finishResolution);
  const correctedFinalization=c.buildUniversalIntermediatePointFinalization(input,readiness,commands,plan,correctedBattles);
  const finalReplay=c.reconcileReplayTimelineIntermediatePointsV1(incidents.replayTimeline,correctedFinalization);
  function sync(){
    const check=c.buildUniversalReplaySynchronizationSummary(
      input,readiness,commands,correctedFinalization,grouping,
      incidents.finishResolution,incidents.summary,finalReplay,road)
    return {pass:check.synchronized===true,
      issues:[...new Set(check.issues.map(x=>String(x).split(':')[0]))]}
  }
  const raw=sync()
  normalizeWorkerStep9(finalReplay,commands,incidents.summary,input)
  const normalized=sync()
  const byId=new Map(input.riders.map(r=>[r.riderId,r]))
  const climbs=road.phase4Finish.profileClimbSelections
  const rows=incidents.finishResolution.classification.map(x=>{
    const r=byId.get(x.riderId)
    const context=finish.riderContexts.find(t=>t.riderId===x.riderId)
    const extra=details?{id:x.riderId,group:context?.physicalGroupOrder??null,
      start:readiness.find(t=>t.riderId===x.riderId)?.fatigueBalance.startEnergy??null}:{}
    return {...extra,rank:x.rank,name:r.snapshot.displayName,role:roles.get(x.riderId),
      climbing:r.climbing,sprint:r.sprint,status:x.status,gap:x.gapSeconds,
      energy:climbs.map(s=>s.riders.find(t=>t.riderId===x.riderId)?.energyAtSummit??null),
      finishEnergy:context?.remainingEnergy??null}
  })
  assert.equal(rows.length,input.riders.length)
  assert.equal(new Set(incidents.finishResolution.classification.map(x=>x.riderId)).size,rows.length)
  const finishers=rows.filter(x=>x.status==='finished').sort((a,b)=>a.rank-b.rank)
  assert.equal(finishers[0].rank,1)
  assert.equal(finishers[0].gap,0)
  assert.ok(finishers.every(x=>Number.isFinite(x.gap)&&x.gap>=0))
  return {raw,normalized,checkpoints:finalReplay.checkpoints.length,
    zeroGap:finishers.filter(x=>x.gap===0).length,
    summitKm:climbs.map(x=>x.kmEnd),top20:finishers.slice(0,20),rows}
}
