export function isAmaRaceCategory(category: string | null | undefined): boolean {
  const normalized = String(category ?? '').trim().toUpperCase()
  return normalized === '1.AMA' || normalized === '2.AMA'
}

export function isRaceEligibleForClubTier(
  category: string | null | undefined,
  clubTier: string | null | undefined,
): boolean {
  return !isAmaRaceCategory(category) || String(clubTier ?? '').trim().toLowerCase() === 'amateur'
}

export function getRaceCategoryDisplayLabel(category: string | null | undefined): string {
  const value = String(category ?? '').trim()
  if (!value) return ''
  return isAmaRaceCategory(value) ? 'AMA – Amateur' : value
}
