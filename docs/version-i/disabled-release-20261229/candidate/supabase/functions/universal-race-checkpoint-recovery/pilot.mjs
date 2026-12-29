import {shouldCommitPhase10FinalRoadStateV16} from './replayPhysicalStateV16.ts'
export const UNIVERSAL_PHASE10_OFFICIAL_STATUSES = [
  'finished',
  'dns',
  'dnf',
  'otl',
]

function buildUniversalReplayEnergyDisplay(
  energy        ,
  startEnergy        ,
)                                                                                            {
  const liveEnergyPercent = deterministicRound(
    clamp((Math.max(0, energy) / Math.max(1, startEnergy)) * 100, 0, 100),
    1,
  )
  const condition                                =
    liveEnergyPercent >= 70
      ? 'fresh'
      : liveEnergyPercent >= 40
        ? 'stable'
        : liveEnergyPercent >= 18
          ? 'under_pressure'
          : 'critical'
  return { liveEnergyPercent, condition }
}

function deterministicRound(value        , decimalPlaces        )         {
  const factor = 10 ** decimalPlaces
  const rounded = Math.round((value + Number.EPSILON) * factor) / factor
  return Object.is(rounded, -0) ? 0 : rounded
}

/**
 * These simple segment thresholds are Phase 1 fallback rules. No authoritative
 * non-legacy production thresholds were present in the supplied source audit.
 */

function clamp(value        , minimum        , maximum        )         {
  return Math.min(maximum, Math.max(minimum, value))
}

function riderDisplayName(rider                     )         {
  const explicit = rider.snapshot.displayName?.trim()
  if (explicit) return explicit

  const joined = [rider.snapshot.firstName, rider.snapshot.lastName]
    .filter((value)                  => Boolean(value?.trim()))
    .join(' ')
    .trim()

  return joined || rider.riderId
}

function md5LeftRotate(value        , amount        )         {
  return (value << amount) | (value >>> (32 - amount))
}

/**
 * Small platform-independent MD5 implementation used only to reproduce the
 * production deterministic unit-roll contract. PostgreSQL md5(text) hashes
 * the UTF-8 bytes, so the same seed produces the same first 32-bit value in
 * browsers, Node, and the database.
 */

function md5Hex(value        )         {
  const bytes           = []

  for (let index = 0; index < value.length; index += 1) {
    let codePoint = value.charCodeAt(index)

    if (
      codePoint >= 0xd800 &&
      codePoint <= 0xdbff &&
      index + 1 < value.length
    ) {
      const low = value.charCodeAt(index + 1)
      if (low >= 0xdc00 && low <= 0xdfff) {
        codePoint =
          0x10000 + ((codePoint - 0xd800) << 10) + (low - 0xdc00)
        index += 1
      }
    }

    if (codePoint <= 0x7f) {
      bytes.push(codePoint)
    } else if (codePoint <= 0x7ff) {
      bytes.push(0xc0 | (codePoint >>> 6))
      bytes.push(0x80 | (codePoint & 0x3f))
    } else if (codePoint <= 0xffff) {
      bytes.push(0xe0 | (codePoint >>> 12))
      bytes.push(0x80 | ((codePoint >>> 6) & 0x3f))
      bytes.push(0x80 | (codePoint & 0x3f))
    } else {
      bytes.push(0xf0 | (codePoint >>> 18))
      bytes.push(0x80 | ((codePoint >>> 12) & 0x3f))
      bytes.push(0x80 | ((codePoint >>> 6) & 0x3f))
      bytes.push(0x80 | (codePoint & 0x3f))
    }
  }

  const originalBitLength = bytes.length * 8
  bytes.push(0x80)
  while (bytes.length % 64 !== 56) bytes.push(0)

  const lowBitLength = originalBitLength >>> 0
  const highBitLength = Math.floor(originalBitLength / 0x100000000)
  for (let index = 0; index < 4; index += 1) {
    bytes.push((lowBitLength >>> (index * 8)) & 0xff)
  }
  for (let index = 0; index < 4; index += 1) {
    bytes.push((highBitLength >>> (index * 8)) & 0xff)
  }

  const shifts = [
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
  ]         
  const constants = Array.from({ length: 64 }, (_, index) =>
    Math.floor(Math.abs(Math.sin(index + 1)) * 0x100000000) >>> 0,
  )

  let a0 = 0x67452301
  let b0 = 0xefcdab89
  let c0 = 0x98badcfe
  let d0 = 0x10325476

  for (let offset = 0; offset < bytes.length; offset += 64) {
    const words = Array.from({ length: 16 }, (_, wordIndex) => {
      const base = offset + wordIndex * 4
      return (
        bytes[base] |
        (bytes[base + 1] << 8) |
        (bytes[base + 2] << 16) |
        (bytes[base + 3] << 24)
      ) >>> 0
    })

    let a = a0
    let b = b0
    let c = c0
    let d = d0

    for (let index = 0; index < 64; index += 1) {
      let f        
      let wordIndex        

      if (index < 16) {
        f = (b & c) | (~b & d)
        wordIndex = index
      } else if (index < 32) {
        f = (d & b) | (~d & c)
        wordIndex = (5 * index + 1) % 16
      } else if (index < 48) {
        f = b ^ c ^ d
        wordIndex = (3 * index + 5) % 16
      } else {
        f = c ^ (b | ~d)
        wordIndex = (7 * index) % 16
      }

      const next = d
      d = c
      c = b
      const sum = (a + f + constants[index] + words[wordIndex]) >>> 0
      b = (b + md5LeftRotate(sum, shifts[index])) >>> 0
      a = next
    }

    a0 = (a0 + a) >>> 0
    b0 = (b0 + b) >>> 0
    c0 = (c0 + c) >>> 0
    d0 = (d0 + d) >>> 0
  }

  function wordToLittleEndianHex(word        )         {
    let output = ''
    for (let index = 0; index < 4; index += 1) {
      output += ((word >>> (index * 8)) & 0xff)
        .toString(16)
        .padStart(2, '0')
    }
    return output
  }

  return [a0, b0, c0, d0].map(wordToLittleEndianHex).join('')
}

function getPreStageGeneralStandings(
  input                          ,
)                                            {
  return (input.preStageStandings ?? [])
    .filter((row) => row.classificationType === 'general')
    .slice()
    .sort(
      (left, right) =>
        left.rank - right.rank ||
        (left.gapSeconds ?? Number.POSITIVE_INFINITY) -
          (right.gapSeconds ?? Number.POSITIVE_INFINITY) ||
        left.riderId.localeCompare(right.riderId),
    )
}

export const PHASE5_GROUP_MERGE_TOLERANCE_SECONDS = 5

const PHASE10_BASE_PROBABILITY_PER_30_SECONDS           
                                              
  = {
  // v10c: ordinary background crashes are deliberately rarer than technical
  // problems. Race-state multipliers raise crash risk in the places where it
  // should matter most (downhill, hard peloton chase, late flat sprint).
  individual_crash: 0.00008,
  group_crash: 0.00008,
  technical_incident: 0.00012,
  // Only available after sustained low energy and severe accumulated fatigue.
  exhaustion: 0.003,
}

const PHASE10_MAXIMUM_PROBABILITY           
                                              
  = {
  individual_crash: 0.08,
  group_crash: 0.04,
  technical_incident: 0.05,
  exhaustion: 0.015,
}

const PHASE10_GLOBAL_COOLDOWN_SECONDS = 120

const PHASE10_RIDER_COOLDOWN_SECONDS = 900         

// Phase 11E balance:
// - incident volume scales with stage exposure, but never exceeds seven;
// - crashes are separately capped at two on ordinary stages and three on
//   genuinely high-risk stages;
// - remaining incident capacity is therefore naturally available to bicycle
//   technical incidents rather than being consumed by repeated crashes.

const PHASE10_MAXIMUM_INCIDENTS_PER_STAGE = 7

const PHASE10_MAXIMUM_CRASH_EVENTS_PER_STAGE = 3

const PHASE10_AUTONOMOUS_CHASE_STEP_KM = 0.5

function phase10AdverseWeather(input                          )          {
  const normalized = (input.weather?.condition ?? '').trim().toLowerCase()
  return (
    (input.weather?.precipitationMm ?? 0) > 0.1 ||
    (input.weather?.rainProbabilityPct ?? 0) >= 50 ||
    ['rain', 'rainy', 'showers', 'shower', 'storm', 'heavy_rain', 'sleet', 'snow'].includes(
      normalized,
    )
  )
}

function phase10MaximumIncidentsForStage(
  input                          ,
)         {
  let maximum = 3

  if (input.stage.distanceKm >= 140) maximum += 1
  if (input.stage.distanceKm >= 200) maximum += 1
  if (
    input.stage.terrainType === 'hilly' ||
    input.stage.terrainType === 'mountain' ||
    input.stage.terrainType === 'cobbled'
  ) {
    maximum += 1
  }
  if (phase10AdverseWeather(input)) maximum += 1

  return Math.max(
    3,
    Math.min(PHASE10_MAXIMUM_INCIDENTS_PER_STAGE, maximum),
  )
}

function phase10MaximumIncidentsPerPhaseForStage(
  input                          ,
)                                                {
  const maximum = phase10MaximumIncidentsForStage(input)

  // Reserve part of the stage incident budget for later race phases instead of
  // allowing a high-risk opening to consume the complete 3-7 incident cap.
  // Every phase remains capped at two incidents, but the per-phase allocation
  // sums to the stage maximum so incidents can occur from the opening through
  // the finish rather than clustering only in the first half.
  switch (maximum) {
    case 3:
      return { 1: 1, 2: 1, 3: 0, 4: 1 }
    case 4:
      return { 1: 1, 2: 1, 3: 1, 4: 1 }
    case 5:
      return { 1: 1, 2: 1, 3: 1, 4: 2 }
    case 6:
      return { 1: 1, 2: 2, 3: 1, 4: 2 }
    default:
      return { 1: 2, 2: 2, 3: 1, 4: 2 }
  }
}

function phase10MaximumCrashEventsForStage(
  input                          ,
)         {
  const highRisk =
    input.stage.distanceKm >= 190 ||
    input.stage.terrainType === 'mountain' ||
    input.stage.terrainType === 'cobbled' ||
    phase10AdverseWeather(input)

  return highRisk ? PHASE10_MAXIMUM_CRASH_EVENTS_PER_STAGE : 2
}

function phase10ReplayGapAtKm(
  timeline                         ,
  displayCode        ,
  kmFromStart        ,
)                {
  let previous                                                       = null
  let next                                                       = null
  for (const checkpoint of timeline.checkpoints) {
    const gap = checkpoint.gaps.find((row) => row.displayCode === displayCode)
    if (!gap) continue
    const km = checkpoint.raceProgress.kmFromStart
    if (km <= kmFromStart + 0.000001) previous = { km, gap: gap.gapSeconds }
    if (km >= kmFromStart - 0.000001) {
      next = { km, gap: gap.gapSeconds }
      break
    }
  }
  if (previous && next) {
    if (Math.abs(next.km - previous.km) <= 0.000001) return previous.gap
    const fraction = clamp(
      (kmFromStart - previous.km) / Math.max(0.000001, next.km - previous.km),
      0,
      1,
    )
    return deterministicRound(
      previous.gap + (next.gap - previous.gap) * fraction,
      6,
    )
  }
  return previous?.gap ?? next?.gap ?? null
}

function phase10ReplayRiderEnergyAtKm(
  timeline                         ,
  riderId        ,
  kmFromStart        ,
)         {
  let previous                                                          = null
  let next                                                          = null
  for (const checkpoint of timeline.checkpoints) {
    const state = checkpoint.riderStates.find((row) => row.riderId === riderId)
    if (!state) continue
    const km = checkpoint.raceProgress.kmFromStart
    if (km <= kmFromStart + 0.000001) previous = { km, energy: state.energy }
    if (km >= kmFromStart - 0.000001) {
      next = { km, energy: state.energy }
      break
    }
  }
  if (previous && next) {
    if (Math.abs(next.km - previous.km) <= 0.000001) return previous.energy
    const fraction = clamp(
      (kmFromStart - previous.km) / Math.max(0.000001, next.km - previous.km),
      0,
      1,
    )
    return deterministicRound(
      Math.max(0, previous.energy + (next.energy - previous.energy) * fraction),
      6,
    )
  }
  return deterministicRound(Math.max(0, previous?.energy ?? next?.energy ?? 0), 6)
}

function phase10AutonomousChaseSkillScore(
  rider                     ,
  gradientPercent        ,
)         {
  if (gradientPercent >= 2) {
    return (
      rider.climbing * 0.45 +
      rider.endurance * 0.25 +
      rider.resistance * 0.15 +
      rider.teamwork * 0.1 +
      rider.raceIQ * 0.05
    )
  }
  if (gradientPercent <= -2) {
    return (
      rider.resistance * 0.35 +
      rider.raceIQ * 0.25 +
      rider.flat * 0.2 +
      rider.endurance * 0.1 +
      rider.teamwork * 0.1
    )
  }
  return (
    rider.flat * 0.35 +
    rider.endurance * 0.25 +
    rider.resistance * 0.2 +
    rider.teamwork * 0.1 +
    rider.raceIQ * 0.1
  )
}

function phase10AutonomousGroupClosureSecondsPerKm({
  input,
  baseReplayTimeline,
  riderReadiness,
  group,
  fromKm,
  toKm,
  flatSprintFinish,
}   
                                          
                                                      
                                                                   
                                               
                         
                       
                                    
 )                                                                                  {
  const distanceKm = Math.max(0.000001, toKm - fromKm)
  const midKm = (fromKm + toKm) / 2
  const phase = phase10PhaseForFraction(
    midKm / Math.max(0.000001, input.stage.distanceKm),
  )
  const gradient = phase10GradientAtKm(input.stage, midKm)
  const riderById = new Map(input.riders.map((row) => [row.riderId, row]         ))
  const readinessById = new Map(riderReadiness.map((row) => [row.riderId, row]         ))
  const memberRows = group.members
    .map((member) => riderById.get(member.riderId))
    .filter((row)                             => Boolean(row))
  const groupSize = Math.max(1, memberRows.length)
  const averageSkill =
    memberRows.reduce(
      (sum, rider) => sum + phase10AutonomousChaseSkillScore(rider, gradient),
      0,
    ) / groupSize
  const averageBaseEnergy =
    group.members.reduce(
      (sum, member) =>
        sum + phase10ReplayRiderEnergyAtKm(baseReplayTimeline, member.riderId, midKm),
      0,
    ) / groupSize
  const averageStartEnergy =
    group.members.reduce(
      (sum, member) =>
        sum + (readinessById.get(member.riderId)?.fatigueBalance.startEnergy ?? 100),
      0,
    ) / groupSize
  const averageEnergyFraction = clamp(
    averageBaseEnergy / Math.max(1, averageStartEnergy),
    0,
    1.2,
  )
  const averageStartFatigue =
    memberRows.reduce((sum, rider) => sum + rider.fatigueBeforeStage, 0) / groupSize
  const targetGapStart =
    phase10ReplayGapAtKm(baseReplayTimeline, group.targetDisplayCode, fromKm) ??
    phase10ReplayGapAtKm(baseReplayTimeline, 'P', fromKm) ??
    0
  const targetGapEnd =
    phase10ReplayGapAtKm(baseReplayTimeline, group.targetDisplayCode, toKm) ??
    phase10ReplayGapAtKm(baseReplayTimeline, 'P', toKm) ??
    targetGapStart
  const targetClosureSecondsPerKm = deterministicRound(
    (targetGapStart - targetGapEnd) / distanceKm,
    6,
  )

  const phaseBaseClosure                                                = {
    1: 4.8,
    2: 3.2,
    3: 0.4,
    4: -1.2,
  }
  const draftingBonus = Math.min(3.6, Math.log2(groupSize) * 1.8)
  const skillAdjustment = clamp((averageSkill - 60) * 0.065, -2.4, 2.6)
  const energyAdjustment = clamp((averageEnergyFraction - 0.55) * 4, -1.6, 1.2)
  const fatiguePenalty = clamp((averageStartFatigue - 30) * 0.018, 0, 1.1)
  const targetPressurePenalty =
    Math.max(0, targetClosureSecondsPerKm) * 0.9 -
    Math.min(0, targetClosureSecondsPerKm) * 0.15
  const progressFraction = midKm / Math.max(0.000001, input.stage.distanceKm)
  const targetIsPeloton = group.targetDisplayCode === 'P'
  const hardPhase4Peloton =
    targetIsPeloton && phase === 4 && targetClosureSecondsPerKm > 0.5
  const lateFlatSprint =
    targetIsPeloton &&
    phase === 4 &&
    input.stage.terrainType === 'flat' &&
    flatSprintFinish &&
    progressFraction >= 0.9
  const phase4PressurePenalty = hardPhase4Peloton
    ? groupSize === 1
      ? 2.4
      : 1.2
    : 0
  const sprintPressurePenalty = lateFlatSprint
    ? groupSize === 1
      ? 3.2
      : 2
    : 0

  const closureSecondsPerKm = deterministicRound(
    clamp(
      phaseBaseClosure[phase] +
        draftingBonus +
        skillAdjustment +
        energyAdjustment -
        fatiguePenalty -
        targetPressurePenalty -
        phase4PressurePenalty -
        sprintPressurePenalty,
      -8,
      8,
    ),
    6,
  )
  const draftingCostMultiplier = clamp(1 - Math.min(0.42, (groupSize - 1) * 0.09), 0.58, 1)
  const chaseEnergyCostPerKm = deterministicRound(
    clamp(
      (0.09 +
        phase * 0.015 +
        Math.max(0, targetClosureSecondsPerKm) * 0.018 +
        (hardPhase4Peloton ? 0.04 : 0) +
        (lateFlatSprint ? 0.05 : 0) +
        (groupSize === 1 ? 0.035 : 0)) *
        draftingCostMultiplier,
      0.04,
      0.3,
    ),
    6,
  )
  return { closureSecondsPerKm, chaseEnergyCostPerKm }
}

function phase10EpisodeKey(incidentId        , riderId        )         {
  return `${incidentId}|${riderId}`
}

function phase10AppendAutonomousEpisodeSample(
  episode                               ,
  group                               ,
  kmFromStart        ,
)       {
  const previous = episode.samples.at(-1)
  const sample                                      = {
    kmFromStart: deterministicRound(kmFromStart, 6),
    gapToTargetSeconds: deterministicRound(group.gapToTargetSeconds, 6),
    displayCode: group.displayCode,
    targetDisplayCode: group.targetDisplayCode,
    groupRiderIds: group.members.map((row) => row.riderId).sort(),
    cumulativeChaseEnergyCostPoints: deterministicRound(
      episode.chaseEnergyCostPoints,
      6,
    ),
  }
  if (
    previous &&
    Math.abs(previous.kmFromStart - sample.kmFromStart) <= 0.000001 &&
    previous.displayCode === sample.displayCode &&
    previous.targetDisplayCode === sample.targetDisplayCode
  ) {
    episode.samples[episode.samples.length - 1] = sample
  } else {
    episode.samples.push(sample)
  }
}

function phase10ReplayRiderStateAtKm(
  timeline                         ,
  riderId        ,
  kmFromStart        ,
)                                   {
  let selected                                   = null
  for (const checkpoint of timeline.checkpoints) {
    if (checkpoint.raceProgress.kmFromStart > kmFromStart + 0.000001) break
    selected =
      checkpoint.riderStates.find((row) => row.riderId === riderId) ?? selected
  }
  return selected
}

