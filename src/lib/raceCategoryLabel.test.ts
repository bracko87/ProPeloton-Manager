import { describe, expect, it } from 'vitest'
import {
  getRaceCategoryDisplayLabel,
  isAmaRaceCategory,
  isRaceEligibleForClubTier,
} from './raceCategoryLabel'

describe('AMA race category', () => {
  it('uses one shared display label for one-day and stage AMA classes', () => {
    expect(getRaceCategoryDisplayLabel('1.AMA')).toBe('AMA – Amateur')
    expect(getRaceCategoryDisplayLabel('2.AMA')).toBe('AMA – Amateur')
    expect(getRaceCategoryDisplayLabel('2.2')).toBe('2.2')
  })

  it('identifies only the AMA class codes', () => {
    expect(isAmaRaceCategory('1.AMA')).toBe(true)
    expect(isAmaRaceCategory('2.ama')).toBe(true)
    expect(isAmaRaceCategory('1.2')).toBe(false)
  })

  it('allows only amateur-tier clubs into AMA while preserving ordinary race eligibility', () => {
    expect(isRaceEligibleForClubTier('1.AMA', 'amateur')).toBe(true)
    expect(isRaceEligibleForClubTier('2.AMA', 'continental')).toBe(false)
    expect(isRaceEligibleForClubTier('2.AMA', 'proteam')).toBe(false)
    expect(isRaceEligibleForClubTier('2.AMA', 'worldteam')).toBe(false)
    expect(isRaceEligibleForClubTier('2.2', 'continental')).toBe(true)
    expect(isRaceEligibleForClubTier('1.2', 'worldteam')).toBe(true)
  })
})
