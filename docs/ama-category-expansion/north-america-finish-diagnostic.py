from pathlib import Path
p=Path(__file__).resolve().parent
engine=p.parent.parent/'src/universal-race-engine'
s=(engine/'runRaceEngine.catch-candidate.ts').read_text(encoding='utf-8')
needle='    if (finalTransitionRiderIds.length > 0) {'
assert s.count(needle)==1
s=s.replace(needle,'''    if (finalTransitionRiderIds.length > 0) {
      console.log(JSON.stringify({finishTransitionDiagnostic:true, stageDistanceKm, allTransitionsAreFrontCaughtByPeloton, transitions:finalTransitionRiderIds.map(riderId=>({riderId,from:beforeCodes.get(riderId),to:finalCodes.get(riderId)})), before:preFinishPublishedDefinition.groups, after:finalGroups}))''')
(engine/'runRaceEngine.finish-diagnostic.ts').write_text(s,encoding='utf-8')
r=(p/'north-america-withdrawal-catch-local.ts').read_text(encoding='utf-8')
assert 'runRaceEngine.catch-candidate.ts' in r
(p/'north-america-finish-diagnostic-local.ts').write_text(r.replace('runRaceEngine.catch-candidate.ts','runRaceEngine.finish-diagnostic.ts'),encoding='utf-8')
print('Diagnostic runner generated; validation unchanged')