function phase10TeamRescuePickupKm(
  incident                                ,
  gradientPercent        ,
  stageDistanceKm        ,
)         {
  const elapsedHours = Math.max(1 / 60, incident.raceSecond / 3600)
  const averageRoadSpeedKmh = clamp(incident.kmFromStart / elapsedHours, 22, 58)
  const waitingSpeedFraction = gradientPercent >= 4 ? 0.45 : 0.25
  const helperWaitingSpeedKmh = averageRoadSpeedKmh * waitingSpeedFraction
  const relativeSpeedKmh = Math.max(6, averageRoadSpeedKmh - helperWaitingSpeedKmh)
  const separationDistanceKm =
    (averageRoadSpeedKmh * Math.max(0, incident.timeLossSeconds)) / 3600
  const pickupHours = separationDistanceKm / relativeSpeedKmh
  const targetTravelKm = averageRoadSpeedKmh * pickupHours
  return deterministicRound(
    clamp(incident.kmFromStart + targetTravelKm, incident.kmFromStart + 0.05, stageDistanceKm),
    6,
  )
}

function phase10BuildAutonomousIncidentChase({
  input,
  riderReadiness,
  baseReplayTimeline,
  baseFinishResolution,
  incidents,
}   
                                          
                                                                   
                                                      
                                                          
                                                               
 )                                   {
  if (input.stage.stageFormat !== 'road_race' || incidents.length === 0) {
    const summary                                         = {
      active: input.stage.stageFormat === 'road_race',
      modelVersion: 'autonomous_incident_team_rescue_v2',
      simulationStepKm: PHASE10_AUTONOMOUS_CHASE_STEP_KM,
      mergeToleranceSeconds: PHASE5_GROUP_MERGE_TOLERANCE_SECONDS,
      riderEpisodeCount: 0,
      rejoinedEpisodeCount: 0,
      nonRejoinedEpisodeCount: 0,
      groupMergeCount: 0,
      groupMergeKms: [],
      exactRejoinKms: [],
      totalChaseEnergyCostPoints: 0,
      teamRescueEventCount: 0,
      teamRescueHelperCount: 0,
      teamRescueHelpers: [],
    }
    return {
      active: summary.active,
      episodes: [],
      episodeByKey: new Map(),
      mergeEvents: [],
      teamRescueEvents: [],
      summary,
    }
  }

  const episodeByKey = new Map                                       ()
  const activeGroups                                  = []
  const mergeEvents                                     = []
  const teamRescueEvents                           = []
  const riderById = new Map(input.riders.map((row) => [row.riderId, row]         ))
  const planByRiderId = new Map(
    input.stagePlans.flatMap((teamPlan) =>
      teamPlan.riders.map((riderPlan) => [riderPlan.riderId, riderPlan]         ),
    ),
  )
  const gcRankByRiderId = new Map(
    getPreStageGeneralStandings(input).map((row) => [row.riderId, row.rank]         ),
  )
  const incidentIndexById = new Map(
    incidents.map((incident, index) => [incident.incidentId, index]         ),
  )
  const incidentsByKm = new Map                                          ()
  incidents.forEach((incident) => {
    const key = incident.kmFromStart.toFixed(6)
    const bucket = incidentsByKm.get(key) ?? []
    bucket.push(incident)
    incidentsByKm.set(key, bucket)
  })

  const reservedRescueHelperIds = new Set        ()
  const plannedTeamRescues                           = []
  incidents
    .slice()
    .sort((a, b) => a.kmFromStart - b.kmFromStart || a.incidentId.localeCompare(b.incidentId))
    .forEach((incident) => {
      if (incident.sourceDisplayCode === null || incident.sourceDisplayCode.startsWith('C')) return
      const protectedRows = incident.riderConsequences.filter(
        (row) => row.movedToLaterGroup && row.statusImpact === 'finished',
      )
      protectedRows.forEach((protectedRow) => {
        const targetPlan = planByRiderId.get(protectedRow.riderId)
        const gcRank = gcRankByRiderId.get(protectedRow.riderId) ?? null
        const priority =
          gcRank === 1
            ? 'race_leader'
            : gcRank !== null && gcRank <= 10 &&
                (targetPlan?.stageRole === 'team_leader_gc' || targetPlan?.stageRole === 'protected_rider')
              ? 'gc_top10'
              : targetPlan?.stageRole === 'team_leader_gc'
                ? 'team_leader'
                : null
        if (priority === null) return
        const phase = phase10PhaseForFraction(incident.progressFraction)
        const gradient = phase10GradientAtKm(input.stage, incident.kmFromStart)
        const steepClimb = gradient >= 4
        const sourceDisplayCode = incident.sourceDisplayCode ?? 'P'
        const helperIds = input.riders
          .filter((rider) => rider.teamId === protectedRow.teamId && rider.riderId !== protectedRow.riderId)
          .filter((rider) => !reservedRescueHelperIds.has(rider.riderId))
          .filter((rider) => {
            const state = phase10ReplayRiderStateAtKm(baseReplayTimeline, rider.riderId, incident.kmFromStart)
            if (!state || state.status !== 'racing' || state.displayCode !== sourceDisplayCode) return false
            if (incidents.some((other) =>
              other.kmFromStart <= incident.kmFromStart + 0.000001 &&
              other.riderIds.includes(rider.riderId) &&
              other.riderConsequences.some((row) => row.riderId === rider.riderId && row.statusImpact === 'dnf'),
            )) return false
            const plan = planByRiderId.get(rider.riderId)
            if (!plan) return false
            const command = plan.commands[`phase${phase}`                                          ]
            const explicitProtect = command === 'protect_leader'
            if (steepClimb) return explicitProtect
            if (priority === 'race_leader') {
              return explicitProtect || plan.stageRole === 'free_role'
            }
            return explicitProtect
          })
          .map((rider) => rider.riderId)
          .sort()
        if (helperIds.length === 0) return
        helperIds.forEach((id) => reservedRescueHelperIds.add(id))
        const pickupKm = phase10TeamRescuePickupKm(incident, gradient, input.stage.distanceKm)
        if (pickupKm >= input.stage.distanceKm - 0.000001) return
        plannedTeamRescues.push({
          eventId: `phase10-team-rescue:${plannedTeamRescues.length + 1}`,
          incidentId: incident.incidentId,
          teamId: protectedRow.teamId,
          protectedRiderId: protectedRow.riderId,
          helperRiderIds: helperIds,
          pickupKm,
        })
      })
    })
  const plannedRescuesByKm = new Map                                  ()
  plannedTeamRescues.forEach((event) => {
    const key = event.pickupKm.toFixed(6)
    plannedRescuesByKm.set(key, [...(plannedRescuesByKm.get(key) ?? []), event])
  })

  const appendAllGroupSamples = (group                               , km        )       => {
    group.members.forEach((member) => {
      const episode = episodeByKey.get(member.episodeKey)
      if (episode) phase10AppendAutonomousEpisodeSample(episode, group, km)
    })
  }

  const removeMemberFromActiveGroup = (riderId        )                => {
    for (let index = activeGroups.length - 1; index >= 0; index -= 1) {
      const group = activeGroups[index]
      const memberIndex = group.members.findIndex((row) => row.riderId === riderId)
      if (memberIndex < 0) continue
      const pelotonGap = phase10ReplayGapAtKm(baseReplayTimeline, 'P', currentKm) ?? 0
      const targetGap =
        phase10ReplayGapAtKm(baseReplayTimeline, group.targetDisplayCode, currentKm) ??
        pelotonGap
      const absoluteGap = targetGap + group.gapToTargetSeconds
      const gapToPeloton = deterministicRound(absoluteGap - pelotonGap, 6)
      group.members.splice(memberIndex, 1)
      if (group.members.length === 0) activeGroups.splice(index, 1)
      else appendAllGroupSamples(group, currentKm)
      return gapToPeloton
    }
    return null
  }


  const mergeIncidentGroupsAtCurrentKm = ()       => {
    // Incident groups that physically meet within the existing five-second
    // tolerance become one autonomous chase group and share drafting/cooperation.
    let merged = true
    while (merged) {
      merged = false
      const candidates = activeGroups
        .slice()
        .sort(
          (left, right) =>
            left.targetDisplayCode.localeCompare(right.targetDisplayCode) ||
            left.gapToTargetSeconds - right.gapToTargetSeconds ||
            left.createdOrder - right.createdOrder,
        )
      for (let index = 0; index < candidates.length - 1; index += 1) {
        const left = candidates[index]
        const right = candidates[index + 1]
        if (left.targetDisplayCode !== right.targetDisplayCode) continue
        if (
          Math.abs(left.gapToTargetSeconds - right.gapToTargetSeconds) >
          PHASE5_GROUP_MERGE_TOLERANCE_SECONDS + 0.000001
        ) {
          continue
        }
        const keep = left.createdOrder <= right.createdOrder ? left : right
        const absorb = keep === left ? right : left
        const combinedMembers = [...keep.members, ...absorb.members]
        const weightedGap =
          (keep.gapToTargetSeconds * keep.members.length +
            absorb.gapToTargetSeconds * absorb.members.length) /
          Math.max(1, combinedMembers.length)
        keep.members = combinedMembers
        keep.gapToTargetSeconds = deterministicRound(weightedGap, 6)
        const absorbIndex = activeGroups.indexOf(absorb)
        if (absorbIndex >= 0) activeGroups.splice(absorbIndex, 1)
        appendAllGroupSamples(keep, currentKm)
        const riderIds = keep.members.map((row) => row.riderId).sort()
        mergeEvents.push({
          eventId: `phase10-autonomous-merge:${mergeEvents.length + 1}`,
          kmFromStart: currentKm,
          displayCode: keep.displayCode,
          targetDisplayCode: keep.targetDisplayCode,
          riderIds,
          teamIds: Array.from(
            new Set(
              riderIds
                .map((riderId) => riderById.get(riderId)?.teamId)
                .filter((teamId)                   => Boolean(teamId)),
            ),
          ).sort(),
        })
        merged = true
        break
      }
    }
  }

  let currentKm = Math.min(
    ...incidents.map((incident) => incident.kmFromStart),
  )

  const processIncidentsAtCurrentKm = ()       => {
    const rows = incidentsByKm.get(currentKm.toFixed(6)) ?? []
    rows.forEach((incident) => {
      const movingConsequences = incident.riderConsequences.filter(
        (row) => row.movedToLaterGroup && row.statusImpact === 'finished',
      )
      if (movingConsequences.length === 0) return
      const incidentIndex = (incidentIndexById.get(incident.incidentId) ?? 0) + 1
      const existingGaps = movingConsequences.map(
        (row) => removeMemberFromActiveGroup(row.riderId) ?? 0,
      )
      let targetDisplayCode = incident.sourceDisplayCode ?? 'P'
      if (
        targetDisplayCode !== 'P' &&
        phase10ReplayGapAtKm(baseReplayTimeline, targetDisplayCode, currentKm) === null
      ) {
        targetDisplayCode = 'P'
      }
      const initialGap = deterministicRound(
        Math.max(incident.timeLossSeconds, ...existingGaps.map((gap) => gap + incident.timeLossSeconds)),
        6,
      )
      const group                                = {
        createdOrder: incidentIndex,
        displayCode: `I${incidentIndex}`,
        targetDisplayCode,
        gapToTargetSeconds: initialGap,
        members: [],
      }
      movingConsequences.forEach((row) => {
        const episodeKey = phase10EpisodeKey(incident.incidentId, row.riderId)
        const episode                                = {
          episodeKey,
          incidentId: incident.incidentId,
          riderId: row.riderId,
          teamId: row.teamId,
          incidentKm: incident.kmFromStart,
          activationKm: incident.kmFromStart,
          episodeKind: 'incident_rider',
          protectedRiderId: null,
          samples: [],
          actualRejoinKm: null,
          finalGapToTargetSeconds: initialGap,
          chaseEnergyCostPoints: 0,
        }
        episodeByKey.set(episodeKey, episode)
        group.members.push({ episodeKey, riderId: row.riderId })
      })
      activeGroups.push(group)
      appendAllGroupSamples(group, currentKm)
    })
  }

  const processTeamRescuesAtCurrentKm = ()       => {
    const events = plannedRescuesByKm.get(currentKm.toFixed(6)) ?? []
    events.forEach((event) => {
      const targetGroup = activeGroups.find((group) =>
        group.members.some((member) => member.riderId === event.protectedRiderId),
      )
      if (!targetGroup) return
      const activeRiderIds = new Set(
        activeGroups.flatMap((group) => group.members.map((member) => member.riderId)),
      )
      const attachedHelpers = event.helperRiderIds.filter((helperRiderId) => !activeRiderIds.has(helperRiderId))
      if (attachedHelpers.length === 0) return
      attachedHelpers.forEach((helperRiderId) => {
        const rider = riderById.get(helperRiderId)
        if (!rider) return
        const episodeKey = phase10EpisodeKey(event.incidentId, helperRiderId)
        const episode                                = {
          episodeKey,
          incidentId: event.incidentId,
          riderId: helperRiderId,
          teamId: rider.teamId,
          incidentKm: event.pickupKm,
          activationKm: event.pickupKm,
          episodeKind: 'team_rescue_helper',
          protectedRiderId: event.protectedRiderId,
          samples: [],
          actualRejoinKm: null,
          finalGapToTargetSeconds: targetGroup.gapToTargetSeconds,
          chaseEnergyCostPoints: 0,
        }
        episodeByKey.set(episodeKey, episode)
        targetGroup.members.push({ episodeKey, riderId: helperRiderId })
      })
      appendAllGroupSamples(targetGroup, currentKm)
      teamRescueEvents.push({ ...event, helperRiderIds: attachedHelpers })
    })
  }

  processIncidentsAtCurrentKm()
  processTeamRescuesAtCurrentKm()
  mergeIncidentGroupsAtCurrentKm()

  const pointSet = new Set        ()
  const firstGridPoint = Math.ceil(currentKm / PHASE10_AUTONOMOUS_CHASE_STEP_KM) * PHASE10_AUTONOMOUS_CHASE_STEP_KM
  for (
    let km = firstGridPoint;
    km <= input.stage.distanceKm + 0.000001;
    km += PHASE10_AUTONOMOUS_CHASE_STEP_KM
  ) {
    if (km > currentKm + 0.000001) pointSet.add(deterministicRound(Math.min(km, input.stage.distanceKm), 6))
  }
  incidents.forEach((incident) => {
    if (incident.kmFromStart > currentKm + 0.000001) pointSet.add(incident.kmFromStart)
  })
  plannedTeamRescues.forEach((event) => {
    if (event.pickupKm > currentKm + 0.000001) pointSet.add(event.pickupKm)
  })
  pointSet.add(input.stage.distanceKm)
  const points = [...pointSet].sort((a, b) => a - b)
  const flatSprintFinish = baseFinishResolution.finishMode === 'flat_sprint'

  for (const nextKmRaw of points) {
    const nextKm = deterministicRound(nextKmRaw, 6)
    if (nextKm <= currentKm + 0.000001) continue
    const intervalDistance = nextKm - currentKm

    for (let groupIndex = activeGroups.length - 1; groupIndex >= 0; groupIndex -= 1) {
      const group = activeGroups[groupIndex]
      if (
        group.targetDisplayCode !== 'P' &&
        phase10ReplayGapAtKm(baseReplayTimeline, group.targetDisplayCode, nextKm) === null
      ) {
        const pelotonGap = phase10ReplayGapAtKm(baseReplayTimeline, 'P', currentKm) ?? 0
        const targetGap =
          phase10ReplayGapAtKm(baseReplayTimeline, group.targetDisplayCode, currentKm) ??
          pelotonGap
        group.gapToTargetSeconds = deterministicRound(
          targetGap + group.gapToTargetSeconds - pelotonGap,
          6,
        )
        group.targetDisplayCode = 'P'
      }

      const previousGap = group.gapToTargetSeconds
      const { closureSecondsPerKm, chaseEnergyCostPerKm } =
        phase10AutonomousGroupClosureSecondsPerKm({
          input,
          baseReplayTimeline,
          riderReadiness,
          group,
          fromKm: currentKm,
          toKm: nextKm,
          flatSprintFinish,
        })
      const projectedGap = deterministicRound(
        previousGap - closureSecondsPerKm * intervalDistance,
        6,
      )
      let riddenFraction = 1
      let rejoinKm                = null
      if (
        previousGap > PHASE5_GROUP_MERGE_TOLERANCE_SECONDS + 0.000001 &&
        projectedGap <= PHASE5_GROUP_MERGE_TOLERANCE_SECONDS + 0.000001
      ) {
        const denominator = previousGap - projectedGap
        riddenFraction = clamp(
          denominator <= 0
            ? 1
            : (previousGap - PHASE5_GROUP_MERGE_TOLERANCE_SECONDS) / denominator,
          0,
          1,
        )
        rejoinKm = deterministicRound(
          currentKm + intervalDistance * riddenFraction,
          6,
        )
        group.gapToTargetSeconds = PHASE5_GROUP_MERGE_TOLERANCE_SECONDS
      } else {
        group.gapToTargetSeconds = projectedGap
      }

      const riddenDistance = intervalDistance * riddenFraction
      group.members.forEach((member) => {
        const episode = episodeByKey.get(member.episodeKey)
        const rider = riderById.get(member.riderId)
        if (!episode || !rider) return
        const skill = phase10AutonomousChaseSkillScore(
          rider,
          phase10GradientAtKm(input.stage, (currentKm + nextKm) / 2),
        )
        const riderCostMultiplier = clamp(1 + (60 - skill) * 0.004, 0.85, 1.18)
        episode.chaseEnergyCostPoints = deterministicRound(
          episode.chaseEnergyCostPoints +
            riddenDistance * chaseEnergyCostPerKm * riderCostMultiplier,
          6,
        )
        episode.finalGapToTargetSeconds = Math.max(
          0,
          deterministicRound(group.gapToTargetSeconds, 6),
        )
      })

      if (rejoinKm !== null) {
        appendAllGroupSamples(group, rejoinKm)
        group.members.forEach((member) => {
          const episode = episodeByKey.get(member.episodeKey)
          if (!episode) return
          episode.actualRejoinKm = rejoinKm
          episode.finalGapToTargetSeconds = 0
        })
        activeGroups.splice(groupIndex, 1)
      } else {
        appendAllGroupSamples(group, nextKm)
      }
    }

    currentKm = nextKm

    mergeIncidentGroupsAtCurrentKm()

    processIncidentsAtCurrentKm()
    processTeamRescuesAtCurrentKm()
    mergeIncidentGroupsAtCurrentKm()
  }

  activeGroups.forEach((group) => {
    group.members.forEach((member) => {
      const episode = episodeByKey.get(member.episodeKey)
      if (!episode) return
      episode.finalGapToTargetSeconds = Math.max(
        0,
        deterministicRound(group.gapToTargetSeconds, 6),
      )
    })
  })

  const episodes = [...episodeByKey.values()].sort(
    (left, right) =>
      left.incidentKm - right.incidentKm ||
      left.riderId.localeCompare(right.riderId),
  )
  const exactRejoinKms = episodes
    .map((episode) => episode.actualRejoinKm)
    .filter((km)               => km !== null)
    .sort((a, b) => a - b)
  const teamRescueHelpers                                        = episodes
    .filter((episode) => episode.episodeKind === 'team_rescue_helper' && episode.protectedRiderId !== null)
    .map((episode) => ({
      incidentId: episode.incidentId,
      protectedRiderId: episode.protectedRiderId ,
      helperRiderId: episode.riderId,
      teamId: episode.teamId,
      pickupKm: episode.activationKm,
      actualRejoinKm: episode.actualRejoinKm,
      finalGapToTargetSeconds: deterministicRound(Math.max(0, episode.finalGapToTargetSeconds), 6),
      chaseEnergyCostPoints: deterministicRound(episode.chaseEnergyCostPoints, 6),
    }))
    .sort((a, b) => a.pickupKm - b.pickupKm || a.helperRiderId.localeCompare(b.helperRiderId))
  const summary                                         = {
    active: true,
    modelVersion: 'autonomous_incident_team_rescue_v2',
    simulationStepKm: PHASE10_AUTONOMOUS_CHASE_STEP_KM,
    mergeToleranceSeconds: PHASE5_GROUP_MERGE_TOLERANCE_SECONDS,
    riderEpisodeCount: episodes.length,
    rejoinedEpisodeCount: episodes.filter((episode) => episode.actualRejoinKm !== null).length,
    nonRejoinedEpisodeCount: episodes.filter((episode) => episode.actualRejoinKm === null).length,
    groupMergeCount: mergeEvents.length,
    groupMergeKms: mergeEvents.map((event) => event.kmFromStart),
    exactRejoinKms,
    totalChaseEnergyCostPoints: deterministicRound(
      episodes.reduce((sum, episode) => sum + episode.chaseEnergyCostPoints, 0),
      6,
    ),
    teamRescueEventCount: teamRescueEvents.length,
    teamRescueHelperCount: teamRescueHelpers.length,
    teamRescueHelpers,
  }
  return {
    active: true,
    episodes,
    episodeByKey,
    mergeEvents,
    teamRescueEvents,
    summary,
  }
}

