from pathlib import Path
p=Path(__file__).resolve().parent
engine=p.parent.parent/'src'/'universal-race-engine'
source=(engine/'runRaceEngine.gradient-candidate.ts').read_text(encoding='utf-8')
start=source.index('    if (bridgeGroup.carriedFromPreviousPhase) {\n      eventDefinitions.push({')
end=source.index('    } else {',start)
old=source[start:end]
assert 'checkpointIdSuffix: `bridge-carried-' in old
new=old.replace('      eventDefinitions.push({', '''      const carriedGroups = groupsAtKm(bridgeGroup.launchKm)
      const carriedGroup = carriedGroups.find(group =>
        bridgeGroup.lineageId != null &&
        group.physicalLineageId === bridgeGroup.lineageId)
      if (carriedGroup && carriedGroup.riderIds.length > 0) {
      const carriedRiderIds = [...carriedGroup.riderIds].sort()
      const carriedTeamIds = Array.from(new Set(carriedRiderIds
        .map(riderId => riderById.get(riderId)?.teamId)
        .filter((teamId): teamId is string => Boolean(teamId)))).sort()
      eventDefinitions.push({''').replace('groups: groupsAtKm(bridgeGroup.launchKm),','groups: carriedGroups,').replace('riderIds: [...bridgeGroup.riderIds],\n        teamIds,','riderIds: carriedRiderIds,\n        teamIds: carriedTeamIds,')
new+='      }\n'
assert old!=new
(engine/'runRaceEngine.bridge-candidate.ts').write_text(source[:start]+new+source[end:],encoding='utf-8')
for name in ['africa-bridge-candidate','africa-selectivity-controlled']:
    runner=(p/(name+'-local.ts')).read_text(encoding='utf-8')
    assert 'runRaceEngine.gradient-candidate.ts' in runner
    (p/(name+'-bridge-fix-local.ts')).write_text(runner.replace('runRaceEngine.gradient-candidate.ts','runRaceEngine.bridge-candidate.ts'),encoding='utf-8')
print('Isolated bridge event candidate and two regression runners generated; validator unchanged')
