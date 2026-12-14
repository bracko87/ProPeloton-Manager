// Full sporting-engine chain. No production calls; previous-stage fatigue is
// passed into the next engine calculation using the candidate SQL mirror.
import {describe,it,expect} from 'vitest'
import {runRaceEngine,PPM_UNIVERSAL_RACE_ENGINE_KEY,PPM_UNIVERSAL_RACE_ENGINE_VERSION,type UniversalRaceEngineInput} from './runRaceEngine.ts'
import {raceNight,restNight} from '../lib/server/fatigueLongTourCalibration.mjs'
function createValidInput(): UniversalRaceEngineInput {
  return {
    engine: {
      engineKey: PPM_UNIVERSAL_RACE_ENGINE_KEY,
      engineVersion: PPM_UNIVERSAL_RACE_ENGINE_VERSION,
      deterministicSeed: 'race-1:stage-1:v1',
    },
    race: {
      raceId: 'race-1',
      raceType: 'one_day',
      stageCount: 1,
    },
    stage: {
      raceId: 'race-1',
      stageId: 'stage-1',
      stageNumber: 1,
      stageFormat: 'road_race',
      terrainType: 'flat',
      profileType: 'sprinter',
      finishType: 'flat_finish',
      distanceKm: 120,
      elevationGainM: 500,
      summitFinish: false,
      terrainPercentages: {
        flat: 80,
        hilly: 15,
        mountain: 5,
        cobbled: 0,
      },
      profilePoints: [
        { km: 0, elevationM: 10 },
        { km: 60, elevationM: 120 },
        { km: 120, elevationM: 15 },
      ],
    },
    points: [
      {
        pointId: 'point-start',
        stageId: 'stage-1',
        pointType: 'START',
        kmFromStart: 0,
        name: 'Start',
        komCategory: null,
        pointsScheme: [],
        timeBonusSeconds: [],
        isFinishPoint: false,
        sortOrder: 0,
        metadata: {},
      },
      {
        pointId: 'point-sprint',
        stageId: 'stage-1',
        pointType: 'INTERMEDIATE_SPRINT',
        kmFromStart: 60,
        name: 'Intermediate sprint',
        komCategory: null,
        pointsScheme: [20, 17, 15],
        timeBonusSeconds: [3, 2, 1],
        isFinishPoint: false,
        sortOrder: 1,
        metadata: {},
      },
      {
        pointId: 'point-kom',
        stageId: 'stage-1',
        pointType: 'KOM',
        kmFromStart: 90,
        name: 'Category 3 climb',
        komCategory: '3',
        pointsScheme: [5, 3, 2, 1],
        timeBonusSeconds: [],
        isFinishPoint: false,
        sortOrder: 2,
        metadata: {},
      },
      {
        pointId: 'point-finish',
        stageId: 'stage-1',
        pointType: 'FINISH',
        kmFromStart: 120,
        name: 'Finish',
        komCategory: null,
        pointsScheme: [50, 35, 30],
        timeBonusSeconds: [10, 6, 4],
        isFinishPoint: true,
        sortOrder: 3,
        metadata: {},
      },
    ],
    teams: [
      {
        participantTeamId: 'participant-team-a',
        teamId: 'team-a',
        clubId: 'club-a',
        participatingClubId: 'club-a',
        ownerClubId: 'club-a',
        parentClubId: null,
        raceTeamEntryId: 'entry-a',
        clubType: 'main',
        acceptedRiderIds: ['rider-1', 'rider-2'],
        snapshot: {
          teamName: 'Team A',
          countryCode: 'DE',
        },
      },
      {
        participantTeamId: 'participant-team-b',
        teamId: 'team-b',
        clubId: 'club-b',
        participatingClubId: 'club-b',
        ownerClubId: 'club-b',
        parentClubId: null,
        raceTeamEntryId: 'entry-b',
        clubType: 'main',
        acceptedRiderIds: ['rider-3', 'rider-4'],
        snapshot: {
          teamName: 'Team B',
          countryCode: 'FR',
        },
      },
    ],
    riders: [
      createRider('rider-1', 'participant-rider-1', 'team-a', 80),
      createRider('rider-2', 'participant-rider-2', 'team-a', 70),
      createRider('rider-3', 'participant-rider-3', 'team-b', 75),
      createRider('rider-4', 'participant-rider-4', 'team-b', 65),
    ],
    stagePlans: [
      {
        teamId: 'team-a',
        teamTactic: 'balanced',
        status: 'locked',
        locked: true,
        defaulted: false,
        riders: [
          {
            riderId: 'rider-1',
            stageRole: 'team_leader_gc',
            commands: {
              phase1: 'stay_near_front',
              phase2: 'protect_leader',
              phase3: 'conserve_energy',
              phase4: 'final_sprint',
            },
            equipmentSelection: null,
            supplySelection: null,
          },
          {
            riderId: 'rider-2',
            stageRole: 'helper_domestique',
            commands: {
              phase1: 'follow_team_plan',
              phase2: 'control_tempo',
              phase3: 'chase_breakaway',
              phase4: 'lead_out_rider',
            },
            equipmentSelection: null,
            supplySelection: null,
          },
        ],
        metadata: {},
      },
      {
        teamId: 'team-b',
        teamTactic: 'aggressive',
        status: 'locked',
        locked: true,
        defaulted: false,
        riders: [
          {
            riderId: 'rider-3',
            stageRole: 'breakaway_rider',
            commands: {
              phase1: 'join_breakaway',
              phase2: 'attack',
              phase3: 'fight_sprint_points',
              phase4: 'fight_sprint_points',
            },
            equipmentSelection: null,
            supplySelection: null,
          },
          {
            riderId: 'rider-4',
            stageRole: 'free_role',
            commands: {
              phase1: 'avoid_risks',
              phase2: 'follow_team_plan',
              phase3: 'fight_kom_points',
              phase4: 'avoid_risks',
            },
            equipmentSelection: null,
            supplySelection: null,
          },
        ],
        metadata: {},
      },
    ],
    weather: {
      condition: 'clear',
      temperatureC: 22,
      windKmh: 12,
      precipitationMm: 0,
      rainProbabilityPct: 10,
      cancelled: false,
      cancellationReason: null,
      source: 'test',
      snapshot: {},
    },
    preparation: {
      equipment: {},
      staff: {},
      assets: {},
      raceSupplies: {},
      standardizedBonuses: {},
    },
  }
}