function phase10AutonomousEpisodeSampleAtKm(
  simulation                                  ,
  episodeKey        ,
  kmFromStart        ,
)                                             {
  const episode = simulation.episodeByKey.get(episodeKey)
  if (!episode || kmFromStart < episode.activationKm - 0.000001) return null
  if (
    episode.actualRejoinKm !== null &&
    kmFromStart >= episode.actualRejoinKm - 0.000001
  ) {
    return null
  }
  const exactSample = episode.samples
    .filter((sample) => Math.abs(sample.kmFromStart - kmFromStart) <= 0.000001)
    .at(-1)
  if (exactSample) return exactSample
  let previous = episode.samples[0] ?? null
  let next                                             = null
  for (const sample of episode.samples) {
    if (sample.kmFromStart <= kmFromStart + 0.000001) previous = sample
    if (sample.kmFromStart >= kmFromStart - 0.000001) {
      next = sample
      break
    }
  }
  if (!previous) return null
  if (
    !next ||
    Math.abs(next.kmFromStart - previous.kmFromStart) <= 0.000001 ||
    previous.displayCode !== next.displayCode ||
    previous.targetDisplayCode !== next.targetDisplayCode
  ) {
    return previous
  }
  const fraction = clamp(
    (kmFromStart - previous.kmFromStart) /
      Math.max(0.000001, next.kmFromStart - previous.kmFromStart),
    0,
    1,
  )
  return {
    ...previous,
    kmFromStart: deterministicRound(kmFromStart, 6),
    gapToTargetSeconds: deterministicRound(
      previous.gapToTargetSeconds +
        (next.gapToTargetSeconds - previous.gapToTargetSeconds) * fraction,
      6,
    ),
    cumulativeChaseEnergyCostPoints: deterministicRound(
      previous.cumulativeChaseEnergyCostPoints +
        (next.cumulativeChaseEnergyCostPoints -
          previous.cumulativeChaseEnergyCostPoints) *
          fraction,
      6,
    ),
  }
}

function phase10AutonomousChaseEnergyAtKm(
  simulation                                  ,
  riderId        ,
  kmFromStart        ,
)         {
  return deterministicRound(
    simulation.episodes
      .filter((episode) => episode.riderId === riderId && episode.activationKm <= kmFromStart + 0.000001)
      .reduce((sum, episode) => {
        const activeSample = phase10AutonomousEpisodeSampleAtKm(
          simulation,
          episode.episodeKey,
          kmFromStart,
        )
        if (activeSample) return sum + activeSample.cumulativeChaseEnergyCostPoints
        if (
          episode.actualRejoinKm !== null &&
          kmFromStart >= episode.actualRejoinKm - 0.000001
        ) {
          return sum + episode.chaseEnergyCostPoints
        }
        const lastSample = episode.samples.at(-1)
        return sum + (lastSample?.cumulativeChaseEnergyCostPoints ?? 0)
      }, 0),
    6,
  )
}

function phase10EquipmentConditionRiskMultiplier(conditionPercent        )         {
  const condition = clamp(conditionPercent, 0, 100)
  if (condition >= 90) return 1
  if (condition >= 75) return 1.05
  if (condition >= 50) return 1.15
  if (condition >= 25) return 1.3
  return 1.5
}

export function calculateUniversalPhase10IncidentProbability(
  input                                          ,
)                                               {
  const baseProbabilityPer30Seconds =
    PHASE10_BASE_PROBABILITY_PER_30_SECONDS[input.incidentKind]
  const maximumProbability = PHASE10_MAXIMUM_PROBABILITY[input.incidentKind]
  const tickDurationMultiplier = clamp(input.tickSeconds / 30, 0, 4)
  const weatherMultiplier = clamp(input.weatherMultiplier, 0.7, 2.5)
  const speedThreshold = input.incidentKind === 'group_crash' ? 35 : 40
  const speedMultiplier = input.incidentKind === 'exhaustion'
    ? 1
    : clamp(
        1 + Math.max(0, input.currentSpeedKmh - speedThreshold) * 0.04,
        1,
        3,
      )
  const descentMultiplier =
    input.incidentKind !== 'exhaustion' && input.gradientPercent < 0
      ? clamp(1 + Math.abs(input.gradientPercent) * 0.12, 1, 3.5)
      : 1
  const densityMultiplier =
    input.incidentKind === 'technical_incident' || input.incidentKind === 'exhaustion'
      ? 1
      : input.incidentKind === 'individual_crash'
        ? clamp(1 + Math.max(0, input.groupSize - 10) * 0.03, 1, 2)
        : clamp(1 + Math.max(0, input.groupSize - 6) * 0.08, 1, 5)
  const fatigueMultiplier = calculateUniversalFatigueIncidentRiskMultiplier(
    input.runtimeFatigue,
  )
  const riderControl = (clamp(input.resistance, 0, 100) + clamp(input.raceIq, 0, 100)) / 2
  const riderControlMultiplier = clamp(
    1 - ((riderControl - 50) / 50) * 0.4,
    0.6,
    1.4,
  )
  const preparationSupportMultiplier = clamp(
    input.preparationSupportMultiplier,
    0.7,
    1.4,
  )
  const commandIntensityMultiplier = clamp(
    input.commandIntensityMultiplier,
    0.82,
    1.45,
  )
  const raceSituationMultiplier = clamp(
    input.raceSituationMultiplier ?? 1,
    0.6,
    6,
  )
  const equipmentConditionMultiplier =
    input.incidentKind === 'technical_incident'
      ? phase10EquipmentConditionRiskMultiplier(
          input.equipmentConditionPercent ?? 100,
        )
      : 1
  const mechanicalSupportMultiplier =
    input.incidentKind === 'technical_incident'
      ? clamp(input.mechanicalIncidentRiskMultiplier ?? 1, 0.78, 1.5)
      : 1
  const uncappedProbability =
    baseProbabilityPer30Seconds *
    tickDurationMultiplier *
    weatherMultiplier *
    speedMultiplier *
    descentMultiplier *
    densityMultiplier *
    fatigueMultiplier *
    riderControlMultiplier *
    preparationSupportMultiplier *
    commandIntensityMultiplier *
    raceSituationMultiplier *
    equipmentConditionMultiplier *
    mechanicalSupportMultiplier
  const finalProbability = deterministicRound(
    clamp(uncappedProbability, 0, maximumProbability),
    12,
  )

  return {
    incidentKind: input.incidentKind,
    baseProbabilityPer30Seconds,
    tickDurationMultiplier: deterministicRound(tickDurationMultiplier, 6),
    weatherMultiplier: deterministicRound(weatherMultiplier, 6),
    speedMultiplier: deterministicRound(speedMultiplier, 6),
    descentMultiplier: deterministicRound(descentMultiplier, 6),
    densityMultiplier: deterministicRound(densityMultiplier, 6),
    fatigueMultiplier: deterministicRound(fatigueMultiplier, 6),
    riderControlMultiplier: deterministicRound(riderControlMultiplier, 6),
    preparationSupportMultiplier: deterministicRound(
      preparationSupportMultiplier,
      6,
    ),
    commandIntensityMultiplier: deterministicRound(commandIntensityMultiplier, 6),
    raceSituationMultiplier: deterministicRound(raceSituationMultiplier, 6),
    equipmentConditionMultiplier: deterministicRound(
      equipmentConditionMultiplier,
      6,
    ),
    mechanicalSupportMultiplier: deterministicRound(mechanicalSupportMultiplier, 6),
    uncappedProbability: deterministicRound(uncappedProbability, 12),
    maximumProbability,
    finalProbability,
  }
}

function phase10DeterministicRoll(hash        )         {
  const numerator = Number.parseInt(hash.slice(0, 13), 16)
  return deterministicRound(numerator / 0x10000000000000, 12)
}

function phase10PhaseForFraction(fraction        )                      {
  if (fraction <= 0.25) return 1
  if (fraction <= 0.5) return 2
  if (fraction <= 0.7) return 3
  return 4
}

function phase10GradientAtKm(
  stage                     ,
  kmFromStart        ,
)         {
  const points = stage.profilePoints
  if (points.length < 2) return 0
  const km = clamp(kmFromStart, 0, stage.distanceKm)
  for (let index = 1; index < points.length; index += 1) {
    const left = points[index - 1]
    const right = points[index]
    if (km <= right.km + 0.000001) {
      const distance = Math.max(0.001, right.km - left.km)
      return deterministicRound(
        ((right.elevationM - left.elevationM) / (distance * 1000)) * 100,
        6,
      )
    }
  }
  return 0
}

function phase10TimeLimitPercentage(stage                     )         {
  if (
    stage.stageFormat === 'individual_time_trial' ||
    stage.stageFormat === 'team_time_trial' ||
    stage.stageFormat === 'pair_time_trial' ||
    stage.stageFormat === 'prologue'
  ) {
    return 30
  }
  if (stage.terrainType === 'mountain') return 25
  if (stage.terrainType === 'cobbled') return 22
  if (stage.terrainType === 'hilly') return 20
  return 18
}

function phase10TechnicalType(
  hash        ,
  equipmentConditionPercent        ,
)                                        {
  const condition = clamp(equipmentConditionPercent, 0, 100)
  const weighted            
                                                        
                           
      =
    condition < 25
      ? [
          { type: 'dropped_chain', weight: 5 },
          { type: 'puncture', weight: 20 },
          { type: 'wheel_damage', weight: 20 },
          { type: 'drivetrain_failure', weight: 25 },
          { type: 'bike_change', weight: 30 },
        ]
      : condition < 50
        ? [
            { type: 'dropped_chain', weight: 10 },
            { type: 'puncture', weight: 25 },
            { type: 'wheel_damage', weight: 20 },
            { type: 'drivetrain_failure', weight: 25 },
            { type: 'bike_change', weight: 20 },
          ]
        : condition < 75
          ? [
              { type: 'dropped_chain', weight: 15 },
              { type: 'puncture', weight: 30 },
              { type: 'wheel_damage', weight: 20 },
              { type: 'drivetrain_failure', weight: 22 },
              { type: 'bike_change', weight: 13 },
            ]
          : condition < 90
            ? [
                { type: 'dropped_chain', weight: 25 },
                { type: 'puncture', weight: 35 },
                { type: 'wheel_damage', weight: 15 },
                { type: 'drivetrain_failure', weight: 17 },
                { type: 'bike_change', weight: 8 },
              ]
            : [
                { type: 'dropped_chain', weight: 35 },
                { type: 'puncture', weight: 45 },
                { type: 'wheel_damage', weight: 10 },
                { type: 'drivetrain_failure', weight: 8 },
                { type: 'bike_change', weight: 2 },
              ]
  const totalWeight = weighted.reduce((sum, row) => sum + row.weight, 0)
  const target = phase10DeterministicRoll(hash) * totalWeight
  let cursor = 0
  for (const row of weighted) {
    cursor += row.weight
    if (target < cursor) return row.type
  }
  return weighted[weighted.length - 1].type
}

function phase10CrashSeverity(
  incidentKind                                    ,
  probability                                              ,
  hash        ,
  causes                   ,
)                                   {
  const roll = phase10DeterministicRoll(hash)
  const ratio = Math.min(
    1,
    probability.finalProbability /
      (incidentKind === 'group_crash' ? 0.04 : 0.08),
  )
  let serious = incidentKind === 'group_crash' ? 0.08 : 0.05
  let moderate = incidentKind === 'group_crash' ? 0.35 : 0.25
  serious += ratio * (incidentKind === 'group_crash' ? 0.08 : 0.05)
  moderate += ratio * 0.1
  if (causes.includes('wet_road') && causes.includes('descending')) {
    serious += 0.05
    moderate += 0.1
  }
  if (causes.includes('runtime_fatigue')) {
    // Fatigue still raises crash severity, but it must not turn a long stage
    // race into an attrition cascade by itself.
    serious += 0.01
    moderate += 0.03
  }
  if (causes.includes('high_speed')) {
    serious += 0.02
    moderate += 0.05
  }
  serious = Math.min(0.3, serious)
  moderate = Math.min(0.55, moderate)
  if (roll < serious) return 'serious'
  if (roll < serious + moderate) return 'moderate'
  return 'minor'
}

function phase10CrashHealthOutcome(
  incidentKind                              ,
  crashSeverity                                  ,
  deterministicHash        ,
  riderId        ,
)                                     {
  const noInjury = (roll        )                                     => ({
    injuryOccurred: false,
    caseCode: null,
    severity: null,
    bodyPart: null,
    currentStageContinuation: 'unaffected',
    selectionBlockedAfterStage: false,
    currentStagePerformancePenaltyPoints: 0,
    additionalEnergyLossPoints: 0,
    deterministicRoll: roll,
    persistentAction: 'none',
    source: 'universal_phase10_crash_health_handoff_v1',
  })
  if (incidentKind === 'technical_incident' || incidentKind === 'exhaustion') {
    return noInjury(phase10DeterministicRoll(md5Hex(`${deterministicHash}:health:${riderId}`)))
  }

  const injuryRoll = phase10DeterministicRoll(
    md5Hex(`${deterministicHash}:health:${riderId}:injury`),
  )
  const injuryProbability =
    crashSeverity === 'minor'
      ? 0.12
      : crashSeverity === 'moderate'
        ? 0.3
        : 0.75
  if (injuryRoll >= injuryProbability) return noInjury(injuryRoll)

  const severityRoll = phase10DeterministicRoll(
    md5Hex(`${deterministicHash}:health:${riderId}:severity`),
  )
  let healthSeverity                    
  if (crashSeverity === 'serious' && incidentKind === 'individual_crash') {
    healthSeverity =
      severityRoll < 0.7
        ? 'major'
        : severityRoll < 0.95
          ? 'moderate'
          : 'minor'
  } else if (crashSeverity === 'serious') {
    healthSeverity =
      severityRoll < 0.3
        ? 'major'
        : severityRoll < 0.75
          ? 'moderate'
          : 'minor'
  } else if (crashSeverity === 'moderate') {
    healthSeverity =
      severityRoll < 0.02
        ? 'major'
        : severityRoll < 0.37
          ? 'moderate'
          : 'minor'
  } else {
    // Minor crashes should overwhelmingly be transient race incidents.
    healthSeverity = severityRoll < 0.05 ? 'moderate' : 'minor'
  }

  const caseRoll = phase10DeterministicRoll(
    md5Hex(`${deterministicHash}:health:${riderId}:case`),
  )
  let caseCode                                
  let bodyPart        
  if (healthSeverity === 'major') {
    if (caseRoll < 0.72) {
      caseCode = 'fracture'
      const parts = ['collarbone', 'wrist', 'ribs', 'hip']         
      bodyPart = parts[phase10IntegerFromHash(
        md5Hex(`${deterministicHash}:health:${riderId}:body`),
        0,
        parts.length - 1,
      )]
    } else {
      caseCode = 'concussion'
      bodyPart = 'head'
    }
  } else if (healthSeverity === 'moderate') {
    const choices = ['wrist_sprain', 'ankle_sprain', 'muscle_strain']         
    caseCode = choices[phase10IntegerFromHash(
      md5Hex(`${deterministicHash}:health:${riderId}:case-moderate`),
      0,
      choices.length - 1,
    )]
    bodyPart =
      caseCode === 'wrist_sprain'
        ? 'wrist'
        : caseCode === 'ankle_sprain'
          ? 'ankle'
          : ['thigh', 'shoulder', 'lower back'][phase10IntegerFromHash(
              md5Hex(`${deterministicHash}:health:${riderId}:body-moderate`),
              0,
              2,
            )]
  } else {
    caseCode = caseRoll < 0.8 ? 'road_rash' : 'muscle_strain'
    bodyPart =
      caseCode === 'road_rash'
        ? ['elbow', 'hip', 'knee', 'shoulder'][phase10IntegerFromHash(
            md5Hex(`${deterministicHash}:health:${riderId}:body-minor`),
            0,
            3,
          )]
        : ['thigh', 'shoulder'][phase10IntegerFromHash(
            md5Hex(`${deterministicHash}:health:${riderId}:body-minor-strain`),
            0,
            1,
          )]
  }

  const major = healthSeverity === 'major'
  return {
    injuryOccurred: true,
    caseCode,
    severity: healthSeverity,
    bodyPart,
    currentStageContinuation: major ? 'dnf' : 'continues_injured',
    selectionBlockedAfterStage: major,
    currentStagePerformancePenaltyPoints:
      healthSeverity === 'minor' ? 2.5 : healthSeverity === 'moderate' ? 8 : 100,
    additionalEnergyLossPoints:
      healthSeverity === 'minor' ? 0.75 : healthSeverity === 'moderate' ? 2.5 : 0,
    deterministicRoll: injuryRoll,
    persistentAction: 'create_health_case_after_finalization',
    source: 'universal_phase10_crash_health_handoff_v1',
  }
}

function phase10EffectiveSprintZoneKm(stage                     )         {
  const eligibleStage =
    stage.stageFormat === 'road_race' &&
    stage.finishType === 'flat_finish' &&
    !stage.summitFinish
  if (!eligibleStage) return 0
  const configured = stage.sprintZoneKm
  if (configured === null || configured === undefined) return 3
  return deterministicRound(clamp(configured, 0, 5), 6)
}

function phase10ProtectedSourceOfficialTime(
  baseReplayTimeline                         ,
  baseFinishResolution                           ,
  incidentKm        ,
  sourceDisplayCode               ,
  affectedRiderIds                   ,
)                {
  const sourceCode = sourceDisplayCode ?? 'P'
  const sourceCheckpoint = [...baseReplayTimeline.checkpoints]
    .filter(
      (checkpoint) =>
        checkpoint.raceProgress.kmFromStart <= incidentKm + 0.000001,
    )
    .at(-1)
  const sourceGroup = sourceCheckpoint?.groups.find(
    (group) => group.displayCode === sourceCode,
  )
  if (!sourceGroup) return null
  const affected = new Set(affectedRiderIds)
  const times = sourceGroup.riderIds
    .filter((riderId) => !affected.has(riderId))
    .map((riderId) =>
      baseFinishResolution.classification.find((row) => row.riderId === riderId),
    )
    .filter(
      (row)                                    =>
        Boolean(row && row.status === 'finished' && row.officialTimeSeconds !== null),
    )
    .map((row) => row.officialTimeSeconds          )
  if (times.length === 0) return null
  const counts = new Map                ()
  times.forEach((time) => {
    const key = deterministicRound(time, 6)
    counts.set(key, (counts.get(key) ?? 0) + 1)
  })
  return [...counts.entries()]
    .sort((left, right) => right[1] - left[1] || left[0] - right[0])[0]?.[0] ?? null
}

function phase10TechnicalSeverity(
  probability                                              ,
  hash        ,
  causes                   ,
  equipmentConditionPercent        ,
)                                   {
  const roll = phase10DeterministicRoll(hash)
  const ratio = Math.min(1, probability.finalProbability / 0.05)
  let serious = 0.07 + ratio * 0.13
  let moderate = 0.32 + ratio * 0.18
  if (equipmentConditionPercent < 50) {
    serious += 0.1
    moderate += 0.08
  } else if (equipmentConditionPercent < 75) {
    serious += 0.04
    moderate += 0.08
  }
  if (causes.includes('runtime_fatigue')) {
    serious += 0.03
    moderate += 0.05
  }
  serious = Math.min(0.35, serious)
  moderate = Math.min(0.58, moderate)
  if (roll < serious) return 'serious'
  if (roll < serious + moderate) return 'moderate'
  return 'minor'
}

