// Club-scoped request fan-out. A generation prevents an obsolete response
// from restoring a snapshot after a mutation or a change of identity.
export type ShortlistAccess = {
  is_premium: boolean
  free_additions_per_day: number
  premium_unlimited_additions?: boolean
  additions_used_today: number
  free_additions_left_today: number
  next_addition_coin_cost: number
  coin_balance: number
  active_shortlist_count: number
  active_shortlist_limit: number
}
export type ShortlistSnapshot = ShortlistAccess & { rider_ids: string[] }
export type ShortlistState = { data: ShortlistSnapshot | null; loading: boolean; error: string | null }
type Entry = {
  state: ShortlistState
  listeners: Set<(state: ShortlistState) => void>
  generation: number
  running: boolean
  scheduled: boolean
  fetchedAt: number
}
const pending = (): ShortlistState => ({ data: null, loading: true, error: null })

export function createShortlistSnapshotStore(
  fetchSnapshot: (clubId: string) => Promise<ShortlistSnapshot>,
  ttlMs = 30_000,
) {
  const entries = new Map<string, Entry>()
  function publish(entry: Entry, state: ShortlistState) {
    entry.state = state
    for (const listener of entry.listeners) listener(state)
  }
  function schedule(clubId: string, entry: Entry) {
    if (entry.running || entry.scheduled || !entry.listeners.size) return
    entry.scheduled = true
    queueMicrotask(async () => {
      entry.scheduled = false
      if (entry.running) return
      if (!entry.listeners.size) {
        if (entries.get(clubId) === entry) entries.delete(clubId)
        return
      }
      entry.running = true
      const generation = entry.generation
      publish(entry, pending())
      try {
        const data = await fetchSnapshot(clubId)
        if (generation === entry.generation) {
          entry.fetchedAt = Date.now()
          publish(entry, { data, loading: false, error: null })
        }
      } catch (error) {
        if (generation === entry.generation) {
          entry.fetchedAt = 0
          publish(entry, { data: null, loading: false, error: error instanceof Error ? error.message : String(error) })
        }
      } finally {
        entry.running = false
        if (generation !== entry.generation) schedule(clubId, entry)
        if (!entry.listeners.size && entries.get(clubId) === entry) entries.delete(clubId)
      }
    })
  }
  function subscribe(clubId: string, listener: (state: ShortlistState) => void) {
    let entry = entries.get(clubId)
    if (!entry) {
      entry = { state: pending(), listeners: new Set(), generation: 0, running: false, scheduled: false, fetchedAt: 0 }
      entries.set(clubId, entry)
    }
    const current = entry
    current.listeners.add(listener)
    if (!current.fetchedAt || Date.now() - current.fetchedAt >= ttlMs) {
      if (!current.running && !current.scheduled) publish(current, pending())
      schedule(clubId, current)
    }
    listener(current.state)
    return () => {
      current.listeners.delete(listener)
      if (!current.listeners.size && !current.running && !current.scheduled && entries.get(clubId) === current) entries.delete(clubId)
    }
  }
  function invalidateAll() {
    for (const [clubId, entry] of entries) {
      entry.generation++
      entry.fetchedAt = 0
      publish(entry, pending())
      schedule(clubId, entry)
    }
  }
  return { subscribe, invalidateAll }
}
