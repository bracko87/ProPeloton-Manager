// Server-side only. Never expose the source snapshot to clients.
const rows = value => Array.isArray(value) ? value : [];
const scalar = value => typeof value === 'string' || typeof value === 'boolean' || (typeof value === 'number' && Number.isFinite(value)) ? value : null;
const pick = (obj, keys) => Object.fromEntries(keys.map(k => [k, scalar(obj?.[k])]));
export function extractTeamEvidence({teamId, summary, results, incidentRows}) {
  if (typeof teamId !== 'string' || !teamId) throw new Error('team_required');
  const own = rows(results).filter(r => r?.team_id === teamId && typeof r.rider_id === 'string');
  if (!own.length) throw new Error('participation_required');
  const ids = new Set(own.map(r => r.rider_id));
  const u = summary?.output_snapshot?.universalResult;
  const riderRows = source => rows(source).filter(r => r?.teamId === teamId && ids.has(r.riderId));
  const commands = riderRows(u?.roadCommandResolution?.riders).map(r => ({
    ...pick(r,['riderId','stageRole','eligibleToStart']),
    phases: rows(r.phases).map(p => ({
      ...pick(p,['phaseNumber','phaseKey','savedCommand','resolvedCommand','resolvedSource','behaviour']),
      effect: pick(p.commandEffect,['modelVersion','effectTiming','performanceModifier','baseEffortMultiplier','roleAdjustedEffortMultiplier'])
    }))
  }));
  const recovery = riderRows(u?.postStageUpdate?.riderUpdates).map(r => pick(r,['riderId','startEnergy','finishEnergy','energySpent','fatigueBefore','fatigueAfterStage','appliedFatigueGain','estimatedDaysToFullRecovery','breakawayExposureKm','incidentCount']));
  const resources = rows(u?.phase9Modifiers?.teams).filter(t => t?.teamId === teamId).map(t => pick(t.sources,['assetSupportPoints','staffSupportPoints','supplySupportPoints','shortagePenaltyPoints','supplyEnergySavingPct','supplyEnergyPenaltyPct','supplyFatiguePenaltyPct','supplyFatigueReductionPct','supplyRecoveryBonusPoints','equipmentPerformanceBonusPoints','equipmentSuitabilityBonusPoints']));
  const suitability = riderRows(u?.riderSuitability).map(r=>pick(r,['riderId','stageRole','readinessScore','stageSkillScore','suitabilityScore','eligibleToStart']));
  const phaseKeys = ['phase1Opening','phase2Development','phase3Decisive','phase4Finish'];
  const membership = (phase,key,id) => Array.isArray(phase?.[key]) ? phase[key].includes(id) : null;
  const events = phaseKeys.flatMap((key,i) => {
    const phase=u?.roadRaceResolution?.[key];
    if (!phase || typeof phase !== 'object') return [];
    return [...ids].map(riderId=>({riderId,phaseNumber:i+1,successfulAttack:membership(phase,'successfulAttackRiderIds',riderId),openingBreakaway:membership(phase,'breakawayRiderIds',riderId),breakawayAtEnd:membership(phase,'breakawayRiderIdsAtEnd',riderId)}));
  });
  const attackAttempts = phaseKeys.flatMap((key,i)=>riderRows(u?.roadRaceResolution?.[key]?.attackAttempts).map(r=>({...pick(r,['riderId','attemptKm','attackSucceeded','attackEnergyCost','energyBeforeAttempt','energyAfterAttempt','effectiveTerrainType']),phaseNumber:i+1})));
  const phaseEnergy = phaseKeys.flatMap((key,i)=>riderRows(u?.roadRaceResolution?.[key]?.riderEnergy).map(r=>({...pick(r,['riderId','command','startEnergy','energyAfterPhase','supportWorkScore','objectiveEnergyCost','totalPhaseEnergyCost','baselinePhaseEnergyCost','protectionReceivedScore']),phaseNumber:i+1})));
  const incidents = rows(incidentRows).filter(r=>r?.team_id===teamId && ids.has(r.rider_id)).map(r=>pick(r,['rider_id','incident_type','incident_severity','km_marker','phase_number','terrain_type','time_loss_seconds','caused_dnf']));
  return {attackAttempts,phaseEnergy,incidents,incidentEvidenceAvailable:Array.isArray(incidentRows),suitability,events,version:1,teamId,engine:pick(summary,['engineKey','engineVersion']),results:own.map(r=>pick(r,['rider_id','rider_name_snapshot','rank','status','elapsed_seconds','gap_seconds','finish_points','sprint_points','mountain_points'])),commands,recovery,resources,coverage:{commands:commands.length,recovery:recovery.length,resources:resources.length,participants:ids.size}};
}