function phase10IntegerFromHash(hash        , minimum        , maximum        )         {
  const roll = phase10DeterministicRoll(hash)
  return minimum + Math.floor(roll * (maximum - minimum + 1))
}

function phase10TimeLossRange(
  kind                              ,
  severity                                  ,
  technicalType                                              ,
)                            {
  if (kind === 'exhaustion') return [0, 0]
  if (kind === 'individual_crash') {
    return severity === 'minor' ? [15, 35] : severity === 'moderate' ? [36, 90] : [91, 180]
  }
  if (kind === 'group_crash') {
    return severity === 'minor' ? [20, 45] : severity === 'moderate' ? [46, 100] : [101, 210]
  }
  const ranges           
           
                                            
                                                                                   
     
    = {
    dropped_chain: { minor: [8, 18], moderate: [19, 35], serious: [36, 60] },
    puncture: { minor: [20, 35], moderate: [36, 60], serious: [61, 95] },
    wheel_damage: { minor: [35, 55], moderate: [56, 90], serious: [91, 140] },
    drivetrain_failure: { minor: [25, 50], moderate: [51, 95], serious: [96, 160] },
    bike_change: { minor: [60, 90], moderate: [91, 140], serious: [141, 220] },
  }
  return ranges[technicalType ?? 'puncture'][severity]
}

function phase10IncidentEnergyLoss(
  kind                              ,
  timeLossSeconds        ,
)         {
  if (kind === 'exhaustion') return 0
  const kindFactor =
    kind === 'technical_incident' ? 0.5 : kind === 'group_crash' ? 0.85 : 1
  return deterministicRound(
    clamp((timeLossSeconds / 30) * kindFactor, 0.5, 8),
    6,
  )
}

function phase10PreRaceAvailability(
  input                          ,
  riderReadiness                                          ,
  phase9                                ,
)                                                    {
  const readinessByRiderId = new Map(
    riderReadiness.map((row) => [row.riderId, row]         ),
  )
  return input.riders
    .map((rider)                                         => {
      const readiness = readinessByRiderId.get(rider.riderId)
      if (!readiness) {
        throw new Error(`Phase 10 pre-race availability missing readiness for ${rider.riderId}.`)
      }
      const persistedHealthCase = Boolean(
        rider.healthCase &&
          (rider.healthCase.status === 'active' ||
            rider.healthCase.status === 'recovering'),
      )
      const excessiveFatigue = readiness.components.effectiveFatigue >= 90
      const restriction                                     =
        persistedHealthCase
          ? 'persisted_health_case'
          : rider.availabilityStatus === 'not_fully_fit'
            ? 'not_fully_fit'
            : excessiveFatigue
              ? 'excessive_fatigue'
              : phase9.weather.severe
                ? 'severe_weather'
                : 'none'
      const source                                                   =
        !readiness.eligibleToStart && persistedHealthCase
          ? 'existing_health_system'
          : !readiness.eligibleToStart
            ? 'existing_start_status'
            : restriction !== 'none'
              ? 'existing_readiness_restriction'
              : 'none'
      return {
        riderId: rider.riderId,
        teamId: rider.teamId,
        acceptedRider: true,
        startStatus: readiness.startStatus,
        startAllowed: readiness.eligibleToStart,
        dns: !readiness.eligibleToStart,
        availabilityStatus: rider.availabilityStatus,
        restriction,
        healthCaseType: rider.healthCase?.caseType ?? null,
        healthCaseSeverity: rider.healthCase?.severity ?? null,
        healthSelectionBlocked: readiness.healthSelectionBlocked,
        source,
      }
    })
    .sort(
      (left, right) =>
        left.teamId.localeCompare(right.teamId) ||
        left.riderId.localeCompare(right.riderId),
    )
}

function phase10ReplayTeamStates(
  input                          ,
  riderStates                                      ,
)                                      {
  return input.teams
    .map((team)                           => {
      const rows = riderStates.filter((row) => row.teamId === team.teamId)
      return {
        teamId: team.teamId,
        activeRiderIds: rows
          .filter((row) => row.status === 'racing' || row.status === 'finished')
          .map((row) => row.riderId)
          .sort(),
        racingRiderCount: rows.filter((row) => row.status === 'racing').length,
        finishedRiderCount: rows.filter((row) => row.status === 'finished').length,
        dnsRiderCount: rows.filter((row) => row.status === 'dns').length,
        dnfRiderCount: rows.filter((row) => row.status === 'dnf').length,
        otlRiderCount: rows.filter((row) => row.status === 'otl').length,
      }
    })
    .sort((left, right) => left.teamId.localeCompare(right.teamId))
}

function phase10BuildExactEventReplayTimeline(
  input                          ,
  baseTimeline                         ,
  incidents                                           ,
  autonomousChase                                          = null,
)                          {
  if (!baseTimeline.active || incidents.length === 0) return baseTimeline

  const exactPoints = new Map 
           
                                                    
   ()
  const addPoint = (km        , suffix        )       => {
    const boundedKm = deterministicRound(
      clamp(km, 0, input.stage.distanceKm),
      6,
    )
    if (
      boundedKm <= 0.000001 ||
      boundedKm >= input.stage.distanceKm - 0.000001
    ) {
      return
    }
    const key = boundedKm.toFixed(6)
    if (!exactPoints.has(key)) exactPoints.set(key, { km: boundedKm, suffix })
  }

  incidents.forEach((incident, incidentIndex) => {
    addPoint(incident.kmFromStart, `incident-${incidentIndex + 1}`)
    const rejoinKm = incident.riderConsequences
      .filter((row) => row.temporarySeparation && row.expectedRejoinKm !== null)
      .reduce               (
        (maximum, row) =>
          maximum === null
            ? row.expectedRejoinKm
            : Math.max(maximum, row.expectedRejoinKm ?? maximum),
        null,
      )
    if (rejoinKm !== null) {
      addPoint(rejoinKm, `incident-${incidentIndex + 1}-rejoin`)
    }
  })
  autonomousChase?.mergeEvents.forEach((event, index) => {
    addPoint(event.kmFromStart, `incident-chase-merge-${index + 1}`)
  })
  autonomousChase?.teamRescueEvents.forEach((event, index) => {
    addPoint(event.pickupKm, `team-rescue-${index + 1}`)
  })

  if (exactPoints.size === 0) return baseTimeline

  const original = [...baseTimeline.checkpoints].sort(
    (left, right) =>
      left.raceProgress.kmFromStart - right.raceProgress.kmFromStart ||
      left.checkpointIndex - right.checkpointIndex,
  )
  const synthetic                              = []

  ;[...exactPoints.values()]
    .sort((left, right) => left.km - right.km || left.suffix.localeCompare(right.suffix))
    .forEach(({ km, suffix }) => {
      if (
        original.some(
          (checkpoint) =>
            Math.abs(checkpoint.raceProgress.kmFromStart - km) <= 0.000001,
        )
      ) {
        return
      }

      let previous = original[0]
      let next = original[original.length - 1]
      for (let index = 0; index < original.length; index += 1) {
        const checkpoint = original[index]
        if (checkpoint.raceProgress.kmFromStart < km - 0.000001) {
          previous = checkpoint
          continue
        }
        next = checkpoint
        break
      }
      if (!previous || !next || previous === next) return

      const distanceSpan = Math.max(
        0.000001,
        next.raceProgress.kmFromStart - previous.raceProgress.kmFromStart,
      )
      const interpolationFraction = clamp(
        (km - previous.raceProgress.kmFromStart) / distanceSpan,
        0,
        1,
      )
      const fraction = deterministicRound(
        km / Math.max(0.000001, input.stage.distanceKm),
        9,
      )
      const gapByDisplayCode = new Map(
        previous.gaps.map((gap) => {
          const nextGap = next.gaps.find(
            (candidate) =>
              candidate.groupCode === gap.groupCode &&
              candidate.displayCode === gap.displayCode,
          )
          const gapSeconds = nextGap
            ? deterministicRound(
                gap.gapSeconds +
                  (nextGap.gapSeconds - gap.gapSeconds) * interpolationFraction,
                6,
              )
            : gap.gapSeconds
          return [
            gap.displayCode,
            {
              ...gap,
              gapSeconds,
              officialTimeSeconds: null,
            }                                  ,
          ]         
        }),
      )
      const groups = previous.groups.map((group) => ({
        ...group,
        riderIds: [...group.riderIds],
      }))
      const gaps                            = []
      groups.forEach((group) => {
        const gap = gapByDisplayCode.get(group.displayCode)
        if (gap) gaps.push(gap)
      })
      const nextStateByRiderId = new Map(
        next.riderStates.map((state) => [state.riderId, state]         ),
      )
      const riderStates = previous.riderStates.map(
        (state)                            => {
          const nextState = nextStateByRiderId.get(state.riderId)
          const interpolatedEnergy = nextState
            ? deterministicRound(
                Math.max(
                  0,
                  state.energy +
                    (nextState.energy - state.energy) * interpolationFraction,
                ),
                6,
              )
            : state.energy
          const groupGap = state.displayCode
            ? gapByDisplayCode.get(state.displayCode)?.gapSeconds
            : undefined
          const inferredStartEnergy =
            state.liveEnergyPercent > 0
              ? (state.energy * 100) / state.liveEnergyPercent
              : 100
          return {
            ...state,
            energy: interpolatedEnergy,
            ...buildUniversalReplayEnergyDisplay(
              interpolatedEnergy,
              inferredStartEnergy,
            ),
            gapSeconds:
              groupGap !== undefined ? groupGap : state.gapSeconds,
            finishRank: null,
            officialTimeSeconds: null,
          }
        },
      )

      const phase = phase10PhaseForFraction(fraction)
      // Exact Phase-10 checkpoints can now sit between profile-driven terrain
      // events that belong to a neighbouring race phase. Commands are stable
      // within one phase, so resolve the nearest authoritative checkpoint for
      // the synthetic checkpoint's own phase instead of assuming either
      // adjacent checkpoint has the same phase. This preserves the command
      // contract without weakening replay synchronization validation.
      const activeCommandsSource = original
        .filter((checkpoint) => checkpoint.phase === phase)
        .sort(
          (left, right) =>
            Math.abs(left.raceProgress.kmFromStart - km) -
              Math.abs(right.raceProgress.kmFromStart - km) ||
            left.checkpointIndex - right.checkpointIndex,
        )[0]?.activeCommands ?? []

      synthetic.push({
        ...previous,
        checkpointId: `${input.stage.stageId}:phase10-exact:${suffix}:${km.toFixed(6)}`,
        checkpointIndex: -1,
        checkpointKind: 'event',
        phase,
        raceProgress: {
          fraction,
          percent: deterministicRound(fraction * 100, 6),
          kmFromStart: km,
        },
        groups,
        gaps,
        riderStates,
        teamStates: phase10ReplayTeamStates(input, riderStates),
        activeCommands: activeCommandsSource.map((command) => ({ ...command })),
        intermediateResults: previous.intermediateResults.map((row) => ({
          ...row,
          rankings: row.rankings.map((ranking) => ({ ...ranking })),
        })),
        incidents: [],
        commentary: [],
        finalResultsVisible: false,
      })
    })

  if (synthetic.length === 0) return baseTimeline

  const checkpoints = [...original, ...synthetic]
    .sort((left, right) => {
      const distanceOrder =
        left.raceProgress.kmFromStart - right.raceProgress.kmFromStart

      if (Math.abs(distanceOrder) > 0.000001) {
        return distanceOrder
      }

      const leftIsFinal =
        left.checkpointId === baseTimeline.finalCheckpointId
      const rightIsFinal =
        right.checkpointId === baseTimeline.finalCheckpointId

      // The authoritative final checkpoint must always remain the last
      // checkpoint at the finish kilometre. Competition points and other
      // calculated events at the finish still occur, but they precede the
      // final physical/result checkpoint.
      if (leftIsFinal !== rightIsFinal) {
        return leftIsFinal ? 1 : -1
      }

      // Existing replay checkpoints already carry the authoritative same-km
      // causal order from buildUniversalReplayTimeline (for example winner
      // finish -> explicit final-gap transition -> final results). Preserve
      // that order here instead of re-sorting event checkpoints by id, which
      // can reverse a physical transition and make riders appear to jump
      // between groups at the finish. Synthetic Phase-10 checkpoints are only
      // inserted at kilometres not already occupied by the base timeline, so
      // they do not need to displace an existing same-km checkpoint.
      if (left.checkpointIndex >= 0 && right.checkpointIndex >= 0) {
        return left.checkpointIndex - right.checkpointIndex
      }

      const checkpointKindOrder =
        (left.checkpointKind === 'base' ? -1 : 1) -
        (right.checkpointKind === 'base' ? -1 : 1)

      if (checkpointKindOrder !== 0) {
        return checkpointKindOrder
      }

      return left.checkpointId.localeCompare(right.checkpointId)
    })
    .map(
      (checkpoint, checkpointIndex)                            => ({
        ...checkpoint,
        checkpointIndex,
      }),
    )

  return {
    ...baseTimeline,
    baseCheckpointCount: checkpoints.filter(
      (checkpoint) => checkpoint.checkpointKind === 'base',
    ).length,
    eventCheckpointCount: checkpoints.filter(
      (checkpoint) => checkpoint.checkpointKind === 'event',
    ).length,
    checkpoints,
  }
}

function phase10NormalizeBehindPelotonDisplay(
  groups                                      ,
  gaps                                    ,
)   
                                                       
                                                   
                                                            
  {
  const gapByDisplayCode = new Map(
    gaps.map((gap) => [gap.displayCode, gap]         ),
  )
  const ordered = groups
    .map((group, sourceIndex) => ({
      group,
      sourceIndex,
      gap: gapByDisplayCode.get(group.displayCode),
    }))
    .sort(
      (left, right) =>
        (left.gap?.gapSeconds ?? 0) - (right.gap?.gapSeconds ?? 0) ||
        left.sourceIndex - right.sourceIndex,
    )
  const displayCodeByOldCode = new Map                ()
  let chaseNumber = 0
  ordered.forEach(({ group }) => {
    if (group.physicalPosition !== 'behind_peloton') {
      displayCodeByOldCode.set(group.displayCode, group.displayCode)
      return
    }
    chaseNumber += 1
    displayCodeByOldCode.set(group.displayCode, `C${chaseNumber}`)
  })

  const normalizedPairs = ordered.map(({ group, gap }) => {
    const displayCode = displayCodeByOldCode.get(group.displayCode) ?? group.displayCode
    const behindPeloton = group.physicalPosition === 'behind_peloton'
    return {
      group: {
        ...group,
        displayCode,
        colorKey: behindPeloton ? ('chasing_orange'         ) : group.colorKey,
        riderIds: [...group.riderIds],
      },
      gap: gap
        ? { ...gap, displayCode }
        : null,
    }
  })

  return {
    groups: normalizedPairs.map((row) => row.group),
    gaps: normalizedPairs
      .map((row) => row.gap)
      .filter((row)                                 => row !== null),
    displayCodeByOldCode,
  }
}

function phase10BuildFinalRoadGroups(
  baseTimeline                         ,
  classification                                       ,
  physicalGapByRiderId                              = new Map(),
)   
                                                       
                                                   
                                                           
                                                                            
  {
  const baseFinal = baseTimeline.checkpoints.at(-1)
  const baseIdentityByGap = new Map                                   ()
  baseFinal?.groups.forEach((group) => {
    const gap = baseFinal.gaps.find((row) => row.displayCode === group.displayCode)
    if (gap) baseIdentityByGap.set(deterministicRound(gap.gapSeconds, 6), group)
  })
  const finishedRows = classification.filter(
    (row) => row.status === 'finished' && row.gapSeconds !== null,
  )
  const rowsByGap = new Map                                      ()
  finishedRows.forEach((row) => {
    const key = deterministicRound(
      physicalGapByRiderId.get(row.riderId) ?? row.gapSeconds ?? 0,
      6,
    )
    const bucket = rowsByGap.get(key) ?? []
    bucket.push(row)
    rowsByGap.set(key, bucket)
  })
  let incidentGroupNumber = 0
  const groups                              = []
  const gaps                            = []
  const groupOrderByRiderId = new Map                ()
  const groupCodeByRiderId = new Map                                  ()
  ;[...rowsByGap.entries()]
    .sort((left, right) => left[0] - right[0])
    .forEach(([gapSeconds, rows], index) => {
      const baseIdentity = baseIdentityByGap.get(gapSeconds)
      if (!baseIdentity) incidentGroupNumber += 1
      const groupCode                           =
        baseIdentity?.groupCode ?? 'dropped_group'
      const displayCode = baseIdentity?.displayCode ?? `I${incidentGroupNumber}`
      const group                            = {
        groupCode,
        displayCode,
        physicalLineageId: baseIdentity?.physicalLineageId ?? null,
        physicalPosition:
          baseIdentity?.physicalPosition ??
          (gapSeconds <= 0 ? 'peloton' : 'behind_peloton'),
        colorKey: baseIdentity?.colorKey ?? 'dropped_gray',
        riderIds: rows.map((row) => row.riderId).sort(),
      }
      groups.push(group)
      gaps.push({
        groupCode,
        displayCode,
        gapSeconds,
        officialTimeSeconds: rows[0]?.officialTimeSeconds ?? null,
      })
      rows.forEach((row) => {
        groupOrderByRiderId.set(row.riderId, index + 1)
        groupCodeByRiderId.set(row.riderId, groupCode)
      })
    })
  const normalized = phase10NormalizeBehindPelotonDisplay(groups, gaps)
  return {
    groups: normalized.groups,
    gaps: normalized.gaps,
    groupOrderByRiderId,
    groupCodeByRiderId,
  }
}

