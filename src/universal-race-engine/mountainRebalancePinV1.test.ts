import { describe, expect, it } from 'vitest'
import { requireMountainRebalancePinV1, assertMountainRebalanceRecoveryV1 } from './mountainRebalancePinV1'
const a = 'a'.repeat(40)
const b = 'b'.repeat(40)
const pin = { lane: 'mountain_rebalance_v1', stageId: 'stage-1', sourceCommit: a }
describe('mountain rebalance recovery pin', () => {
  it('accepts and freezes a supported persisted pin', () => {
    const result = requireMountainRebalancePinV1(pin, 'stage-1', [a])
    expect(result).toEqual(pin)
    expect(Object.isFrozen(result)).toBe(true)
  })
  it.each([null, {}, {...pin, lane:'baseline_universal'}, {...pin, stageId:'other'}, {...pin, sourceCommit:'main'}, {...pin, sourceCommit:b}])('rejects invalid pin %j', (value) => {
    expect(() => requireMountainRebalancePinV1(value, 'stage-1', [a])).toThrow()
  })
  it('accepts matching checkpoint', () => {
    expect(assertMountainRebalanceRecoveryV1(pin, pin, 'stage-1', [a])).toEqual(pin)
  })
  it('rejects mismatched supported checkpoint source', () => {
    expect(() => assertMountainRebalanceRecoveryV1(pin, {...pin, sourceCommit:b}, 'stage-1', [a,b])).toThrow()
  })
  it('rejects missing checkpoint', () => {
    expect(() => assertMountainRebalanceRecoveryV1(pin, null, 'stage-1', [a])).toThrow()
  })
})
