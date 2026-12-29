from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-selectivity-controlled-local.ts').read_text(encoding='utf-8')
a="for(const s of selected) for(const variant of ['baseline','sprint_control','mixed_attack','summit_probe']){"
assert a in s
s=s.replace(a,"for(const s of selected.filter((s:any)=>['NEW-012-S1','NEW-035-S2'].includes(s.race_id+'-S'+s.stage))) for(const variant of ['mixed_attack']){")
assert 'runRaceEngine.gradient-candidate.ts' in s
for name,source in [('candidate',s),('original',s.replace('runRaceEngine.gradient-candidate.ts','runRaceEngine.ts'))]:
    (p/f'africa-bridge-{name}-local.ts').write_text(source,encoding='utf-8')
print('Two identical-input comparison runners generated; failures remain visible')
