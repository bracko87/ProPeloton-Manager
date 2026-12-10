import type { CSSProperties } from 'react'

export const equipmentTerrainRoles = [
  'all_round', 'endurance_cobble', 'climbing', 'aero_flat', 'time_trial', 'general',
] as const

export type EquipmentTerrainRole = typeof equipmentTerrainRoles[number]

export const equipmentTerrainLabelKeys: Record<EquipmentTerrainRole, string> = {
  all_round: 'terrain.allRound',
  endurance_cobble: 'terrain.enduranceCobble',
  climbing: 'terrain.climbing',
  aero_flat: 'terrain.aeroFlat',
  time_trial: 'terrain.timeTrial',
  general: 'terrain.general',
}

const palette: Record<EquipmentTerrainRole, CSSProperties> = {
  aero_flat: { backgroundColor: '#dbeafe', color: '#1e3a8a' },
  climbing: { backgroundColor: '#fee2e2', color: '#991b1b' },
  endurance_cobble: { backgroundColor: '#fef3c7', color: '#92400e' },
  time_trial: { backgroundColor: '#ede9fe', color: '#5b21b6' },
  all_round: { backgroundColor: '#dcfce7', color: '#166534' },
  general: { backgroundColor: '#f3f4f6', color: '#374151' },
}

export type TerrainSource = {
  terrain_role?: unknown
  metadata?: Record<string, unknown> | null
}

export function normalizeEquipmentTerrainRole(value: unknown): EquipmentTerrainRole | null {
  if (typeof value !== 'string') return null
  const role = value.trim().toLowerCase().replace(/[\s/_-]+/g, '_').replace(/^_+|_+$/g, '')
  return equipmentTerrainRoles.includes(role as EquipmentTerrainRole)
    ? role as EquipmentTerrainRole
    : null
}

// Catalog classification is authoritative; bonuses are not a classification.
export function readEquipmentTerrainRole(item: TerrainSource | null | undefined): EquipmentTerrainRole | null {
  return normalizeEquipmentTerrainRole(item?.terrain_role)
    ?? normalizeEquipmentTerrainRole(item?.metadata?.terrain_role)
    ?? normalizeEquipmentTerrainRole(item?.metadata?.market_role)
}

export function getEquipmentTerrainRole(item: TerrainSource | null | undefined): EquipmentTerrainRole {
  return readEquipmentTerrainRole(item) ?? 'general'
}

export function getEquipmentTerrainStyle(item: TerrainSource | null | undefined): CSSProperties | undefined {
  return item ? palette[getEquipmentTerrainRole(item)] : undefined
}
