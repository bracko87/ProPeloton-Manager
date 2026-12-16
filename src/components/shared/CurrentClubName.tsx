import React, { useSyncExternalStore } from 'react'
import { supabase } from '../../lib/supabase'

type NameOverride = { club_id: string; base_name: string; display_name: string }
type Names = {
  byId: ReadonlyMap<string, string>
  byBaseName: ReadonlyMap<string, string>
}

let snapshot: Names = { byId: new Map(), byBaseName: new Map() }
const listeners = new Set<() => void>()
let pending: Promise<void> | null = null
let timer: ReturnType<typeof setInterval> | null = null

// A single request serves every name on the page. Failed refreshes retain the
// last successful snapshot and are retried on focus and on the next interval.
export function refreshCurrentClubNames(): Promise<void> {
  if (pending) return pending
  pending = (async () => {
    const { data, error } = await supabase.rpc('get_current_club_name_overrides_v1')
    if (error || !Array.isArray(data)) return
    const byId = new Map<string, string>()
    const byBaseName = new Map<string, string>()
    for (const row of data as NameOverride[]) {
      if (!row.club_id || !row.display_name) continue
      byId.set(row.club_id, row.display_name)
      if (row.base_name) byBaseName.set(row.base_name.trim().toLowerCase(), row.display_name)
    }
    snapshot = { byId, byBaseName }
    listeners.forEach(listener => listener())
  })().catch(() => {
    // Keep the previous names if the network is unavailable.
  }).finally(() => { pending = null })
  return pending
}

function subscribe(listener: () => void): () => void {
  listeners.add(listener)
  if (listeners.size === 1 && typeof window !== 'undefined') {
    void refreshCurrentClubNames()
    window.addEventListener('focus', refreshCurrentClubNames)
    timer = setInterval(() => {
      if (document.visibilityState === 'visible') void refreshCurrentClubNames()
    }, 60000)
  }
  return () => {
    listeners.delete(listener)
    if (!listeners.size && typeof window !== 'undefined') {
      window.removeEventListener('focus', refreshCurrentClubNames)
      if (timer) clearInterval(timer)
      timer = null
    }
  }
}

export function useCurrentClubNames() {
  const names = useSyncExternalStore(subscribe, () => snapshot, () => snapshot)
  return (clubId?: string | null, fallbackName?: string | null): string | null =>
    (clubId ? names.byId.get(clubId) : undefined) ??
    (fallbackName ? names.byBaseName.get(fallbackName.trim().toLowerCase()) : undefined) ??
    fallbackName ?? null
}

export function CurrentClubName({ clubId, fallbackName, children }: {
  clubId?: string | null
  fallbackName?: string | null
  children?: React.ReactNode
}) {
  const resolveName = useCurrentClubNames()
  return <>{resolveName(clubId, fallbackName) ?? children ?? 'Team'}</>
}

// Wait for any earlier request before refreshing after a signed contract.
export async function invalidateCurrentClubNames(): Promise<void> {
  if (pending) await pending
  await refreshCurrentClubNames()
}

export function CurrentClubNamesSync() {
  useCurrentClubNames()
  return null
}


// Resolve club names embedded in system notification messages.
export function CurrentClubText({ children }: { children: string }) {
  const names = useSyncExternalStore(subscribe, () => snapshot, () => snapshot)
  const aliases = [...names.byBaseName.keys()].filter(name => name.length >= 4)
  if (!aliases.length) return <>{children}</>
  const current = new Set([...names.byId.values()].map(name => name.toLowerCase()))
  const alternatives = [...new Set([...aliases, ...current])]
    .sort((a, b) => b.length - a.length)
    .map(name => name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'))
  const pattern = new RegExp('(^|[^\\p{L}\\p{N}_])(' + alternatives.join('|') + ')(?=$|[^\\p{L}\\p{N}_])', 'giu')
  return <>{children.replace(pattern, (match, prefix: string, name: string) => {
    const key = name.toLowerCase()
    return prefix + (current.has(key) ? name : names.byBaseName.get(key) ?? name)
  })}</>
}
