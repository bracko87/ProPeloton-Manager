import React from 'react'

export const RACE_TERRAIN_TYPES = ['flat', 'hilly', 'mountain', 'timeTrial', 'cobbled'] as const
export type RaceTerrain = typeof RACE_TERRAIN_TYPES[number]
export function getRaceTerrains(stages: { terrain_type?: string | null }[]): RaceTerrain[] {
  return Array.from(new Set(stages.flatMap(stage => {
    const raw = stage.terrain_type?.trim().toLowerCase()
    if (raw === 'individual_time_trial' || raw === 'team_time_trial' || raw === 'time_trial' || raw === 'prologue') return ['timeTrial' as const]
    return RACE_TERRAIN_TYPES.includes(raw as RaceTerrain) ? [raw as RaceTerrain] : []
  })))
}

const TERRAIN_ICON_PATHS: Record<RaceTerrain | 'mixed', string> = {
  flat: '1,17 8,16 16,17 24,16 31,16',
  hilly: '1,18 8,9 15,17 23,8 31,16',
  mountain: '1,18 10,3 17,17 25,1 31,13',
  timeTrial: '1,17 10,15 20,16 31,14',
  cobbled: '1,17 6,12 11,17 16,12 21,17 26,12 31,17',
  mixed: '1,18 8,17 14,6 20,17 26,3 31,15',
}
export function RaceTerrainBadge({ terrains, t }: { terrains: RaceTerrain[]; t: (key: string) => string }) {
  if (!terrains.length) return null
  const type = terrains.length > 1 ? 'mixed' : terrains[0]
  const label = t('terrain.' + type)
  return (
    <span className="inline-flex items-center gap-1.5 rounded-full bg-slate-100 px-2 py-1 text-xs text-slate-700" title={terrains.map(item => t('terrain.' + item)).join(' · ')}>
      {type === 'timeTrial' ? (
        <svg aria-hidden="true" viewBox="0 0 24 24" className="h-4 w-4 shrink-0 text-emerald-700" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
          <circle cx="12" cy="14" r="8" />
          <path d="M9 2h6M12 2v4M18 7l2-2M12 10v4l3 2" />
        </svg>
      ) : (
      <svg aria-hidden="true" viewBox="0 0 32 20" className="h-4 w-7 shrink-0 text-emerald-700">
        <polyline points={TERRAIN_ICON_PATHS[type]} fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" />
      </svg>
      )}
      {label}
    </span>
  )
}

