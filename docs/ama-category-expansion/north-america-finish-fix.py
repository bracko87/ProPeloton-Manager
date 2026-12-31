from pathlib import Path
p=Path(__file__).resolve().parent
engine=p.parent.parent/'src/universal-race-engine'
s=(engine/'runRaceEngine.catch-candidate.ts').read_text(encoding='utf-8')
start=s.index('    const allTransitionsAreFrontCaughtByPeloton =')
end=s.index('\n  }\n\n  const definitions =',start)
old=s[start:end]
assert "checkpointIdSuffix: 'finish-group-transition'" in old
new="""    const frontCaughtRiderIds = finalTransitionRiderIds.filter(
      riderId => beforeCodes.get(riderId)?.startsWith('F') === true &&
        finalCodes.get(riderId) === 'P',
    )
    const frontCaughtSet = new Set(frontCaughtRiderIds)
    const otherTransitionRiderIds = finalTransitionRiderIds.filter(
      riderId => !frontCaughtSet.has(riderId),
    )
    const publishFinishTransition = (riderIds: string[], isCatch: boolean, mixed: boolean) => {
      if (riderIds.length === 0) return
      eventDefinitions.push({
        checkpointIdSuffix: mixed && isCatch ? 'finish-group-catch' : 'finish-group-transition',
        checkpointKind: 'event',
        phase: 4,
        kmFromStart: stageDistanceKm,
        sortOrder: mixed && isCatch ? 989 : 990,
        groups: finalGroups,
        energyByRiderId: phase4EnergyByRiderId,
        eventType: isCatch ? 'catch' : 'group_split',
        title: isCatch ? 'Front group caught on the line' : 'Final gaps open on the line',
        description: `${replayRiderSubject(riderIds)} ${riderIds.length === 1 ? 'changes' : 'change'} physical finishing group as the final gaps are established.`,
        riderIds,
        teamIds: Array.from(new Set(riderIds.map(riderId => riderById.get(riderId)?.teamId).filter((teamId): teamId is string => Boolean(teamId)))).sort(),
      })
    }
    const mixedFinishTransitions = frontCaughtRiderIds.length > 0 && otherTransitionRiderIds.length > 0
    publishFinishTransition(frontCaughtRiderIds, true, mixedFinishTransitions)
    publishFinishTransition(otherTransitionRiderIds, false, mixedFinishTransitions)"""
s=s[:start]+new+s[end:]
(engine/'runRaceEngine.finish-candidate.ts').write_text(s,encoding='utf-8')
for source,target in [('north-america-withdrawal-catch-local.ts','north-america-finish-withdrawal-local.ts'),('north-america-tour-classification-local.ts','north-america-finish-classification-local.ts')]:
 r=(p/source).read_text(encoding='utf-8')
 old='runRaceEngine.catch-candidate.ts' if 'withdrawal' in source else 'runRaceEngine.gradient-candidate.ts'
 assert old in r
 (p/target).write_text(r.replace(old,'runRaceEngine.finish-candidate.ts'),encoding='utf-8')
print('Finish candidate and regression runners generated; validator unchanged')
