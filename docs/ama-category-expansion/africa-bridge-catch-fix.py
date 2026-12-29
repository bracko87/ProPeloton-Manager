from pathlib import Path
p=Path(__file__).resolve().parent
engine=p.parent.parent/'src/universal-race-engine'
s=(engine/'runRaceEngine.bridge-candidate.ts').read_text(encoding='utf-8')
a='  const phase4CatchCommitsAt = (km: number, throughIndex: number) =>'
assert s.count(a)==1
s=s.replace(a,'''  const liveCatchRiderIds = (candidate: UniversalRoadPhase4BridgeResult, km: number): string[] => {
    const groups = phase4PreTransitionGroupsAt(km)
    const group = groups.find(g => candidate.lineageId != null && g.physicalLineageId === candidate.lineageId)
    return group ? [...group.riderIds].sort() : []
  }
'''+a)
a='''riderIds: phase4BridgeRiderIdsAtKm(
          candidate,
          candidate.catchKm ?? km,
        ),'''
assert s.count(a)==1
s=s.replace(a,'riderIds: liveCatchRiderIds(candidate, candidate.catchKm ?? km),')
a='''const caughtRiderIds = phase4BridgeRiderIdsAtKm(
        bridgeGroup,
        bridgeGroup.catchKm,
      )'''
assert s.count(a)==1
s=s.replace(a,'const caughtRiderIds = liveCatchRiderIds(bridgeGroup, bridgeGroup.catchKm)')
i=s.index('      eventDefinitions.push({\n        checkpointIdSuffix: `bridge-caught-')
j=s.index('\n    }',i)
block=s[i:j]
assert 'riderIds: [...bridgeGroup.riderIds],\n        teamIds,' in block
s=s[:i]+'      if (caughtRiderIds.length > 0) {\n'+block.replace('riderIds: [...bridgeGroup.riderIds],\n        teamIds,','riderIds: caughtRiderIds,\n        teamIds: caughtTeamIds,')+'\n      }'+s[j:]
(engine/'runRaceEngine.catch-candidate.ts').write_text(s,encoding='utf-8')
for name in ['africa-bridge-transition','africa-selectivity-controlled-bridge-fix']:
 t=(p/(name+'-local.ts')).read_text(encoding='utf-8')
 assert 'runRaceEngine.bridge-candidate.ts' in t
 t=t.replace('runRaceEngine.bridge-candidate.ts','runRaceEngine.catch-candidate.ts')
 (p/(name+'-catch-local.ts')).write_text(t,encoding='utf-8')
print('Live catch membership candidate and test runners generated')