function createRider(
  riderId: string,
  participantRiderId: string,
  teamId: string,
  overall: number,
) {
  return {
    participantRiderId,
    riderId,
    teamId,
    participatingClubId: teamId === 'team-a' ? 'club-a' : 'club-b',
    sprint: overall,
    climbing: overall,
    timeTrial: overall,
    flat: overall,
    endurance: overall,
    recovery: overall,
    resistance: overall,
    raceIQ: overall,
    teamwork: overall,
    overall,
    morale: 75,
    fatigueBeforeStage: 10,
    raceSharpness: 70,
    startStamina: 90,
    recentFormScore: 0,
    availabilityStatus: 'fit' as const,
    unavailableUntil: null,
    unavailableReason: null,
    startStatus: 'starter' as const,
    healthSnapshot: null,
    snapshot: {
      displayName: riderId,
    },
  }
}


function createExpandedFieldInput(riderCount = 26): UniversalRaceEngineInput {
  const base = createValidInput()
  const ridersPerTeam = 6
  const teamCount = Math.ceil(riderCount / ridersPerTeam)
  const teams: UniversalRaceEngineInput['teams'][number][] = []
  const riders: UniversalRaceEngineInput['riders'][number][] = []
  const stagePlans: UniversalRaceEngineInput['stagePlans'][number][] = []

  for (let teamIndex = 0; teamIndex < teamCount; teamIndex += 1) {
    const teamId = `expanded-team-${teamIndex + 1}`
    const clubId = `expanded-club-${teamIndex + 1}`
    const acceptedRiderIds: string[] = []
    const planRiders: UniversalRaceEngineInput['stagePlans'][number]['riders'][number][] = []

    for (
      let teamRiderIndex = 0;
      teamRiderIndex < ridersPerTeam;
      teamRiderIndex += 1
    ) {
      const fieldIndex = teamIndex * ridersPerTeam + teamRiderIndex
      if (fieldIndex >= riderCount) break

      const riderNumber = fieldIndex + 1
      const riderId = `expanded-rider-${String(riderNumber).padStart(2, '0')}`
      const overall = 55 + ((fieldIndex * 7) % 36)
      const roleCycle = [
        'Leader',
        'Sprinter',
        'Climber',
        'TT',
        'Breakaway',
        'Domestique',
      ] as const
      const stageRoleCycle = [
        'team_leader_gc',
        'sprinter',
        'climber',
        'rouleur',
        'breakaway_rider',
        'helper_domestique',
      ] as const
      const stageRole = stageRoleCycle[teamRiderIndex]

      acceptedRiderIds.push(riderId)
      riders.push({
        ...createRider(
          riderId,
          `expanded-participant-${riderNumber}`,
          teamId,
          overall,
        ),
        participatingClubId: clubId,
        seasonResultPoints: fieldIndex * 9,
        roleSnapshot: roleCycle[teamRiderIndex],
        snapshot: {
          displayName: `Expanded Rider ${String(riderNumber).padStart(2, '0')}`,
          startNumber: riderNumber,
        },
      })
      planRiders.push({
        riderId,
        stageRole,
        commands: {
          phase1:
            stageRole === 'breakaway_rider'
              ? 'join_breakaway'
              : 'follow_team_plan',
          phase2:
            stageRole === 'breakaway_rider' ? 'attack' : 'follow_team_plan',
          phase3: 'follow_team_plan',
          phase4:
            stageRole === 'sprinter' ? 'final_sprint' : 'follow_team_plan',
        },
        equipmentSelection: null,
        supplySelection: null,
      })
    }

    teams.push({
      participantTeamId: `expanded-participant-team-${teamIndex + 1}`,
      teamId,
      clubId,
      participatingClubId: clubId,
      ownerClubId: clubId,
      parentClubId: null,
      raceTeamEntryId: `expanded-entry-${teamIndex + 1}`,
      clubType: 'main',
      acceptedRiderIds,
      snapshot: {
        teamName: `Expanded Team ${teamIndex + 1}`,
        countryCode: 'DE',
      },
    })
    stagePlans.push({
      teamId,
      teamTactic: 'balanced',
      status: 'locked',
      locked: true,
      defaulted: false,
      riders: planRiders,
      metadata: {},
    })
  }

  return {
    ...base,
    teams,
    riders,
    stagePlans,
  }
}


