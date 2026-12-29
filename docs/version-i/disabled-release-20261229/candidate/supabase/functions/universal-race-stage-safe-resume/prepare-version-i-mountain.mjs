// Reconstruct only the physical profile. Canonical scoring points are immutable.
const EPS = 1e-6
const gain = points => points.reduce((n, p, i) =>
  n + (i ? Math.max(0, p.elevationM - points[i - 1].elevationM) : 0), 0)

function number(value) {
  if (typeof value === 'string' && value.trim()) return Number(value)
  return typeof value === 'number' ? value : NaN
}

export function prepareVersionIMountainInput(input, climbs) {
  const stage = input.stage
  if (stage.stageFormat !== 'road_race' || stage.terrainType !== 'mountain') return { input, audit: null }
  const skip = (reason, extra = {}) => ({ input, audit: { changes: [], warnings: [reason], ...extra } })
  if (!Array.isArray(climbs) || !climbs.length) return skip('registered_climbs_missing')
  const { profilePoints: points, distanceKm, elevationGainM } = stage
  if (!Number.isFinite(distanceKm) || distanceKm <= 0 || !Number.isFinite(elevationGainM) || elevationGainM <= 0 ||
      !Array.isArray(points) || points.length < 2 || points[0]?.km !== 0 || points.at(-1)?.km !== distanceKm ||
      points.some((p,i) => !Number.isFinite(p?.km) || !Number.isFinite(p?.elevationM) ||
        (i && p.km <= points[i-1].km))) return skip('incomplete_mountain_profile')

  const segments = climbs.map(c => {
    const end = number(c?.km), length = number(c?.length_km), gradient = number(c?.avg_gradient)
    return { end, length, gradient, start: end - length }
  }).sort((a,b) => a.start - b.start)
  if (segments.some((c,i) => ![c.start,c.end,c.length,c.gradient].every(Number.isFinite) ||
      c.start < -EPS || c.end > distanceKm || c.length <= 0 || c.gradient <= 0 ||
      (i && c.start < segments[i-1].end - EPS))) return skip('invalid_or_overlapping_registered_climb')

  function elevation(km) {
    let lo = 0, hi = points.length - 1
    while (lo < hi) {
      const mid = (lo + hi) >> 1
      if (points[mid].km < km) lo = mid + 1
      else hi = mid
    }
    const a = points[lo - 1], b = points[lo]
    if (!a || b.km === km) return b.elevationM
    return a.elevationM + (b.elevationM - a.elevationM) * (km - a.km) / (b.km - a.km)
  }
  const changes = segments.map(c => ({ ...c, start: Math.max(0,c.start),
    actualGain: elevation(c.end) - elevation(c.start), targetGain: c.length * c.gradient * 10,
  })).filter(c => c.targetGain - c.actualGain > c.length * 10)
  const knots = [...new Set([...points.map(p => p.km), ...changes.flatMap(c => [c.start,c.end])])].sort((a,b) => a-b)
  const profilePoints = knots.map(km => ({ km, elevationM: elevation(km) + changes.reduce((sum,c) =>
    sum + (c.targetGain - c.actualGain) * Math.max(0,Math.min(1,(km - c.start)/c.length)), 0) }))
  const sampledGain = gain(profilePoints)
  // A rejected reconstruction must not change the finish or selectivity either.
  if (!Number.isFinite(sampledGain) || sampledGain > elevationGainM + EPS)
    return skip('reconstruction_rejected_ascent_budget', {
      rejectedChanges: changes, sampledGain: gain(points), proposedGain: sampledGain,
    })
  const summit = segments.some(c => distanceKm - c.end <= 0.25 && c.length >= 6 && c.gradient >= 5)
  const next = { ...stage, profilePoints, summitFinish: summit, summitFinishSelectivityV1: summit }
  if (summit) next.finishType = 'summit_finish'
  else if (stage.summitFinish || stage.finishType === 'summit_finish')
    next.finishType = profilePoints.at(-1).elevationM < profilePoints.at(-2).elevationM ? 'flat_finish' : 'uphill_finish'
  const warnings = stage.summitFinish === summit ? [] : ['summit_metadata_disagreement']
  return { input: { ...input, stage: next }, audit: { changes, warnings, sampledGain, proposedGain: null } }
}
