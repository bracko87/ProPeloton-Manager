from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'windhoek-engine-smoke-candidate.ts').read_text(encoding='utf-8')
s=s[:s.index('const path=process.argv[2]')]
s+="\nfunction createExpandedFieldInput(riderCount = 26): UniversalRaceEngineInput {\n  const base = createValidInput()\n  const ridersPerTeam = 6\n  const teamCount = Math.ceil(riderCount / ridersPerTeam)\n  const teams: UniversalRaceEngineInput['teams'][number][] = []\n  const riders: UniversalRaceEngineInput['riders'][number][] = []\n  const stagePlans: UniversalRaceEngineInput['stagePlans'][number][] = []\n\n  for (let teamIndex = 0; teamIndex < teamCount; teamIndex += 1) {\n    const teamId = `expanded-team-${teamIndex + 1}`\n    const clubId = `expanded-club-${teamIndex + 1}`\n    const acceptedRiderIds: string[] = []\n    const planRiders: UniversalRaceEngineInput['stagePlans'][number]['riders'][number][] = []\n\n    for (\n      let teamRiderIndex = 0;\n      teamRiderIndex < ridersPerTeam;\n      teamRiderIndex += 1\n    ) {\n      const fieldIndex = teamIndex * ridersPerTeam + teamRiderIndex\n      if (fieldIndex >= riderCount) break\n\n      const riderNumber = fieldIndex + 1\n      const riderId = `expanded-rider-${String(riderNumber).padStart(2, '0')}`\n      const overall = 55 + ((fieldIndex * 7) % 36)\n      const roleCycle = [\n        'Leader',\n        'Sprinter',\n        'Climber',\n        'TT',\n        'Breakaway',\n        'Domestique',\n      ] as const\n      const stageRoleCycle = [\n        'team_leader_gc',\n        'sprinter',\n        'climber',\n        'rouleur',\n        'breakaway_rider',\n        'helper_domestique',\n      ] as const\n      const stageRole = stageRoleCycle[teamRiderIndex]\n\n      acceptedRiderIds.push(riderId)\n      riders.push({\n        ...createRider(\n          riderId,\n          `expanded-participant-${riderNumber}`,\n          teamId,\n          overall,\n        ),\n        participatingClubId: clubId,\n        seasonResultPoints: fieldIndex * 9,\n        roleSnapshot: roleCycle[teamRiderIndex],\n        snapshot: {\n          displayName: `Expanded Rider ${String(riderNumber).padStart(2, '0')}`,\n          startNumber: riderNumber,\n        },\n      })\n      planRiders.push({\n        riderId,\n        stageRole,\n        commands: {\n          phase1:\n            stageRole === 'breakaway_rider'\n              ? 'join_breakaway'\n              : 'follow_team_plan',\n          phase2:\n            stageRole === 'breakaway_rider' ? 'attack' : 'follow_team_plan',\n          phase3: 'follow_team_plan',\n          phase4:\n            stageRole === 'sprinter' ? 'final_sprint' : 'follow_team_plan',\n        },\n        equipmentSelection: null,\n        supplySelection: null,\n      })\n    }\n\n    teams.push({\n      participantTeamId: `expanded-participant-team-${teamIndex + 1}`,\n      teamId,\n      clubId,\n      participatingClubId: clubId,\n      ownerClubId: clubId,\n      parentClubId: null,\n      raceTeamEntryId: `expanded-entry-${teamIndex + 1}`,\n      clubType: 'main',\n      acceptedRiderIds,\n      snapshot: {\n        teamName: `Expanded Team ${teamIndex + 1}`,\n        countryCode: 'DE',\n      },\n    })\n    stagePlans.push({\n      teamId,\n      teamTactic: 'balanced',\n      status: 'locked',\n      locked: true,\n      defaulted: false,\n      riders: planRiders,\n      metadata: {},\n    })\n  }\n\n  return {\n    ...base,\n    teams,\n    riders,\n    stagePlans,\n  }\n}\n"
s+="""
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
const data=JSON.parse(readFileSync(process.argv[2],'utf8'))
const profile=data.results.find((x:any)=>x.spacing_m===100)
assert.equal(profile.profilePoints.length,1001)
for(const count of [60,120,180]){
  const base=createExpandedFieldInput(count)
  const input:UniversalRaceEngineInput={...base,stage:{...base.stage,distanceKm:100,elevationGainM:data.reference_ascent_m,terrainType:'hilly',profileType:null,terrainPercentages:{flat:71.5,hilly:28.3,mountain:0.2,cobbled:0},profilePoints:profile.profilePoints},points:base.points.filter(x=>x.pointType==='START'||x.pointType==='FINISH').map(x=>({...x,kmFromStart:x.pointType==='FINISH'?100:0}))}
  const times:number[]=[]
  let hash=''
  for(let i=0;i<3;i++){
    const t=performance.now()
    const result=runRaceEngine(input)
    times.push(performance.now()-t)
    assert.equal(result.validationPassed,true)
    assert.equal(result.terrain.maximumImportantGradient,4.965)
    const h=createHash('sha256').update(JSON.stringify(result)).digest('hex')
    if(i===0)hash=h
    else assert.equal(h,hash)
  }
  console.log(JSON.stringify({riders:count,teams:base.teams.length,validationPassed:true,deterministic:true,durationMs:times,medianMs:[...times].sort((a,b)=>a-b)[1],resultHash:hash,production_status:'NOT_APPROVED'}))
}
"""
(p/'windhoek-large-field-local.ts').write_text(s,encoding='utf-8')
print('Large field runner generated')