describe('FBT full-engine long-tour release gate',()=>{
 for(const [calendarDays,restDays] of [[23,[8,16]],[30,[10,20]]] as const){
  it(`carries actual stage effort through a ${calendarDays}-day tour`,()=>{
   const mixed=process.env.FBT_MIXED_FIELD==='1'
   const base=createExpandedFieldInput(mixed?72:12)
   const raceId='fbt-offline-'+calendarDays
   const fatigue=new Map(base.riders.map(r=>[r.riderId,0]))
   const eliminated=new Set<string>()
   const prior=new Map<string,NonNullable<UniversalRaceEngineInput['riders'][number]['previousStage']>>()
   const protectedIds=base.riders.filter((_,i)=>i%6!==4).map(r=>r.riderId)
   let stageNumber=0,previousDay=0,protectedPeak=0
   const audit=[]
   for(let day=1;day<=calendarDays;day++){
    if((restDays as readonly number[]).includes(day)){
     for(const r of base.riders)if(!eliminated.has(r.riderId))fatigue.set(r.riderId,restNight(fatigue.get(r.riderId)!,{recovery:r.recovery,morale:r.morale,doctor:0}))
     continue
    }
    const stageId=raceId+'-stage-'+(++stageNumber)
    const mountain=mixed&&stageNumber%5===0
    const hilly=!mountain&&stageNumber%3===0
    const distance=mountain?165:hilly?180:140
    const input:UniversalRaceEngineInput={
     ...base,
     engine:{...base.engine,deterministicSeed:stageId},
     race:{raceId,raceType:'stage_race',stageCount:calendarDays-restDays.length},
     stage:{...base.stage,raceId,stageId,stageNumber,distanceKm:distance,
      terrainType:mountain?'mountain':hilly?'hilly':'flat',profileType:mountain?'climber':hilly?'puncheur':'sprinter',
      finishType:mountain?'summit_finish':'flat_finish',summitFinish:mountain,
      elevationGainM:mountain?3200:hilly?1500:500,
      terrainPercentages:mountain?{flat:15,hilly:20,mountain:65,cobbled:0}:hilly?{flat:35,hilly:60,mountain:5,cobbled:0}:base.stage.terrainPercentages,
      profilePoints:mountain?[{km:0,elevationM:200},{km:distance*.15,elevationM:400},{km:distance*.35,elevationM:1600},{km:distance*.50,elevationM:400},{km:distance*.68,elevationM:1700},{km:distance*.82,elevationM:700},{km:distance,elevationM:2100}]:hilly?[{km:0,elevationM:100},{km:distance*.25,elevationM:350},{km:distance*.5,elevationM:110},{km:distance*.75,elevationM:380},{km:distance,elevationM:100}]:[{km:0,elevationM:10},{km:distance*.5,elevationM:120},{km:distance,elevationM:15}]},
     points:base.points.map(p=>({...p,stageId,kmFromStart:p.kmFromStart/120*distance})),
     riders:base.riders.map(r=>{
      const f=fatigue.get(r.riderId)!
      const previous=prior.get(r.riderId)
      return {...r,fatigueBeforeStage:f,startStamina:Math.max(1,100-f*.5),
       availabilityStatus:f>=60?'not_fully_fit':'fit',
       startStatus:eliminated.has(r.riderId)?'dns':'starter',
       ...(previous?{previousStage:{...previous,daysSincePreviousStage:day-previousDay}}:{})}
     })
    }
    const result=runRaceEngine(input)
    expect(result.validationPassed,stageId).toBe(true)
    const updates=result.postStageUpdate.riderUpdates
    for(const r of base.riders){
     if(eliminated.has(r.riderId))continue
     const u=updates.find(row=>row.riderId===r.riderId)
     expect(u,stageId+':'+r.riderId).toBeTruthy()
     if(!u)throw Error('missing rider update')
     if(u.finishStatus!=='finished'){eliminated.add(r.riderId);continue}
     expect(u.writeEligible).toBe(true)
     expect(u.fatigueAfterStage).toBeGreaterThanOrEqual(0)
     expect(u.fatigueAfterStage).toBeLessThanOrEqual(100)
     if(protectedIds.includes(r.riderId))protectedPeak=Math.max(protectedPeak,u.fatigueAfterStage)
     fatigue.set(r.riderId,raceNight(u.fatigueAfterStage,{recovery:r.recovery,morale:r.morale,doctor:0}))
     prior.set(r.riderId,{stageId,stageStatus:'finished',finishStamina:u.finishEnergy,fatigueAfterStage:u.fatigueAfterStage,fatigueGain:u.appliedFatigueGain,daysSincePreviousStage:1})
    }
    previousDay=day
    audit.push({day,stageNumber,remaining:base.riders.length-eliminated.size,meanFatigue:[...fatigue.entries()].filter(([id])=>!eliminated.has(id)).reduce((sum,[,f])=>sum+f,0)/Math.max(1,base.riders.length-eliminated.size)})
    expect(result.finishResolution.winnerRiderId,stageId).toBeTruthy()
   }
   console.info('FBT_LONG_TOUR',JSON.stringify({calendarDays,fieldSize:base.riders.length,mixed,protectedPeak,audit,eliminated:[...eliminated]}))
   expect(stageNumber).toBe(calendarDays-restDays.length)
   // Do not exempt riders from ordinary abandonment/time-limit rules.
   expect(protectedIds.filter(id=>!eliminated.has(id)).length).toBeGreaterThanOrEqual(Math.ceil(protectedIds.length*.6))
  },240000)
 }
})
