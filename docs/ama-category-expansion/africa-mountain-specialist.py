from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-mountain-role-local.ts').read_text(encoding='utf-8')
a='const result=runRaceEngine(input)'
assert s.count(a)==1
s=s.replace(a,'''if(!['NEW-004-S1','NEW-035-S2','NEW-078-S1'].some(k=>key.startsWith(k))) continue
 for(const r of input.riders){
 const role=r.roleSnapshot
 Object.assign(r,{overall:75,sprint:75,climbing:75,timeTrial:75,flat:75,endurance:75,recovery:75,resistance:75,raceIQ:75,teamwork:75,seasonResultPoints:0})
 if(role==='Climber') Object.assign(r,{climbing:90,sprint:60})
 if(role==='Sprinter') Object.assign(r,{climbing:60,sprint:90})
 }
 for(const plan of input.stagePlans){
 Object.assign(plan,{teamTactic:'balanced'})
 for(const r of plan.riders) Object.assign(r,{stageRole:'helper_domestique',commands:{phase1:'follow_team_plan',phase2:'follow_team_plan',phase3:'follow_team_plan',phase4:'follow_team_plan'}})
 }
 '''+a)
# Preserve original loop count and summary assertions by not skipping cases.
s=s.replace("if(!['NEW-004-S1','NEW-035-S2','NEW-078-S1'].some(k=>key.startsWith(k))) continue\n ","")
(p/'africa-mountain-specialist-local.ts').write_text(s,encoding='utf-8')
print('Controlled specialist runner generated')
