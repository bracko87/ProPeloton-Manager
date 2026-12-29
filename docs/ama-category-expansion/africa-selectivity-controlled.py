from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-selectivity-local.ts').read_text(encoding='utf-8')
assert 'for(const s of stages){' in s
s=s.replace('for(const s of stages){',"""const selected=stages.filter((s:any)=>['NEW-004-S1','NEW-012-S1','NEW-014-S1','NEW-035-S2','NEW-078-S1','NEW-111-S1'].includes(s.race_id+'-S'+s.stage))
assert.equal(selected.length,6)
for(const s of selected) for(const variant of ['baseline','sprint_control','mixed_attack','summit_probe']){
 if(variant==='summit_probe' && !(s.terrain_intent==='mountain' && s.finish_characteristic==='uphill'))continue""")
s=s.replace("const key=s.race_id+'-S'+s.stage","const key=s.race_id+'-S'+s.stage+':'+variant")
s=s.replace('const base=createExpandedFieldInput(60)',"""const base=createExpandedFieldInput(60)
 const plans=base.stagePlans.map((plan,i)=>variant==='sprint_control'?({...plan,teamTactic:'sprint_control' as const,riders:plan.riders.map(r=>({...r,commands:{...r.commands,phase1:'follow_team_plan' as const,phase2:'follow_team_plan' as const}}))}):variant==='mixed_attack'?({...plan,teamTactic:i%2===0?'aggressive' as const:'balanced' as const,riders:plan.riders.map(r=>({...r,commands:{...r.commands,phase3:r.stageRole==='climber'?'attack' as const:r.commands.phase3}}))}):plan)""")
s=s.replace('...base,stage:{','...base,stagePlans:plans,stage:{')
s=s.replace("finishType:s.finish_characteristic==='uphill'?'uphill_finish':'flat_finish',summitFinish:false","finishType:variant==='summit_probe'?'summit_finish':s.finish_characteristic==='uphill'?'uphill_finish':'flat_finish',summitFinish:variant==='summit_probe'")
assert 'stagePlans:plans' in s and "summitFinish:variant==='summit_probe'" in s
(p/'africa-selectivity-controlled-local.ts').write_text(s,encoding='utf-8')
print('19 controlled cases generated; summit probe is diagnostic only')
