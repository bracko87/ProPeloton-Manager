// Pure reward arithmetic in quarter-Coins. No browser code may grant real Coins.
export const WEEKLY_CAP_QUARTERS = 60
export function rewardQuarters(voteNumber) {
  if (!Number.isSafeInteger(voteNumber) || voteNumber < 1) throw new RangeError('Invalid vote number')
  return voteNumber <= 5 ? 4 : voteNumber <= 15 ? 2 : voteNumber <= 35 ? 1 : 0
}
export function calculateVoteReward(verifiedVotes, carryQuarters) {
  if (!Number.isSafeInteger(verifiedVotes) || verifiedVotes < 0 || verifiedVotes >= Number.MAX_SAFE_INTEGER) throw new RangeError('Invalid vote count')
  if (!Number.isInteger(carryQuarters) || carryQuarters < 0 || carryQuarters > 3) throw new RangeError('Invalid carry')
  const quarters = rewardQuarters(verifiedVotes + 1)
  const total = carryQuarters + quarters
  return { quarters, coins: Math.floor(total / 4), carryQuarters: total % 4, verifiedVotes: verifiedVotes + 1 }
}
export function utcWeekStart(date) {
  const d = new Date(date)
  if (!Number.isFinite(d.getTime())) throw new RangeError('Invalid date')
  d.setUTCHours(0,0,0,0)
  d.setUTCDate(d.getUTCDate() - (d.getUTCDay()+6)%7)
  return d.toISOString()
}