export function resolveUniversalPhase10Incidents({ resume, limit,
  input,
  sourceInput,
  phase9,
  riderReadiness,
  roadCommandResolution,
  baseFinishResolution,
  baseReplayTimeline,
}   
                                          
                                                
                                                 
                                                                   
                                                                       
                                                          
                                                      
 )   
                                                   
                                                      
                                                  
  {
  const preRaceAvailability = phase10PreRaceAvailability(
    input,
    riderReadiness,
    phase9,
  )
  const readinessByRiderId = new Map(
    riderReadiness.map((row) => [row.riderId, row]         ),
  )
  const riderById = new Map(
    input.riders.map((row) => [row.riderId, row]         ),
  )
  const teamById = new Map(
    input.teams.map((row) => [row.teamId, row]         ),
  )
  const riderDisplayName = (riderId        )         => {
    const rider = riderById.get(riderId)
    if (!rider) return riderId
    const explicit = rider.snapshot.displayName?.trim()
    if (explicit) return explicit
    const joined = [rider.snapshot.firstName, rider.snapshot.lastName]
      .filter((value)                  => Boolean(value?.trim()))
      .join(' ')
      .trim()
    return joined || riderId
  }
  const riderTeamLabel = (riderId        )         => {
    const rider = riderById.get(riderId)
    if (!rider) return riderId
    const riderName = riderDisplayName(riderId)
    const teamName = teamById.get(rider.teamId)?.snapshot.teamName?.trim()
    return teamName ? `${riderName} (${teamName})` : riderName
  }
  const sourceRiderById = new Map(
    sourceInput.riders.map((row) => [row.riderId, row]         ),
  )
  const phase9TeamById = new Map(
    phase9.teams.map((row) => [row.teamId, row]         ),
  )
  const baseFinishByRiderId = new Map(
    baseFinishResolution.classification.map((row) => [row.riderId, row]         ),
  )
  const baseWinnerTime =
    baseFinishResolution.classification.find(
      (row) => row.status === 'finished' && row.rank === 1,
    )?.officialTimeSeconds ??
    Math.max(60, (input.stage.distanceKm / 40) * 3600)
  const modelEnabled = input.incidentModel?.enabled === true
  const maximumIncidentsForStage = phase10MaximumIncidentsForStage(input)
  const maximumIncidentsPerPhase = phase10MaximumIncidentsPerPhaseForStage(input)
  const maximumCrashEventsForStage = phase10MaximumCrashEventsForStage(input)
  if (!modelEnabled) {
    const classification = baseFinishResolution.classification
    const finalCheckpoint = baseReplayTimeline.checkpoints.at(-1)
    const statusByRiderId = Object.fromEntries(
      classification.map((row) => [row.riderId, row.status]),
    )                                                           
    const statusGroups                                =
      UNIVERSAL_PHASE10_OFFICIAL_STATUSES.map((status) => ({
        status,
        riderIds: classification
          .filter((row) => row.status === status)
          .map((row) => row.riderId)
          .sort(),
      }))
    const allStatusRiderIds = statusGroups.flatMap((row) => row.riderIds).sort()
    const acceptedRiderIds = input.riders.map((row) => row.riderId).sort()
    const winnerTime = classification.find(
      (row) => row.status === 'finished' && row.rank === 1,
    )?.officialTimeSeconds ?? null
    const timeLimitPercentage = phase10TimeLimitPercentage(input.stage)
    const summary                                  = {
      active: false,
      modelEnabled: false,
      preRaceAvailability,
      incidents: [],
      incidentCount: 0,
      individualCrashCount: 0,
      groupCrashCount: 0,
      technicalIncidentCount: 0,
      maximumIncidentsPerStage: maximumIncidentsForStage,
      maximumIncidentsPerPhase,
      incidentCountByPhase: { 1: 0, 2: 0, 3: 0, 4: 0 },
      globalCooldownSeconds: PHASE10_GLOBAL_COOLDOWN_SECONDS,
      riderCooldownSeconds: PHASE10_RIDER_COOLDOWN_SECONDS,
      autonomousChase: {
        active: false,
        modelVersion: 'autonomous_incident_team_rescue_v2',
        simulationStepKm: PHASE10_AUTONOMOUS_CHASE_STEP_KM,
        mergeToleranceSeconds: PHASE5_GROUP_MERGE_TOLERANCE_SECONDS,
        riderEpisodeCount: 0,
        rejoinedEpisodeCount: 0,
        nonRejoinedEpisodeCount: 0,
        groupMergeCount: 0,
        groupMergeKms: [],
        exactRejoinKms: [],
        totalChaseEnergyCostPoints: 0,
        teamRescueEventCount: 0,
        teamRescueHelperCount: 0,
        teamRescueHelpers: [],
      },
      sprintZone: {
        configuredKm: phase10EffectiveSprintZoneKm(input.stage),
        eligibleStage:
          input.stage.stageFormat === 'road_race' &&
          input.stage.finishType === 'flat_finish' &&
          !input.stage.summitFinish,
        protectedRiderCount: 0,
        protectedIncidentCount: 0,
        source: 'universal_phase10_sprint_zone_time_protection_v1',
      },
      healthHandoff: {
        injuryOutcomeCount: 0,
        continuingInjuredCount: 0,
        dnfInjuryCount: 0,
        persistentCaseCandidateCount: 0,
        persistentWritesPerformed: false,
        source: 'universal_phase10_crash_health_handoff_v1',
      },
      finalClassification: classification,
      finalRoadGroups:
        input.stage.stageFormat === 'road_race'
          ? finalCheckpoint?.groups ?? []
          : [],
      finalRoadGaps:
        input.stage.stageFormat === 'road_race'
          ? finalCheckpoint?.gaps ?? []
          : [],
      statusGroups,
      statusByRiderId,
      allAcceptedRidersHaveExactlyOneStatus:
        classification.length === input.riders.length &&
        new Set(classification.map((row) => row.riderId)).size === input.riders.length,
      allAcceptedRidersPresentInStatusGroups:
        allStatusRiderIds.length === acceptedRiderIds.length &&
        allStatusRiderIds.every((id, index) => id === acceptedRiderIds[index]),
      everyIncidentRiderRemainsTracked: true,
      timeLimit: {
        percentage: timeLimitPercentage,
        enforced: false,
        winnerTimeSeconds: winnerTime,
        cutoffTimeSeconds:
          winnerTime === null
            ? null
            : deterministicRound(winnerTime * (1 + timeLimitPercentage / 100), 6),
        source: 'universal_phase10_time_limit_v1',
      },
      persistentHealthWritesPerformed: false,
      directDatabaseWritesPerformed: false,
      deterministic: true,
      modelVersion: 'universal_phase_10_incidents_v4',
    }
    return {
      summary,
      finishResolution: baseFinishResolution,
      replayTimeline: baseReplayTimeline,
    }
  }
  const weatherMultiplier = phase9.weather.incidentRiskMultiplier
  const weatherRelated = weatherMultiplier > 1.000001 || phase9.weather.severe
  const normalizedWeatherCondition = (input.weather?.condition ?? '').trim().toLowerCase()
  const wetWeather =
    (input.weather?.precipitationMm ?? 0) > 0.05 ||
    (input.weather?.rainProbabilityPct ?? 0) >= 50 ||
    ['rain', 'rainy', 'showers', 'shower', 'storm', 'heavy_rain', 'sleet', 'snow'].includes(
      normalizedWeatherCondition,
    )
  const incidents                                   = []
  // Exhaustion requires continuous low-energy exposure, not a single finish reading.
  const lowEnergySinceSecondByRiderId = new Map                ()
  const nextRiderEligibleSecondById = new Map                ()
  const nextRiderEligibleKmById = new Map                ()
  const permanentlyUnavailableRiderIds = new Set        ()
  const incidentCountByPhase                                      = {
    1: 0,
    2: 0,
    3: 0,
    4: 0,
  }
  let nextGlobalEligibleSecond = 0

  // Incident ticks progress strictly forward. Keep a monotone cursor instead
  // of rescanning all replay frames thousands of times per mountain stage.
  let incidentCheckpointCursor = 0
  const checkpointForFraction = (fraction        )                            => {
    const checkpoints = baseReplayTimeline.checkpoints
    if (checkpoints.length === 0) {
      throw new Error('Phase 10 requires at least one replay checkpoint.')
    }
    while (
      incidentCheckpointCursor + 1 < checkpoints.length &&
      checkpoints[incidentCheckpointCursor + 1].raceProgress.fraction <= fraction + 0.000001
    ) {
      incidentCheckpointCursor += 1
    }
    return checkpoints[incidentCheckpointCursor]
  }

  // A long mountain stage can evaluate thousands of 30-second incident ticks.
  // Index immutable commands and checkpoint riders once instead of linearly
  // rescanning every rider and group on every individual candidate.
  const commandByRiderId = new Map(
    roadCommandResolution.riders.map((row) => [row.riderId, row]         ),
  )
  const checkpointRiderIndex = new WeakMap                                                                   ()
  const checkpointGroupIndex = new WeakMap                                                                   ()
  const riderIndexFor = (checkpoint                           ) => {
    let index = checkpointRiderIndex.get(checkpoint)
    if (!index) {
      index = new Map(checkpoint.riderStates.map((row) => [row.riderId, row]         ))
      checkpointRiderIndex.set(checkpoint, index)
    }
    return index
  }
  const groupIndexFor = (checkpoint                           ) => {
    let index = checkpointGroupIndex.get(checkpoint)
    if (!index) {
      index = new Map()
      for (const group of checkpoint.groups) {
        for (const riderId of group.riderIds) {
          if (!index.has(riderId)) index.set(riderId, group)
        }
      }
      checkpointGroupIndex.set(checkpoint, index)
    }
    return index
  }
  const commandIntensityFor = (
    riderId        ,
    phase                     ,
  )         => {
    if (!roadCommandResolution.active) return 1
    const rider = commandByRiderId.get(riderId)
    const phaseRow = rider?.phases.find((row) => row.phaseNumber === phase)
    return phaseRow?.commandEffect.roleAdjustedEffortMultiplier ?? 1
  }

  const runtimeFatigueFor = (
    riderId        ,
    checkpoint                           ,
  )         => {
    const readiness = readinessByRiderId.get(riderId)
    const state = riderIndexFor(checkpoint).get(riderId)
    if (!readiness || !state) return 0
    const startEnergy = Math.max(1, readiness.fatigueBalance.startEnergy)
    const energySpent = Math.max(0, startEnergy - state.energy)
    return deterministicRound(
      clamp(
        readiness.components.effectiveFatigue +
          (energySpent / startEnergy) * 45,
        0,
        100,
      ),
      6,
    )
  }

                    
                                               
                             
                                        
                                       
                                             
                                                                      
                         
                         
                                      
                                   
                                              
                                                 
   

  const addCauses = ({
    runtimeFatigue,
    gradient,
    speed,
    condition,
    support,
    command,
    kind,
  }   
                                   
                             
                          
                              
                            
                            
                                               
   )                    => {
    const causes           = []
    if (wetWeather) causes.push('wet_road')
    else if (phase9.weather.severe) causes.push('severe_weather')
    if (runtimeFatigue >= 50) causes.push('runtime_fatigue')
    if (gradient <= -2) causes.push('descending')
    if (speed >= 45) causes.push('high_speed')
    if (kind === 'technical_incident' && condition < 90) causes.push('equipment_condition')
    if (support < 0.999) causes.push('team_staff_asset_support')
    if (command > 1.05) causes.push('high_command_intensity')
    if (command < 0.95) causes.push('risk_avoidance')
    return causes.sort()
  }

  const isRiderIncidentEligible = (
    riderId        ,
    raceSecond        ,
    kmFromStart        ,
  )          =>
    !permanentlyUnavailableRiderIds.has(riderId) &&
    raceSecond >= (nextRiderEligibleSecondById.get(riderId) ?? 0) &&
    kmFromStart >= (nextRiderEligibleKmById.get(riderId) ?? 0) - 0.000001

  const phase10RaceSituationFor = ({
    kind,
    sourceDisplayCode,
    progressFraction,
    phase,
    gradient,
    baseSpeedKmh,
    groupSize,
    checkpoint,
  }   
                                               
                                             
                                     
                                       
                             
                                 
                              
                                                  
       
                                    
                               
                                        
                                    
  ) => {
    const isPeloton = sourceDisplayCode === 'P'
    const frontGroupActive = checkpoint.groups.some(
      (group) =>
        group.physicalPosition === 'ahead_of_peloton' &&
        group.riderIds.length > 0,
    )
    const activePelotonChase =
      input.stage.stageFormat === 'road_race' &&
      isPeloton &&
      phase === 4 &&
      frontGroupActive
    const lateFlatSprint =
      input.stage.stageFormat === 'road_race' &&
      isPeloton &&
      input.stage.terrainType === 'flat' &&
      baseFinishResolution.finishMode === 'flat_sprint' &&
      progressFraction >= 0.9 &&
      groupSize >= 12

    let currentSpeedKmh = baseSpeedKmh
    if (gradient < -1) {
      currentSpeedKmh += Math.min(22, Math.abs(gradient) * 3)
    }
    if (activePelotonChase) currentSpeedKmh += 6
    if (lateFlatSprint) currentSpeedKmh += 12
    currentSpeedKmh = deterministicRound(clamp(currentSpeedKmh, 20, 80), 6)

    let multiplier = 1
    if (activePelotonChase) {
      multiplier *=
        kind === 'group_crash'
          ? 2.4
          : kind === 'individual_crash'
            ? 1.45
            : 1.2
    }
    if (lateFlatSprint) {
      multiplier *=
        kind === 'group_crash'
          ? 4.5
          : kind === 'individual_crash'
            ? 1.9
            : 1.15
    }

    return {
      currentSpeedKmh,
      multiplier: deterministicRound(clamp(multiplier, 0.6, 6), 6),
      activePelotonChase,
      lateFlatSprint,
    }
  }


  if (resume) {
    incidents.push(...resume.incidents)
    Object.assign(incidentCountByPhase, resume.counts)
    nextGlobalEligibleSecond = resume.global
    incidentCheckpointCursor = resume.cursor
    for (const [id, value] of resume.low) lowEnergySinceSecondByRiderId.set(id,value)
    for (const [id, value] of resume.seconds) nextRiderEligibleSecondById.set(id,value)
    for (const [id, value] of resume.km) nextRiderEligibleKmById.set(id,value === null ? Infinity : value)
    for (const id of resume.out) permanentlyUnavailableRiderIds.add(id)
  }
  let remaining = limit
  const lastTickSecond = Math.max(30, Math.floor(baseWinnerTime / 30) * 30)
  for (
    let raceSecond = resume?.second ?? 30;
    raceSecond <= lastTickSecond && incidents.length < maximumIncidentsForStage;
    raceSecond += 30
  ) {

    if (remaining-- === 0) {
      return {partial: {
        second: raceSecond, incidents, counts:incidentCountByPhase,
        global:nextGlobalEligibleSecond, cursor:incidentCheckpointCursor,
        low:[...lowEnergySinceSecondByRiderId], seconds:[...nextRiderEligibleSecondById],
        km:[...nextRiderEligibleKmById], out:[...permanentlyUnavailableRiderIds]
      }}
    }
    if (raceSecond < nextGlobalEligibleSecond) continue
    const progressFraction = clamp(raceSecond / baseWinnerTime, 0, 1)
    const kmFromStart = deterministicRound(input.stage.distanceKm * progressFraction, 6)
    if (raceSecond <= 60 || kmFromStart <= 1 || input.stage.distanceKm - kmFromStart <= 0.5) {
      continue
    }
    const phase = phase10PhaseForFraction(progressFraction)
    if (incidentCountByPhase[phase] >= maximumIncidentsPerPhase[phase]) {
      continue
    }
    const checkpoint = checkpointForFraction(progressFraction)
    const gradient = phase10GradientAtKm(input.stage, kmFromStart)
    const baseAverageSpeedKmh = deterministicRound(
      input.stage.distanceKm / Math.max(baseWinnerTime / 3600, 0.01),
      6,
    )
    const candidates              = []
    const crashEventsSoFar = incidents.filter(
      (incident) =>
        incident.incidentKind === 'individual_crash' ||
        incident.incidentKind === 'group_crash',
    ).length

    const racingStates = checkpoint.riderStates.filter(
      (state) =>
        state.status === 'racing' &&
        readinessByRiderId.get(state.riderId)?.eligibleToStart &&
        isRiderIncidentEligible(state.riderId, raceSecond, kmFromStart),
    )

    racingStates.forEach((state) => {
      const rider = riderById.get(state.riderId)
      if (!rider) return
      const group = groupIndexFor(checkpoint).get(state.riderId)
      const groupSize = group?.riderIds.length ?? 1
      const runtimeFatigue = runtimeFatigueFor(state.riderId, checkpoint)
      const sourceRider = sourceRiderById.get(state.riderId)
      const canonicalPreparationIncidentMultiplier = clamp(
        sourceRider?.preparationModifiers?.incidentRiskMultiplier ?? 1,
        0.7,
        1.4,
      )
      const teamPreparationIncidentMultiplier = clamp(
        phase9TeamById.get(rider.teamId)?.incidentRiskMultiplier ?? 1,
        0.7,
        1.4,
      )
      const supportMultiplier = deterministicRound(
        clamp(
          canonicalPreparationIncidentMultiplier * teamPreparationIncidentMultiplier,
          0.7,
          1.4,
        ),
        6,
      )
      const commandIntensity = commandIntensityFor(state.riderId, phase)
      const condition = clamp(
        rider.preparationModifiers?.equipmentConditionPercent ?? 100,
        0,
        100,
      )
      // Race-specific inability to continue, not a stage-finish energy threshold.
      // Allow recovery if energy rises; never abandon in the final sprint.
      const severeDepletion =
        input.stage.stageFormat === 'road_race' &&
        input.stage.distanceKm >= 60 &&
        progressFraction >= 0.35 &&
        progressFraction < 0.99 &&
        state.energy <= 15 &&
        runtimeFatigue >= 83
      if (!severeDepletion) {
        lowEnergySinceSecondByRiderId.delete(state.riderId)
      } else {
        if (!lowEnergySinceSecondByRiderId.has(state.riderId)) {
          lowEnergySinceSecondByRiderId.set(state.riderId, raceSecond)
        }
        const depletionSeconds =
          raceSecond - (lowEnergySinceSecondByRiderId.get(state.riderId) ?? raceSecond)
        if (depletionSeconds >= 240) {
          const terrainStress =
            gradient >= 3 ? 1.8 :
            input.stage.terrainType === 'mountain' ? 1.5 :
            input.stage.terrainType === 'cobbled' ? 1.2 : 1
          const probability = calculateUniversalPhase10IncidentProbability({
            incidentKind: 'exhaustion',
            tickSeconds: 30,
            weatherMultiplier,
            currentSpeedKmh: baseAverageSpeedKmh,
            gradientPercent: gradient,
            groupSize,
            runtimeFatigue,
            resistance: rider.resistance,
            raceIq: rider.raceIQ,
            preparationSupportMultiplier: supportMultiplier,
            commandIntensityMultiplier: commandIntensity,
            raceSituationMultiplier: terrainStress,
          })
          const hash = md5Hex([
            input.engine.deterministicSeed, input.race.raceId,
            input.stage.stageId, 'phase10', 'exhaustion',
            incidents.length, raceSecond, state.riderId,
          ].join('|'))
          const roll = phase10DeterministicRoll(hash)
          if (roll < probability.finalProbability) {
            candidates.push({
              kind: 'exhaustion',
              entityId: state.riderId,
              riderIds: [state.riderId],
              teamIds: [state.teamId],
              sourceDisplayCode: state.displayCode,
              probability, roll, hash,
              causes: ['sustained_energy_depletion', 'runtime_fatigue'],
              runtimeFatigue,
              equipmentConditionPercent: condition,
              mechanicalTimeLossMultiplier: 1,
            })
          }
        }
      }
      ;(['individual_crash', 'technical_incident']         ).forEach((kind) => {
        if (
          kind === 'individual_crash' &&
          crashEventsSoFar >= maximumCrashEventsForStage
        ) {
          return
        }

        const situation = phase10RaceSituationFor({
          kind,
          sourceDisplayCode: state.displayCode,
          progressFraction,
          phase,
          gradient,
          baseSpeedKmh: baseAverageSpeedKmh,
          groupSize,
          checkpoint,
        })
        const probability = calculateUniversalPhase10IncidentProbability({
          incidentKind: kind,
          tickSeconds: 30,
          weatherMultiplier,
          currentSpeedKmh: situation.currentSpeedKmh,
          gradientPercent: gradient,
          groupSize,
          runtimeFatigue,
          resistance: rider.resistance,
          raceIq: rider.raceIQ,
          preparationSupportMultiplier: supportMultiplier,
          commandIntensityMultiplier: commandIntensity,
          raceSituationMultiplier: situation.multiplier,
          equipmentConditionPercent: condition,
          mechanicalIncidentRiskMultiplier:
            rider.preparationModifiers?.mechanicalIncidentRiskMultiplier ?? 1,
        })
        const hash = md5Hex(
          [
            input.engine.deterministicSeed,
            input.race.raceId,
            input.stage.stageId,
            'phase10',
            kind,
            incidents.length,
            raceSecond,
            state.riderId,
          ].join('|'),
        )
        const roll = phase10DeterministicRoll(hash)
        if (roll >= probability.finalProbability) return
        const causes = addCauses({
          runtimeFatigue,
          gradient,
          speed: situation.currentSpeedKmh,
          condition,
          support: supportMultiplier,
          command: commandIntensity,
          kind,
        })
        const contextualCauses = [...causes]
        if (situation.activePelotonChase) contextualCauses.push('peloton_chase')
        if (situation.lateFlatSprint) contextualCauses.push('sprint_congestion')
        candidates.push({
          kind,
          entityId: state.riderId,
          riderIds: [state.riderId],
          teamIds: [state.teamId],
          sourceDisplayCode: state.displayCode,
          probability,
          roll,
          hash,
          causes: Array.from(new Set(contextualCauses)).sort(),
          runtimeFatigue,
          equipmentConditionPercent: condition,
          mechanicalTimeLossMultiplier: clamp(
            rider.preparationModifiers?.mechanicalTimeLossMultiplier ?? 1,
            0.82,
            1,
          ),
        })
      })
    })

    if (
      input.stage.stageFormat === 'road_race' &&
      crashEventsSoFar < maximumCrashEventsForStage
    ) {
      checkpoint.groups
        .filter((group) => group.riderIds.length >= 6)
        .forEach((group) => {
          const riders = group.riderIds
            .filter((id) => isRiderIncidentEligible(id, raceSecond, kmFromStart))
            .map((id) => riderById.get(id))
            .filter((row)                             => Boolean(row))
          if (riders.length < 6) return
          const runtimeFatigue = deterministicRound(
            riders.reduce(
              (sum, rider) => sum + runtimeFatigueFor(rider.riderId, checkpoint),
              0,
            ) / riders.length,
            6,
          )
          const resistance =
            riders.reduce((sum, rider) => sum + rider.resistance, 0) / riders.length
          const raceIq =
            riders.reduce((sum, rider) => sum + rider.raceIQ, 0) / riders.length
          const support =
            riders.reduce((sum, rider) => {
              const sourceRider = sourceRiderById.get(rider.riderId)
              const canonicalPreparationIncidentMultiplier = clamp(
                sourceRider?.preparationModifiers?.incidentRiskMultiplier ?? 1,
                0.7,
                1.4,
              )
              const teamPreparationIncidentMultiplier = clamp(
                phase9TeamById.get(rider.teamId)?.incidentRiskMultiplier ?? 1,
                0.7,
                1.4,
              )
              return (
                sum +
                clamp(
                  canonicalPreparationIncidentMultiplier *
                    teamPreparationIncidentMultiplier,
                  0.7,
                  1.4,
                )
              )
            }, 0) / riders.length
          const command =
            riders.reduce(
              (sum, rider) => sum + commandIntensityFor(rider.riderId, phase),
              0,
            ) / riders.length
          const situation = phase10RaceSituationFor({
            kind: 'group_crash',
            sourceDisplayCode: group.displayCode,
            progressFraction,
            phase,
            gradient,
            baseSpeedKmh: baseAverageSpeedKmh,
            groupSize: riders.length,
            checkpoint,
          })
          const probability = calculateUniversalPhase10IncidentProbability({
            incidentKind: 'group_crash',
            tickSeconds: 30,
            weatherMultiplier,
            currentSpeedKmh: situation.currentSpeedKmh,
            gradientPercent: gradient,
            groupSize: riders.length,
            runtimeFatigue,
            resistance,
            raceIq,
            preparationSupportMultiplier: support,
            commandIntensityMultiplier: command,
            raceSituationMultiplier: situation.multiplier,
          })
          const entityId = `${group.displayCode}:${riders.map((r) => r.riderId).sort().join(',')}`
          const hash = md5Hex(
            [
              input.engine.deterministicSeed,
              input.race.raceId,
              input.stage.stageId,
              'phase10',
              'group_crash',
              incidents.length,
              raceSecond,
              entityId,
            ].join('|'),
          )
          const roll = phase10DeterministicRoll(hash)
          if (roll >= probability.finalProbability) return
          const causes = addCauses({
            runtimeFatigue,
            gradient,
            speed: situation.currentSpeedKmh,
            condition: 100,
            support,
            command,
            kind: 'group_crash',
          })
          const contextualCauses = [...causes]
          if (situation.activePelotonChase) contextualCauses.push('peloton_chase')
          if (situation.lateFlatSprint) contextualCauses.push('sprint_congestion')
          candidates.push({
            kind: 'group_crash',
            entityId,
            riderIds: riders.map((rider) => rider.riderId).sort(),
            teamIds: Array.from(new Set(riders.map((rider) => rider.teamId))).sort(),
            sourceDisplayCode: group.displayCode,
            probability,
            roll,
            hash,
            causes: Array.from(new Set(contextualCauses)).sort(),
            runtimeFatigue,
            equipmentConditionPercent: 100,
            mechanicalTimeLossMultiplier: 1,
          })
        })
    }

    const selected = candidates
      .slice()
      .sort(
        (left, right) =>
          left.roll / Math.max(left.probability.finalProbability, 1e-12) -
            right.roll / Math.max(right.probability.finalProbability, 1e-12) ||
          left.kind.localeCompare(right.kind) ||
          left.entityId.localeCompare(right.entityId),
      )[0]
    if (!selected) continue

    let affectedRiderIds                   
    if (selected.kind === 'group_crash') {
      const maxAffected = Math.min(6, selected.riderIds.length)
      const countHash = md5Hex(`${selected.hash}|affected_count`)
      const affectedCount = phase10IntegerFromHash(countHash, 2, maxAffected)
      affectedRiderIds = selected.riderIds
        .slice()
        .sort((left, right) => {
          const leftHash = md5Hex(`${selected.hash}|member|${left}`)
          const rightHash = md5Hex(`${selected.hash}|member|${right}`)
          return leftHash.localeCompare(rightHash) || left.localeCompare(right)
        })
        .slice(0, affectedCount)
        .sort()
    } else {
      affectedRiderIds = selected.riderIds
    }

    const technicalType =
      selected.kind === 'technical_incident'
        ? phase10TechnicalType(
            md5Hex(`${selected.hash}|technical_type`),
            selected.equipmentConditionPercent,
          )
        : null
    const severity =
      selected.kind === 'exhaustion'
        ? 'serious'         
        : selected.kind === 'technical_incident'
        ? phase10TechnicalSeverity(
            selected.probability,
            md5Hex(`${selected.hash}|severity`),
            selected.causes,
            selected.equipmentConditionPercent,
          )
        : phase10CrashSeverity(
            selected.kind,
            selected.probability,
            md5Hex(`${selected.hash}|severity`),
            selected.causes,
          )
    const [minimumTimeLoss, maximumTimeLoss] = phase10TimeLossRange(
      selected.kind,
      severity,
      technicalType,
    )
    let timeLossSeconds = phase10IntegerFromHash(
      md5Hex(`${selected.hash}|time_loss`),
      minimumTimeLoss,
      maximumTimeLoss,
    )
    if (selected.kind === 'technical_incident') {
      timeLossSeconds = Math.max(
        1,
        Math.round(timeLossSeconds * selected.mechanicalTimeLossMultiplier),
      )
    }
    const remainingKm = Math.max(0, input.stage.distanceKm - kmFromStart)
    const incidentNumber = incidents.length + 1
    const incidentId = `${input.stage.stageId}:phase10:${incidentNumber}:${selected.hash.slice(0, 12)}`
    const sprintZoneKm = phase10EffectiveSprintZoneKm(input.stage)
    const sprintZoneEligibleIncident =
      sprintZoneKm > 0 &&
      input.stage.stageFormat === 'road_race' &&
      remainingKm <= sprintZoneKm + 0.000001
    const protectedSourceOfficialTimeSeconds = sprintZoneEligibleIncident
      ? phase10ProtectedSourceOfficialTime(
          baseReplayTimeline,
          baseFinishResolution,
          kmFromStart,
          selected.sourceDisplayCode,
          affectedRiderIds,
        )
      : null
    const riderConsequences = affectedRiderIds.map(
      (riderId)                                           => {
        const rider = riderById.get(riderId)
        if (!rider) throw new Error(`Phase 10 incident rider missing: ${riderId}.`)
        const healthOutcome = phase10CrashHealthOutcome(
          selected.kind,
          severity,
          selected.hash,
          riderId,
        )
        const teamTimeTrialFormat =
          input.stage.stageFormat === 'team_time_trial' ||
          input.stage.stageFormat === 'pair_time_trial'
        const healthDnf =
          healthOutcome.currentStageContinuation === 'dnf' &&
          !teamTimeTrialFormat
        // A severe mechanical breakdown on critically worn equipment can
        // independently force a withdrawal. This is not a medical injury and
        // uses a separate deterministic draw so identical race seeds replay.
        // Normal punctures and repairable incidents still permit continuing.
        const mechanicalDnf =
          selected.kind === 'technical_incident' &&
          severity === 'serious' &&
          selected.equipmentConditionPercent < 25 &&
          !teamTimeTrialFormat &&
          phase10DeterministicRoll(
            md5Hex(`${selected.hash}:irreparable-mechanical:${riderId}`),
          ) < 0.3
        const statusImpact                     =
          healthDnf || mechanicalDnf || selected.kind === 'exhaustion'
            ? 'dnf' : 'finished'
        const createsPhysicalRoadSeparation =
          input.stage.stageFormat === 'road_race' &&
          statusImpact === 'finished' &&
          timeLossSeconds > PHASE5_GROUP_MERGE_TOLERANCE_SECONDS
        // v10d/v10e deliberately does not decide recovery here. Every real road
        // separation enters the autonomous chase simulation after the complete
        // incident set is known. That simulation discovers whether/when the
        // rider catches the target group and what gap remains if the catch fails.
        const provisionalTimePenaltySeconds =
          statusImpact === 'dnf' || teamTimeTrialFormat
            ? 0
            : createsPhysicalRoadSeparation
              ? timeLossSeconds
              : 0
        const sprintProtectionApplied =
          statusImpact === 'finished' &&
          sprintZoneEligibleIncident &&
          protectedSourceOfficialTimeSeconds !== null
        return {
          riderId,
          teamId: rider.teamId,
          energyLossPoints: deterministicRound(
            phase10IncidentEnergyLoss(selected.kind, timeLossSeconds) +
              healthOutcome.additionalEnergyLossPoints,
            6,
          ),
          timePenaltySeconds: provisionalTimePenaltySeconds,
          movedToLaterGroup: createsPhysicalRoadSeparation,
          temporarySeparation: false,
          expectedRejoinKm: null,
          actualRejoinKm: null,
          chaseEnergyCostPoints: 0,
          recoveryTargetDisplayCode: createsPhysicalRoadSeparation
            ? selected.sourceDisplayCode ?? 'P'
            : null,
          finalGapToTargetSeconds: createsPhysicalRoadSeparation
            ? timeLossSeconds
            : 0,
          healthOutcome,
          sprintZoneProtection: {
            eligible: sprintZoneEligibleIncident,
            applied: sprintProtectionApplied,
            zoneKm: sprintZoneKm,
            protectedOfficialTimeSeconds: sprintProtectionApplied
              ? protectedSourceOfficialTimeSeconds
              : null,
            sourceDisplayCode: selected.sourceDisplayCode,
            source: 'universal_phase10_sprint_zone_time_protection_v1',
          },
          statusImpact,
        }
      },
    )
    const incidentType =
      selected.kind === 'exhaustion'
        ? 'exhaustion'
        : selected.kind === 'technical_incident'
        ? technicalType ?? 'technical_incident'
        : weatherRelated
          ? `weather_related_${selected.kind}`
          : selected.kind
    const title =
      selected.kind === 'exhaustion'
        ? 'Rider abandons from exhaustion'
        : selected.kind === 'individual_crash'
        ? 'Rider crash'
        : selected.kind === 'group_crash'
          ? 'Group crash'
          : technicalType === 'puncture'
            ? 'Puncture'
            : technicalType === 'bike_change'
              ? 'Bike change'
              : 'Technical problem'
    const dnfCount = riderConsequences.filter((row) => row.statusImpact === 'dnf').length
    const injuryOutcomes = riderConsequences
      .map((row) => row.healthOutcome)
      .filter((outcome) => outcome.injuryOccurred)
    const incidentHealthSeverityHint                            =
      injuryOutcomes.some((outcome) => outcome.severity === 'major')
        ? 'major'
        : injuryOutcomes.some((outcome) => outcome.severity === 'moderate')
          ? 'moderate'
          : injuryOutcomes.some((outcome) => outcome.severity === 'minor')
            ? 'minor'
            : null
    const incidentHealthSubtypeHint =
      injuryOutcomes.find((outcome) => outcome.caseCode !== null)?.caseCode ?? null
    const affectedLabels = affectedRiderIds.map(riderTeamLabel)
    const roundedIncidentKm = Math.round(kmFromStart)
    const description =
      selected.kind === 'exhaustion'
        ? `${affectedLabels[0]} abandons from sustained exhaustion after ${roundedIncidentKm} km; energy reserves and accumulated fatigue prevent continuing.`
        : selected.kind === 'group_crash'
        ? `Group crash at ${roundedIncidentKm} km involving ${affectedLabels.join(', ')}. All ${affectedRiderIds.length} affected riders lose ${timeLossSeconds} seconds${dnfCount > 0 ? `; ${dnfCount} rider${dnfCount === 1 ? '' : 's'} abandon` : ''}.`
        : selected.kind === 'individual_crash'
          ? `${affectedLabels[0]} crashes at ${roundedIncidentKm} km and loses ${timeLossSeconds} seconds${dnfCount > 0 ? '; the rider abandons the race' : ''}.`
          : `${affectedLabels[0]} suffers ${technicalType === 'puncture' ? 'a puncture' : technicalType === 'bike_change' ? 'a bike change' : 'a technical problem'} at ${roundedIncidentKm} km and loses ${timeLossSeconds} seconds.`
    const incident                                 = {
      incidentId,
      incidentKind: selected.kind,
      incidentType,
      severity,
      technicalType,
      phase,
      raceSecond,
      kmFromStart,
      progressFraction: deterministicRound(progressFraction, 6),
      probability: selected.probability,
      deterministicRoll: selected.roll,
      deterministicHash: selected.hash,
      weatherRelated,
      causes: selected.causes,
      sourceDisplayCode: selected.sourceDisplayCode,
      timeLossSeconds,
      riderIds: affectedRiderIds,
      teamIds: Array.from(
        new Set(
          affectedRiderIds
            .map((id) => riderById.get(id)?.teamId)
            .filter((id)               => Boolean(id)),
        ),
      ).sort(),
      riderConsequences,
      title,
      description,
      healthCaseEligible: injuryOutcomes.length > 0,
      healthSeverityHint: incidentHealthSeverityHint,
      healthSubtypeHint: incidentHealthSubtypeHint,
      persistentHealthOutcome: 'application_health_system_after_finalization',
    }
    incidents.push(incident)
    incidentCountByPhase[phase] += 1
    affectedRiderIds.forEach((id) => {
      nextRiderEligibleSecondById.set(
        id,
        raceSecond + PHASE10_RIDER_COOLDOWN_SECONDS,
      )
    })
    riderConsequences
      .filter((row) => row.statusImpact === 'dnf')
      .forEach((row) => {
        permanentlyUnavailableRiderIds.add(row.riderId)
        nextRiderEligibleKmById.set(row.riderId, Number.POSITIVE_INFINITY)
      })

    // The 900-second cooldown is real, but a rider who is still physically
    // detached by an unresolved incident cannot suffer a second peloton/group
    // incident before rejoining. Re-evaluate the authoritative autonomous
    // chase after each physical separation so a successfully rejoined rider
    // becomes eligible again once both the time and physical constraints clear.
    if (
      input.stage.stageFormat === 'road_race' &&
      riderConsequences.some(
        (row) => row.movedToLaterGroup && row.statusImpact === 'finished',
      )
    ) {
      const provisionalAutonomousChase = phase10BuildAutonomousIncidentChase({
        input,
        riderReadiness,
        baseReplayTimeline,
        baseFinishResolution,
        incidents,
      })
      incidents.forEach((generatedIncident) => {
        generatedIncident.riderConsequences.forEach((row) => {
          if (!row.movedToLaterGroup || row.statusImpact !== 'finished') return
          const episode = provisionalAutonomousChase.episodeByKey.get(
            phase10EpisodeKey(generatedIncident.incidentId, row.riderId),
          )
          nextRiderEligibleKmById.set(
            row.riderId,
            episode?.actualRejoinKm ?? Number.POSITIVE_INFINITY,
          )
        })
      })
    }
    nextGlobalEligibleSecond = raceSecond + PHASE10_GLOBAL_COOLDOWN_SECONDS
  }

  const autonomousChase = phase10BuildAutonomousIncidentChase({
    input,
    riderReadiness,
    baseReplayTimeline,
    baseFinishResolution,
    incidents,
  })
  const autonomousIncidents = incidents.map(
    (incident)                                 => ({
      ...incident,
      riderConsequences: incident.riderConsequences.map(
        (row)                                           => {
          if (!row.movedToLaterGroup || row.statusImpact === 'dnf') return row
          const episode = autonomousChase.episodeByKey.get(
            phase10EpisodeKey(incident.incidentId, row.riderId),
          )
          if (!episode) return row
          const actualRejoinKm = episode.actualRejoinKm
          const finalGapToTargetSeconds = deterministicRound(
            Math.max(0, episode.finalGapToTargetSeconds),
            6,
          )
          return {
            ...row,
            timePenaltySeconds:
              actualRejoinKm !== null
                ? 0
                : Math.max(0, Math.round(finalGapToTargetSeconds)),
            temporarySeparation: actualRejoinKm !== null,
            expectedRejoinKm: actualRejoinKm,
            actualRejoinKm,
            chaseEnergyCostPoints: deterministicRound(
              episode.chaseEnergyCostPoints,
              6,
            ),
            recoveryTargetDisplayCode:
              episode.samples[0]?.targetDisplayCode ?? row.recoveryTargetDisplayCode,
            finalGapToTargetSeconds,
          }
        },
      ),
    }),
  )
  incidents.splice(0, incidents.length, ...autonomousIncidents)

  const consequenceByRiderId = new Map 
           
     
                        
                         
                  
                                
                                      
                                                 
                              
     
   ()
  incidents.forEach((incident) => {
    incident.riderConsequences.forEach((row) => {
      const existing = consequenceByRiderId.get(row.riderId) ?? {
        energyLoss: 0,
        timePenalty: 0,
        dnf: false,
        movedToLaterGroup: false,
        finishPerformancePenalty: 0,
        protectedOfficialTimeSeconds: null,
        sprintProtected: false,
      }
      consequenceByRiderId.set(row.riderId, {
        energyLoss: deterministicRound(
          existing.energyLoss + row.energyLossPoints + row.chaseEnergyCostPoints,
          6,
        ),
        timePenalty: existing.timePenalty + row.timePenaltySeconds,
        dnf: existing.dnf || row.statusImpact === 'dnf',
        movedToLaterGroup: existing.movedToLaterGroup || row.movedToLaterGroup,
        finishPerformancePenalty: deterministicRound(
          existing.finishPerformancePenalty +
            row.healthOutcome.currentStagePerformancePenaltyPoints,
          6,
        ),
        protectedOfficialTimeSeconds:
          row.sprintZoneProtection.applied &&
          row.sprintZoneProtection.protectedOfficialTimeSeconds !== null
            ? row.sprintZoneProtection.protectedOfficialTimeSeconds
            : existing.protectedOfficialTimeSeconds,
        sprintProtected:
          existing.sprintProtected || row.sprintZoneProtection.applied,
      })
    })
  })

  autonomousChase.summary.teamRescueHelpers.forEach((row) => {
    const existing = consequenceByRiderId.get(row.helperRiderId) ?? {
      energyLoss: 0,
      timePenalty: 0,
      dnf: false,
      movedToLaterGroup: false,
      finishPerformancePenalty: 0,
      protectedOfficialTimeSeconds: null,
      sprintProtected: false,
    }
    consequenceByRiderId.set(row.helperRiderId, {
      ...existing,
      energyLoss: deterministicRound(existing.energyLoss + row.chaseEnergyCostPoints, 6),
      timePenalty:
        row.actualRejoinKm !== null
          ? existing.timePenalty
          : existing.timePenalty + Math.max(0, Math.round(row.finalGapToTargetSeconds)),
      movedToLaterGroup:
        existing.movedToLaterGroup || row.finalGapToTargetSeconds > PHASE5_GROUP_MERGE_TOLERANCE_SECONDS,
    })
  })

  const physicalFinishTimeByRiderId = new Map                ()
  const adjustedFinishScoreByRiderId = new Map                ()
  const preliminary = baseFinishResolution.classification.map(
    (row)                             => {
      const consequence = consequenceByRiderId.get(row.riderId)
      if (row.status === 'dns') return row
      if (consequence?.dnf) {
        return {
          ...row,
          rank: null,
          status: 'dnf',
          physicalGroupCode: null,
          physicalGroupOrder: null,
          officialTimeSeconds: null,
          gapSeconds: null,
          sameTimeAsPrevious: false,
          finishScore: null,
          components: null,
        }
      }
      if (row.status !== 'finished' || row.officialTimeSeconds === null) return row
      const physicalFinishTimeSeconds = deterministicRound(
        row.officialTimeSeconds + (consequence?.timePenalty ?? 0),
        6,
      )
      physicalFinishTimeByRiderId.set(row.riderId, physicalFinishTimeSeconds)
      adjustedFinishScoreByRiderId.set(
        row.riderId,
        deterministicRound(
          (row.finishScore ?? 0) -
            (consequence?.finishPerformancePenalty ?? 0),
          6,
        ),
      )
      return {
        ...row,
        // Sprint-zone protection changes official time only. Physical stage
        // place remains driven by the real finish time below.
        officialTimeSeconds: deterministicRound(
          consequence?.protectedOfficialTimeSeconds ?? physicalFinishTimeSeconds,
          6,
        ),
      }
    },
  )
  const winnerTimeBeforeOtl = preliminary
    .filter((row) => row.status === 'finished' && row.officialTimeSeconds !== null)
    .reduce               (
      (minimum, row) =>
        minimum === null
          ? row.officialTimeSeconds
          : Math.min(minimum, row.officialTimeSeconds ?? minimum),
      null,
    )
  const timeLimitPercentage = phase10TimeLimitPercentage(input.stage)
  const cutoffTimeSeconds =
    winnerTimeBeforeOtl === null
      ? null
      : deterministicRound(
          winnerTimeBeforeOtl * (1 + timeLimitPercentage / 100),
          6,
        )
  const withOtl = preliminary.map((row)                             => {
    if (
      row.status === 'finished' &&
      row.officialTimeSeconds !== null &&
      cutoffTimeSeconds !== null &&
      row.officialTimeSeconds > cutoffTimeSeconds + 0.000001
    ) {
      return {
        ...row,
        rank: null,
        status: 'otl',
        physicalGroupCode: null,
        physicalGroupOrder: null,
        sameTimeAsPrevious: false,
      }
    }
    return row
  })
  const finishedSorted = withOtl
    .filter((row) => row.status === 'finished' && row.officialTimeSeconds !== null)
    .slice()
    .sort(
      (left, right) =>
        (physicalFinishTimeByRiderId.get(left.riderId) ?? Number.POSITIVE_INFINITY) -
          (physicalFinishTimeByRiderId.get(right.riderId) ?? Number.POSITIVE_INFINITY) ||
        (adjustedFinishScoreByRiderId.get(right.riderId) ?? Number.NEGATIVE_INFINITY) -
          (adjustedFinishScoreByRiderId.get(left.riderId) ?? Number.NEGATIVE_INFINITY) ||
        (left.rank ?? Number.MAX_SAFE_INTEGER) -
          (right.rank ?? Number.MAX_SAFE_INTEGER) ||
        left.riderId.localeCompare(right.riderId),
    )
  const winnerTime = finishedSorted[0]?.officialTimeSeconds ?? null
  const physicalWinnerTime =
    finishedSorted.length > 0
      ? physicalFinishTimeByRiderId.get(finishedSorted[0].riderId) ?? null
      : null
  const physicalGapByRiderId = new Map                ()
  if (physicalWinnerTime !== null) {
    finishedSorted.forEach((row) => {
      const physicalTime = physicalFinishTimeByRiderId.get(row.riderId)
      if (physicalTime !== undefined) {
        physicalGapByRiderId.set(
          row.riderId,
          deterministicRound(Math.max(0, physicalTime - physicalWinnerTime), 6),
        )
      }
    })
  }
  const finishedRanked = finishedSorted.map(
    (row, index)                             => ({
      ...row,
      rank: index + 1,
      gapSeconds:
        winnerTime === null || row.officialTimeSeconds === null
          ? null
          : deterministicRound(row.officialTimeSeconds - winnerTime, 6),
      sameTimeAsPrevious:
        index > 0 &&
        row.officialTimeSeconds === finishedSorted[index - 1]?.officialTimeSeconds,
    }),
  )
  const rankedById = new Map(finishedRanked.map((row) => [row.riderId, row]         ))
  let classification = withOtl
    .map((row) => rankedById.get(row.riderId) ?? row)
    .sort(
      (left, right) =>
        (left.rank ?? Number.MAX_SAFE_INTEGER) -
          (right.rank ?? Number.MAX_SAFE_INTEGER) ||
        left.status.localeCompare(right.status) ||
        left.riderId.localeCompare(right.riderId),
    )

  const finalRoad =
    input.stage.stageFormat === 'road_race'
      ? phase10BuildFinalRoadGroups(
          baseReplayTimeline,
          classification,
          physicalGapByRiderId,
        )
      : {
          groups: []                                        ,
          gaps: []                                      ,
          groupOrderByRiderId: new Map                (),
          groupCodeByRiderId: new Map                                  (),
        }
  if (input.stage.stageFormat === 'road_race') {
    classification = classification.map((row) => {
      if (row.status !== 'finished') return row
      return {
        ...row,
        physicalGroupCode: finalRoad.groupCodeByRiderId.get(row.riderId) ?? null,
        physicalGroupOrder: finalRoad.groupOrderByRiderId.get(row.riderId) ?? null,
      }
    })
  }
  const winner = classification.find((row) => row.status === 'finished' && row.rank === 1)
  const teamTimeTrialFormat =
    input.stage.stageFormat === 'team_time_trial' ||
    input.stage.stageFormat === 'pair_time_trial'
  const finishResolution                            = {
    ...baseFinishResolution,
    winnerRiderId: teamTimeTrialFormat
      ? baseFinishResolution.winnerRiderId
      : winner?.riderId ?? null,
    winnerTeamId: teamTimeTrialFormat
      ? baseFinishResolution.winnerTeamId
      : winner?.teamId ?? null,
    classification,
  }

  const dnfIncidentByRiderId = new Map                                        ()
  incidents.forEach((incident) => {
    incident.riderConsequences.forEach((row) => {
      if (row.statusImpact === 'dnf') dnfIncidentByRiderId.set(row.riderId, incident)
    })
  })
  const phase10SourceReplayTimeline = phase10BuildExactEventReplayTimeline(
    input,
    baseReplayTimeline,
    incidents,
    autonomousChase,
  )
  const firstCheckpointIndexByIncidentId = new Map                ()
  const firstRejoinCheckpointIndexByIncidentId = new Map                ()
  const firstCheckpointIndexByAutonomousMergeId = new Map                ()
  const firstCheckpointIndexByTeamRescueId = new Map                ()
  incidents.forEach((incident) => {
    const index = phase10SourceReplayTimeline.checkpoints.findIndex(
      (checkpoint) =>
        checkpoint.raceProgress.kmFromStart >= incident.kmFromStart - 0.000001,
    )
    firstCheckpointIndexByIncidentId.set(
      incident.incidentId,
      index >= 0
        ? index
        : Math.max(0, phase10SourceReplayTimeline.checkpoints.length - 1),
    )
    const rejoinKm = incident.riderConsequences
      .filter((row) => row.temporarySeparation && row.expectedRejoinKm !== null)
      .reduce               (
        (maximum, row) =>
          maximum === null
            ? row.expectedRejoinKm
            : Math.max(maximum, row.expectedRejoinKm ?? maximum),
        null,
      )
    if (rejoinKm !== null) {
      const rejoinIndex = phase10SourceReplayTimeline.checkpoints.findIndex(
        (checkpoint) =>
          !checkpoint.finalResultsVisible &&
          checkpoint.raceProgress.kmFromStart >= rejoinKm - 0.000001,
      )
      if (rejoinIndex >= 0) {
        firstRejoinCheckpointIndexByIncidentId.set(incident.incidentId, rejoinIndex)
      }
    }
  })
  autonomousChase.mergeEvents.forEach((event) => {
    const index = phase10SourceReplayTimeline.checkpoints.findIndex(
      (checkpoint) =>
        checkpoint.raceProgress.kmFromStart >= event.kmFromStart - 0.000001,
    )
    if (index >= 0) firstCheckpointIndexByAutonomousMergeId.set(event.eventId, index)
  })
  autonomousChase.teamRescueEvents.forEach((event) => {
    const index = phase10SourceReplayTimeline.checkpoints.findIndex(
      (checkpoint) =>
        checkpoint.raceProgress.kmFromStart >= event.pickupKm - 0.000001,
    )
    if (index >= 0) firstCheckpointIndexByTeamRescueId.set(event.eventId, index)
  })

  const phase10AuthoritativeWinner = classification.find(
    (row) => row.status === 'finished' && row.rank === 1,
  )
  const phase10WinnerTimeSeconds =
    phase10AuthoritativeWinner?.officialTimeSeconds ?? null
  const phase10LastFinisherTimeSeconds = classification
    .filter(
      (row) => row.status === 'finished' && row.officialTimeSeconds !== null,
    )
    .reduce               (
      (maximum, row) =>
        maximum === null
          ? row.officialTimeSeconds
          : Math.max(maximum, row.officialTimeSeconds ?? maximum),
      null,
    )

  const replayCheckpoints = phase10SourceReplayTimeline.checkpoints.map(
    (checkpoint, checkpointIndex)                            => {
      const occurred = incidents.filter(
        (incident) =>
          checkpoint.raceProgress.kmFromStart >= incident.kmFromStart - 0.000001,
      )
      const energyLossByRiderId = new Map                ()
      occurred.forEach((incident) => {
        incident.riderConsequences.forEach((row) => {
          energyLossByRiderId.set(
            row.riderId,
            (energyLossByRiderId.get(row.riderId) ?? 0) + row.energyLossPoints,
          )
        })
      })
      let groups = checkpoint.groups.map((group) => ({
        ...group,
        riderIds: [...group.riderIds],
      }))
      let gaps = checkpoint.gaps.map((gap) => ({ ...gap }))
      const riderStates = checkpoint.riderStates.map((state)                            => {
        const official = classification.find((row) => row.riderId === state.riderId)
        const dnfIncident = dnfIncidentByRiderId.get(state.riderId)
        const dnfReached = Boolean(
          dnfIncident &&
            checkpoint.raceProgress.kmFromStart >= dnfIncident.kmFromStart - 0.000001,
        )
        const status                             = checkpoint.finalResultsVisible
          ? official?.status ?? state.status
          : dnfReached
            ? 'dnf'
            : state.status
        const adjustedEnergy = deterministicRound(
          Math.max(
            0,
            state.energy -
              (energyLossByRiderId.get(state.riderId) ?? 0) -
              phase10AutonomousChaseEnergyAtKm(
                autonomousChase,
                state.riderId,
                checkpoint.raceProgress.kmFromStart,
              ),
          ),
          6,
        )
        const startEnergy = readinessByRiderId.get(state.riderId)?.fatigueBalance.startEnergy ?? 100
        return {
          ...state,
          status,
          energy: adjustedEnergy,
          ...buildUniversalReplayEnergyDisplay(adjustedEnergy, startEnergy),
          finishRank: checkpoint.finalResultsVisible ? official?.rank ?? null : null,
          officialTimeSeconds: checkpoint.finalResultsVisible
            ? official?.officialTimeSeconds ?? null
            : null,
          gapSeconds: checkpoint.finalResultsVisible
            ? official?.gapSeconds ?? null
            : state.gapSeconds,
        }
      })

      if (input.stage.stageFormat === 'road_race' && !checkpoint.finalResultsVisible) {
        const checkpointKm = checkpoint.raceProgress.kmFromStart
        const autonomousSamples = autonomousChase.episodes
          .map((episode) => ({
            episode,
            sample: phase10AutonomousEpisodeSampleAtKm(
              autonomousChase,
              episode.episodeKey,
              checkpointKm,
            ),
          }))
          .filter(
            (row           
                                                    
                                                         
            ) => Boolean(row.sample),
          )
        const autonomousRiderIds = new Set(
          autonomousSamples.map((row) => row.episode.riderId),
        )
        const reachedDnfRiderIds = new Set(
          occurred.flatMap((incident) =>
            incident.riderConsequences
              .filter((row) => row.statusImpact === 'dnf')
              .map((row) => row.riderId),
          ),
        )
        const detachedRiderIds = new Set([
          ...autonomousRiderIds,
          ...reachedDnfRiderIds,
        ])
        groups = groups
          .map((group) => ({
            ...group,
            riderIds: group.riderIds.filter((id) => !detachedRiderIds.has(id)),
          }))
          .filter((group) => group.riderIds.length > 0)
        gaps = gaps.filter((gap) =>
          groups.some((group) => group.displayCode === gap.displayCode),
        )

        reachedDnfRiderIds.forEach((riderId) => {
          const state = riderStates.find((row) => row.riderId === riderId)
          if (!state) return
          ;(state                                                  ).groupCode = null
          ;(state                                  ).displayCode = null
          ;(state                                 ).gapSeconds = null
        })

        const autonomousGroupByDisplayCode = new Map 
                 
           
                                        
                                              
                                               
                                          
           
         ()
        autonomousSamples.forEach(({ episode, sample }) => {
          const existing = autonomousGroupByDisplayCode.get(sample.displayCode)
          if (existing) {
            existing.riderIds.add(episode.riderId)
            return
          }
          autonomousGroupByDisplayCode.set(sample.displayCode, {
            displayCode: sample.displayCode,
            targetDisplayCode: sample.targetDisplayCode,
            gapToTargetSeconds: sample.gapToTargetSeconds,
            riderIds: new Set(sample.groupRiderIds),
          })
        })

        autonomousGroupByDisplayCode.forEach((autonomousGroup) => {
          const targetGap =
            checkpoint.gaps.find(
              (gap) => gap.displayCode === autonomousGroup.targetDisplayCode,
            )?.gapSeconds ??
            checkpoint.gaps.find((gap) => gap.displayCode === 'P')?.gapSeconds ??
            0
          const incidentGap = deterministicRound(
            Math.max(0, targetGap + autonomousGroup.gapToTargetSeconds),
            6,
          )
          const pelotonGap =
            checkpoint.gaps.find((gap) => gap.displayCode === 'P')?.gapSeconds ?? 0
          const riderIds = [...autonomousGroup.riderIds].sort()
          groups.push({
            groupCode: 'dropped_group',
            displayCode: autonomousGroup.displayCode,
            physicalPosition:
              incidentGap + PHASE5_GROUP_MERGE_TOLERANCE_SECONDS < pelotonGap
                ? 'ahead_of_peloton'
                : 'behind_peloton',
            colorKey: 'dropped_gray',
            riderIds,
          })
          gaps.push({
            groupCode: 'dropped_group',
            displayCode: autonomousGroup.displayCode,
            gapSeconds: incidentGap,
            officialTimeSeconds: null,
          })
          riderIds.forEach((riderId) => {
            const state = riderStates.find((row) => row.riderId === riderId)
            if (!state) return
            ;(state     
                                                        
             ).groupCode = 'dropped_group'
            ;(state                                  ).displayCode =
              autonomousGroup.displayCode
            ;(state                                 ).gapSeconds = incidentGap
          })
        })

        // Two separate behind-peloton groups cannot occupy the exact same
        // longitudinal gap. High-risk autonomous chase episodes can reach the
        // finish with stale per-episode display identities even after they have
        // already converged physically; publishing those rows separately makes
        // one real chase group appear to split into duplicate C groups. Merge
        // only exact same-gap behind-peloton groups here. Near groups remain
        // separate and all non-C/front identities are left untouched.
        const consolidatedGroups                                 = []
        const consolidatedGaps                               = []
        groups.forEach((group) => {
          const gap = gaps.find(
            (candidate) => candidate.displayCode === group.displayCode,
          )
          if (!gap || group.physicalPosition !== 'behind_peloton') {
            consolidatedGroups.push(group)
            if (gap) consolidatedGaps.push(gap)
            return
          }

          const existingIndex = consolidatedGroups.findIndex(
            (candidate, index) =>
              candidate.physicalPosition === 'behind_peloton' &&
              Math.abs(
                (consolidatedGaps[index]?.gapSeconds ?? Number.NaN) -
                  gap.gapSeconds,
              ) <= 0.000001,
          )
          if (existingIndex < 0) {
            consolidatedGroups.push(group)
            consolidatedGaps.push(gap)
            return
          }

          const existing = consolidatedGroups[existingIndex]
          consolidatedGroups[existingIndex] = {
            ...existing,
            physicalLineageId:
              (existing.physicalLineageId ?? null) ===
              (group.physicalLineageId ?? null)
                ? existing.physicalLineageId ?? null
                : null,
            riderIds: Array.from(
              new Set([...existing.riderIds, ...group.riderIds]),
            ).sort(),
          }
        })
        groups = consolidatedGroups
        gaps = consolidatedGaps


        // Keep autonomous incident groups physically authoritative. Do not
        // perform a replay-only proximity merge with a pre-existing road group:
        // that could make riders appear joined at one checkpoint and separated
        // again later even though no physical merge/split occurred in the chase
        // simulation. Autonomous-to-autonomous joins are handled inside
        // phase10BuildAutonomousIncidentChase and therefore persist.

        const paired = groups.map((group) => ({
          group,
          gap: gaps.find((row) => row.displayCode === group.displayCode),
        }))
        paired.sort(
          (left, right) =>
            (left.gap?.gapSeconds ?? 0) - (right.gap?.gapSeconds ?? 0) ||
            left.group.displayCode.localeCompare(right.group.displayCode),
        )
        groups = paired.map((row) => row.group)
        gaps = paired
          .map((row) => row.gap)
          .filter((row)                                 => Boolean(row))
      }

      const isRoadFinishKmCheckpoint =
        input.stage.stageFormat === 'road_race' &&
        Math.abs(
          checkpoint.raceProgress.kmFromStart - input.stage.distanceKm,
        ) <= 0.000001

      // Every checkpoint at the exact road-race finish kilometre must share
      // the authoritative final physical road state. A competition-point
      // checkpoint at the finish remains result-hidden: only its groups and
      // physical gaps are synchronized here; ranks and official times remain
      // unavailable until the authoritative final checkpoint.
      const commitsFinalRoadPhysicalState =
        shouldCommitPhase10FinalRoadStateV16(checkpoint)
      if (
        isRoadFinishKmCheckpoint &&
        commitsFinalRoadPhysicalState
      ) {
        groups = finalRoad.groups.map((group) => ({
          ...group,
          riderIds: [...group.riderIds],
        }))
        gaps = finalRoad.gaps.map((gap) => ({
          ...gap,
          officialTimeSeconds: null,
        }))
        riderStates.forEach((state) => {
          const group = groups.find((row) =>
            row.riderIds.includes(state.riderId),
          )
          const gap = group
            ? gaps.find((row) => row.displayCode === group.displayCode)
            : null

          ;(state     
                                                      
           ).groupCode = group?.groupCode ?? null
          ;(state                                  ).displayCode =
            group?.displayCode ?? null
          ;(state                                 ).gapSeconds =
            group && gap
              ? gap.gapSeconds
              : classification.find((row) => row.riderId === state.riderId)
                  ?.gapSeconds ?? null
          ;(state                                          ).officialTimeSeconds =
            null
          ;(state                                 ).finishRank = null
        })
      }

      if (checkpoint.finalResultsVisible) {
        if (input.stage.stageFormat === 'road_race') {
          groups = finalRoad.groups.map((group) => ({ ...group, riderIds: [...group.riderIds] }))
          gaps = finalRoad.gaps.map((gap) => ({ ...gap }))
          riderStates.forEach((state) => {
            const group = groups.find((row) => row.riderIds.includes(state.riderId))
            const gap = group
              ? gaps.find((row) => row.displayCode === group.displayCode)
              : null
            ;(state                                                  ).groupCode = group?.groupCode ?? null
            ;(state                                  ).displayCode = group?.displayCode ?? null
            ;(state                                 ).gapSeconds =
              group && gap
                ? gap.gapSeconds
                : classification.find((row) => row.riderId === state.riderId)?.gapSeconds ?? null
            if (group && gap) {
              ;(state                                          ).officialTimeSeconds =
                classification.find((row) => row.riderId === state.riderId)?.officialTimeSeconds ?? null
            }
          })
        } else {
          const nonFinished = new Set(
            classification
              .filter((row) => row.status !== 'finished')
              .map((row) => row.riderId),
          )
          groups = groups
            .map((group) => ({
              ...group,
              riderIds: group.riderIds.filter((id) => !nonFinished.has(id)),
            }))
            .filter((group) => group.riderIds.length > 0)
          gaps = gaps.filter((gap) =>
            groups.some((group) => group.displayCode === gap.displayCode),
          )
          riderStates.forEach((state) => {
            const official = classification.find(
              (row) => row.riderId === state.riderId,
            )
            if (!official || official.status === 'finished') return
            ;(state     
                                                        
             ).groupCode = null
            ;(state                                  ).displayCode = null
            ;(state                                 ).gapSeconds =
              official.gapSeconds ?? null
            ;(state     
                                                
             ).officialTimeSeconds = official.officialTimeSeconds ?? null
          })
          if (
            input.stage.stageFormat === 'individual_time_trial' ||
            input.stage.stageFormat === 'prologue'
          ) {
            gaps = gaps.map((gap) => {
              const group = groups.find((row) => row.displayCode === gap.displayCode)
              const riderId = group?.riderIds[0]
              const official = riderId
                ? classification.find((row) => row.riderId === riderId)
                : undefined
              return official?.status === 'finished'
                ? {
                    ...gap,
                    gapSeconds: official.gapSeconds ?? gap.gapSeconds,
                    officialTimeSeconds:
                      official.officialTimeSeconds ?? gap.officialTimeSeconds,
                  }
                : gap
            })
          }
        }
      }

      const replayIncidents                            = occurred.map((incident) => ({
        incidentId: incident.incidentId,
        incidentType: incident.incidentType,
        phase: incident.phase,
        kmFromStart: incident.kmFromStart,
        riderIds: incident.riderIds,
        teamIds: incident.teamIds,
        title: incident.title,
        description: incident.description,
      }))
      const incidentCommentary = incidents
        .filter(
          (incident) => firstCheckpointIndexByIncidentId.get(incident.incidentId) === checkpointIndex,
        )
        .map((incident)                                 => ({
          commentaryId: `commentary:${incident.incidentId}`,
          eventType: 'incident',
          title: incident.title,
          description: incident.description,
          riderIds: incident.riderIds,
          teamIds: incident.teamIds,
        }))
      const incidentRejoinCommentary = incidents
        .filter(
          (incident) =>
            firstRejoinCheckpointIndexByIncidentId.get(incident.incidentId) ===
            checkpointIndex,
        )
        .map((incident)                                 => {
          const labels = incident.riderIds.map(riderTeamLabel)
          const sourceLabel =
            incident.sourceDisplayCode === 'P' || incident.sourceDisplayCode === null
              ? 'the peloton'
              : `group ${incident.sourceDisplayCode}`
          return {
            commentaryId: `commentary:${incident.incidentId}:rejoin`,
            eventType: 'group_merge',
            title: labels.length === 1 ? 'Rider chases back' : 'Riders chase back',
            description: `${labels.join(', ')} ${labels.length === 1 ? 'rejoins' : 'rejoin'} ${sourceLabel} after recovering from the ${incident.timeLossSeconds}-second incident delay.`,
            riderIds: incident.riderIds,
            teamIds: incident.teamIds,
          }
        })
      const autonomousMergeCommentary = autonomousChase.mergeEvents
        .filter(
          (event) =>
            firstCheckpointIndexByAutonomousMergeId.get(event.eventId) ===
            checkpointIndex,
        )
        .map((event)                                 => ({
          commentaryId: `commentary:${event.eventId}`,
          eventType: 'group_merge',
          title: 'Incident chase groups join forces',
          description: `${event.riderIds.map(riderTeamLabel).join(', ')} form one chase group behind ${event.targetDisplayCode === 'P' ? 'the peloton' : `group ${event.targetDisplayCode}`}.`,
          riderIds: event.riderIds,
          teamIds: event.teamIds,
        }))
      if (input.stage.stageFormat === 'road_race') {
        const normalizedBehindPeloton = phase10NormalizeBehindPelotonDisplay(
          groups,
          gaps,
        )
        groups = normalizedBehindPeloton.groups.map((group) => ({
          ...group,
          riderIds: [...group.riderIds],
        }))
        gaps = normalizedBehindPeloton.gaps.map((gap) => ({ ...gap }))
        const displayCodeByRiderId = new Map                ()
        groups.forEach((group) =>
          group.riderIds.forEach((riderId) =>
            displayCodeByRiderId.set(riderId, group.displayCode),
          ),
        )
        riderStates.forEach((state) => {
          const displayCode = displayCodeByRiderId.get(state.riderId)
          if (displayCode) {
            ;(state                                  ).displayCode = displayCode
          }
        })
      }

      const activeCommands = checkpoint.activeCommands.filter((command) => {
        const incident = dnfIncidentByRiderId.get(command.riderId)
        return !incident || checkpoint.raceProgress.kmFromStart < incident.kmFromStart - 0.000001
      })
      const teamRescueCommentary                                   =
        autonomousChase.teamRescueEvents
          .filter(
            (event) =>
              firstCheckpointIndexByTeamRescueId.get(event.eventId) ===
              checkpointIndex,
          )
          .map((event, index) => {
            const teamName = teamById.get(event.teamId)?.snapshot.teamName?.trim() ?? event.teamId
            const helperNames = event.helperRiderIds.map((id) => riderDisplayName(id))
            const protectedName = riderDisplayName(event.protectedRiderId)
            return {
              commentaryId: `${checkpoint.checkpointId}:team-rescue:${index + 1}`,
              eventType: 'group_split',
              title: 'Team drops back for its leader',
              description: `${teamName} sends ${helperNames.join(', ')} back for ${protectedName}. They collect the leader and begin a high-effort chase.`,
              riderIds: [event.protectedRiderId, ...event.helperRiderIds].sort(),
              teamIds: [event.teamId],
            }
          })
      const correctedBaseCommentary = checkpoint.commentary
        .map((entry)                                 => {
          if (entry.eventType === 'finish') {
            const teamTimeTrialFormat =
              input.stage.stageFormat === 'team_time_trial' ||
              input.stage.stageFormat === 'pair_time_trial'
            if (teamTimeTrialFormat) {
              const winnerRiderId = finishResolution.winnerRiderId
              const winnerTeamId = finishResolution.winnerTeamId
              if (!winnerRiderId || !winnerTeamId) {
                return {
                  ...entry,
                  riderIds: [],
                  teamIds: [],
                  description: 'The stage finishes without a classified winner.',
                }
              }
              const teamName =
                teamById.get(winnerTeamId)?.snapshot.teamName?.trim() ??
                winnerTeamId
              return {
                ...entry,
                riderIds: [winnerRiderId],
                teamIds: [winnerTeamId],
                description: `${teamName} wins the ${input.stage.stageFormat === 'pair_time_trial' ? 'pair time trial' : 'team time trial'}.`,
              }
            }
            const winnerRow = classification.find(
              (row) => row.status === 'finished' && row.rank === 1,
            )
            if (!winnerRow) {
              return {
                ...entry,
                riderIds: [],
                teamIds: [],
                description: 'The stage finishes without a classified winner.',
              }
            }
            return {
              ...entry,
              riderIds: [winnerRow.riderId],
              teamIds: [winnerRow.teamId],
              description: `${riderDisplayName(winnerRow.riderId)} wins the stage.`,
            }
          }
          if (entry.eventType !== 'attack') return entry
          const unavailableRiderIds = entry.riderIds.filter((riderId) => {
            const incident = dnfIncidentByRiderId.get(riderId)
            return Boolean(
              incident &&
                checkpoint.raceProgress.kmFromStart >=
                  incident.kmFromStart - 0.000001,
            )
          })
          if (unavailableRiderIds.length === 0) return entry
          return {
            ...entry,
            eventType: 'race_status',
            title: 'Saved attack is no longer possible',
            description:
              'The planned attack does not occur because the rider is no longer racing after an earlier incident.',
          }
        })
        .map((entry) => {
        if (
          entry.title !== 'The race remains split' &&
          entry.title !== 'The field remains together'
        ) {
          return entry
        }

        const orderedGroups = groups
          .map((group) => ({
            group,
            gap:
              gaps.find((row) => row.displayCode === group.displayCode)
                ?.gapSeconds ?? 0,
          }))
          .sort(
            (left, right) =>
              left.gap - right.gap ||
              left.group.displayCode.localeCompare(right.group.displayCode),
          )
        if (orderedGroups.length <= 1) {
          const main = orderedGroups[0]?.group
          return {
            ...entry,
            title: 'The field remains together',
            description: `${main?.riderIds.length ?? 0} riders remain in the main group.`,
          }
        }

        const first = orderedGroups[0]
        const second = orderedGroups[1]
        const gapSeconds = Math.max(0, Math.round(second.gap - first.gap))
        const gapLabel =
          gapSeconds < 60
            ? `${gapSeconds} second${gapSeconds === 1 ? '' : 's'}`
            : `${Math.floor(gapSeconds / 60)}:${String(gapSeconds % 60).padStart(2, '0')}`
        return {
          ...entry,
          title: 'The race remains split',
          description: `${first.group.displayCode} leads ${second.group.displayCode} by ${gapLabel} with ${orderedGroups.length} groups on the road.`,
        }
      })
      const authoritativeRaceSecond =
        input.stage.stageFormat === 'road_race'
          ? correctedBaseCommentary.some((entry) => entry.eventType === 'finish')
            ? phase10WinnerTimeSeconds
            : checkpoint.finalResultsVisible
              ? phase10LastFinisherTimeSeconds
              : checkpoint.raceProgress.authoritativeRaceSecond ?? null
          : checkpoint.raceProgress.authoritativeRaceSecond ?? null

      return {
        ...checkpoint,
        raceProgress: {
          ...checkpoint.raceProgress,
          authoritativeRaceSecond,
        },
        groups,
        gaps,
        riderStates,
        teamStates: phase10ReplayTeamStates(input, riderStates),
        activeCommands,
        incidents: replayIncidents,
        commentary: [
          ...correctedBaseCommentary.map(entry => entry.eventType === "bridge_progress" && entry.physicalLineageId && entry.riderIds.length > 0 && !groups.some(g => g.physicalLineageId === entry.physicalLineageId && entry.riderIds.some(id => g.riderIds.includes(id))) ? {...entry,eventType:"race_status"         ,title:"Race positions updated",description:"The riders continue in their current groups.",riderIds:[],teamIds:[],physicalLineageId:null,physicalSourceDisplayCode:null,physicalLaunchKm:null,physicalMergeTargetDisplayCode:null} : entry),
          ...incidentCommentary,
          ...incidentRejoinCommentary,
          ...autonomousMergeCommentary,
          ...teamRescueCommentary,
        ],
      }
    },
  )
  // Phase 10 may adjudicate genuine incident-induced finish groups after the
  // base replay has already published winner-finish. Make that physical finish
  // transition explicit before final-results instead of silently changing the
  // road state when ranks and times become visible.
  const physicallyEqual = (
    left                                      ,
    right                                      ,
  )          => JSON.stringify(left.map(g => ({
    displayCode:g.displayCode,physicalLineageId:g.physicalLineageId ?? null,
    physicalPosition:g.physicalPosition,riderIds:[...g.riderIds].sort(),
  })).sort((a,b)=>a.displayCode.localeCompare(b.displayCode))) ===
    JSON.stringify(right.map(g => ({
      displayCode:g.displayCode,physicalLineageId:g.physicalLineageId ?? null,
      physicalPosition:g.physicalPosition,riderIds:[...g.riderIds].sort(),
    })).sort((a,b)=>a.displayCode.localeCompare(b.displayCode)))
  const synchronizedFinishCheckpoints                              = []
  for (const checkpoint of replayCheckpoints) {
    const previous = synchronizedFinishCheckpoints.at(-1)
    if (
      input.stage.stageFormat === 'road_race' &&
      checkpoint.finalResultsVisible && previous &&
      Math.abs(previous.raceProgress.kmFromStart - input.stage.distanceKm) <= 0.000001 &&
      !physicallyEqual(previous.groups, checkpoint.groups)
    ) {
      const priorCodes = new Map(previous.groups.flatMap(g=>g.riderIds.map(id=>[id,g.displayCode]         )))
      const finalCodes = new Map(checkpoint.groups.flatMap(g=>g.riderIds.map(id=>[id,g.displayCode]         )))
      const changedRiderIds = input.riders.map(r=>r.riderId)
        .filter(id=>priorCodes.get(id)!==finalCodes.get(id)).sort()
      synchronizedFinishCheckpoints.push({
        ...previous,
        checkpointId:`${input.stage.stageId}|replay|phase10-finish-group-transition`,
        groups:checkpoint.groups,
        gaps:checkpoint.gaps.map(g=>({...g,officialTimeSeconds:null})),
        riderStates:previous.riderStates.map(state=>{
          const group=checkpoint.groups.find(g=>g.riderIds.includes(state.riderId))
          const gap=checkpoint.gaps.find(g=>g.displayCode===group?.displayCode)
          return {...state,groupCode:group?.groupCode??null,
            displayCode:group?.displayCode??null,
            gapSeconds:gap?.gapSeconds??null,
            officialTimeSeconds:null,finishRank:null}
        }),
        commentary:[{
          commentaryId:`${input.stage.stageId}:phase10-finish-physical-transition`,
          eventType:'group_split',title:'Final gaps open on the line',
          description:'The incident-adjusted physical finish groups are confirmed on the line.',
          riderIds:changedRiderIds,
          teamIds:Array.from(new Set(changedRiderIds.map(id=>riderById.get(id)?.teamId)
            .filter((id)             =>Boolean(id)))).sort(),
        }],
      })
    }
    synchronizedFinishCheckpoints.push(checkpoint)
  }
  const replayTimeline                          = {
    ...phase10SourceReplayTimeline,
    checkpoints: synchronizedFinishCheckpoints.map((checkpoint, checkpointIndex) => ({
      ...checkpoint,
      checkpointIndex,
      checkpointKind: checkpoint.checkpointId.endsWith('|replay|phase10-finish-group-transition')
        ? 'event'          : checkpoint.checkpointKind,
    })),
    eventCheckpointCount: synchronizedFinishCheckpoints.filter(checkpoint =>
      checkpoint.checkpointKind === 'event' ||
      checkpoint.checkpointId.endsWith('|replay|phase10-finish-group-transition'),
    ).length,
  }

  const statusByRiderId = Object.fromEntries(
    classification.map((row) => [row.riderId, row.status]),
  )                                                           
  const statusGroups                                =
    UNIVERSAL_PHASE10_OFFICIAL_STATUSES.map((status) => ({
      status,
      riderIds: classification
        .filter((row) => row.status === status)
        .map((row) => row.riderId)
        .sort(),
    }))
  const allStatusRiderIds = statusGroups.flatMap((row) => row.riderIds).sort()
  const acceptedRiderIds = input.riders.map((row) => row.riderId).sort()
  const everyIncidentRiderRemainsTracked = incidents.every((incident) =>
    incident.riderIds.every(
      (riderId) =>
        acceptedRiderIds.includes(riderId) &&
        classification.some((row) => row.riderId === riderId) &&
        replayTimeline.checkpoints.every((checkpoint) =>
          checkpoint.riderStates.some((row) => row.riderId === riderId),
        ),
    ),
  )
  const summary                                  = {
    active: true,
    modelEnabled: true,
    preRaceAvailability,
    incidents,
    incidentCount: incidents.length,
    individualCrashCount: incidents.filter((row) => row.incidentKind === 'individual_crash').length,
    groupCrashCount: incidents.filter((row) => row.incidentKind === 'group_crash').length,
    technicalIncidentCount: incidents.filter((row) => row.incidentKind === 'technical_incident').length,
    maximumIncidentsPerStage: maximumIncidentsForStage,
    maximumIncidentsPerPhase,
    incidentCountByPhase: { ...incidentCountByPhase },
    globalCooldownSeconds: PHASE10_GLOBAL_COOLDOWN_SECONDS,
    riderCooldownSeconds: PHASE10_RIDER_COOLDOWN_SECONDS,
    autonomousChase: autonomousChase.summary,
    sprintZone: {
      configuredKm: phase10EffectiveSprintZoneKm(input.stage),
      eligibleStage:
        input.stage.stageFormat === 'road_race' &&
        input.stage.finishType === 'flat_finish' &&
        !input.stage.summitFinish,
      protectedRiderCount: new Set(
        incidents.flatMap((incident) =>
          incident.riderConsequences
            .filter((row) => row.sprintZoneProtection.applied)
            .map((row) => row.riderId),
        ),
      ).size,
      protectedIncidentCount: incidents.filter((incident) =>
        incident.riderConsequences.some((row) => row.sprintZoneProtection.applied),
      ).length,
      source: 'universal_phase10_sprint_zone_time_protection_v1',
    },
    healthHandoff: {
      injuryOutcomeCount: incidents.reduce(
        (sum, incident) =>
          sum +
          incident.riderConsequences.filter(
            (row) => row.healthOutcome.injuryOccurred,
          ).length,
        0,
      ),
      continuingInjuredCount: incidents.reduce(
        (sum, incident) =>
          sum +
          incident.riderConsequences.filter(
            (row) =>
              row.healthOutcome.currentStageContinuation === 'continues_injured',
          ).length,
        0,
      ),
      dnfInjuryCount: incidents.reduce(
        (sum, incident) =>
          sum +
          incident.riderConsequences.filter(
            (row) => row.healthOutcome.currentStageContinuation === 'dnf',
          ).length,
        0,
      ),
      persistentCaseCandidateCount: incidents.reduce(
        (sum, incident) =>
          sum +
          incident.riderConsequences.filter(
            (row) =>
              row.healthOutcome.persistentAction ===
              'create_health_case_after_finalization',
          ).length,
        0,
      ),
      persistentWritesPerformed: false,
      source: 'universal_phase10_crash_health_handoff_v1',
    },
    finalClassification: classification,
    finalRoadGroups: finalRoad.groups,
    finalRoadGaps: finalRoad.gaps,
    statusGroups,
    statusByRiderId,
    allAcceptedRidersHaveExactlyOneStatus:
      classification.length === input.riders.length &&
      new Set(classification.map((row) => row.riderId)).size === input.riders.length,
    allAcceptedRidersPresentInStatusGroups:
      allStatusRiderIds.length === acceptedRiderIds.length &&
      allStatusRiderIds.every((id, index) => id === acceptedRiderIds[index]),
    everyIncidentRiderRemainsTracked,
    timeLimit: {
      percentage: timeLimitPercentage,
      enforced: true,
      winnerTimeSeconds: winnerTime,
      cutoffTimeSeconds:
        winnerTime === null
          ? null
          : deterministicRound(winnerTime * (1 + timeLimitPercentage / 100), 6),
      source: 'universal_phase10_time_limit_v1',
    },
    persistentHealthWritesPerformed: false,
    directDatabaseWritesPerformed: false,
    deterministic: true,
    modelVersion: 'universal_phase_10_incidents_v4',
  }
  return { summary, finishResolution, replayTimeline }
}

export function calculateUniversalFatigueIncidentRiskMultiplier(
  fatigue        ,
)         {
  const clampedFatigue = clamp(fatigue, 0, 100)
  const excessFatigue = Math.max(0, clampedFatigue - 20)

  return deterministicRound(
    clamp(1 + excessFatigue * 0.015625, 1, 2.25),
    6,
  )
}