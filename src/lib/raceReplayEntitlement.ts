// Replay authorization is decided by the server, not cached club membership.
export type ReplayEntitlement = 'allowed' | 'denied' | 'unknown'

export function resolveReplayEntitlement(
  raceId: string | null | undefined,
  stageAccessRequired: boolean | undefined,
  coinAccess: { race_id: string; has_replay_access: boolean } | null,
): ReplayEntitlement {
  if (!raceId) return 'unknown'
  if (stageAccessRequired === false) return 'allowed'
  if (stageAccessRequired === true) return 'denied'
  if (coinAccess?.race_id !== raceId) return 'unknown'
  return coinAccess.has_replay_access ? 'allowed' : 'denied'
}

export function canOfferReplayPurchase(
  raceId: string | null | undefined,
  replayAvailable: boolean,
  entitlement: ReplayEntitlement,
  coinAccess: { race_id: string; has_replay_access: boolean; coin_cost: number } | null,
): boolean {
  return Boolean(raceId && replayAvailable && entitlement === 'denied' &&
    coinAccess?.race_id === raceId && !coinAccess.has_replay_access &&
    Number.isFinite(coinAccess.coin_cost) && coinAccess.coin_cost > 0)
}
