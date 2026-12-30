import React, { useEffect, useRef, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { supabase } from '../../../lib/supabase'
import { createShortlistSnapshotStore, type ShortlistSnapshot, type ShortlistState } from './shortlistSnapshotStore'

const shortlistStore = createShortlistSnapshotStore(async clubId => {
  const { data, error } = await supabase.rpc('transfer_get_shortlist_snapshot_v3', { p_club_id: clubId })
  if (error) throw new Error(error.message)
  const snapshot = normalizeOne<ShortlistSnapshot>(data)
  if (!snapshot || !Array.isArray(snapshot.rider_ids)) throw new Error('Invalid shortlist snapshot')
  return snapshot
})
let refreshListenersInstalled = false
function ensureRefreshListeners() {
  if (refreshListenersInstalled) return
  refreshListenersInstalled = true
  const refresh = () => shortlistStore.invalidateAll()
  window.addEventListener('premium-status-changed', refresh)
  window.addEventListener('coin-balance-changed', refresh)
  window.addEventListener('transfer-shortlist-changed', refresh)
  window.addEventListener('focus', refresh)
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') refresh()
  })
  let currentUser: string | null | undefined
  supabase.auth.onAuthStateChange((_event, session) => {
    const nextUser = session?.user.id ?? null
    if (currentUser !== nextUser) {
      currentUser = nextUser
      // Do not call Supabase from inside the auth callback.
      refresh()
    }
  })
}

function normalizeOne<T>(data: unknown): T | null {
  const row = Array.isArray(data) ? data[0] : data
  return row && typeof row === 'object' ? (row as T) : null
}

export default function RiderShortlistButton({
  clubId,
  riderId,
  riderName,
  sourceType,
  sourceId,
  compact = true,
  onChanged,
}: {
  clubId: string
  riderId: string
  riderName: string
  sourceType:
    | 'transfer_list'
    | 'free_agent'
    | 'external_profile'
    | 'scouting'
  sourceId?: string | null
  compact?: boolean
  onChanged?: (shortlisted: boolean) => void
}): JSX.Element {
  const { t } = useTranslation('transfers')

  const [snapshot, setSnapshot] = useState<{ clubId: string; state: ShortlistState } | null>(null)
  const [actionLoading, setActionLoading] = useState(false)
  const actionLock = useRef(false)
  const [actionError, setActionError] = useState<string | null>(null)
  const state = snapshot?.clubId === clubId ? snapshot.state : null
  const status = state?.data ? { ...state.data, is_shortlisted: state.data.rider_ids.includes(riderId) } : null
  const loading = !state || state.loading
  const error = actionError || state?.error

  useEffect(() => {
    ensureRefreshListeners()
    setActionError(null)
    return shortlistStore.subscribe(clubId, next => setSnapshot({ clubId, state: next }))
  }, [clubId])

  async function toggleShortlist(): Promise<void> {
    if (actionLock.current || actionLoading || loading || !status) return
    actionLock.current = true

    setActionLoading(true)
    setActionError(null)

    try {
      if (status.is_shortlisted) {
        const { error: rpcError } = await supabase.rpc(
          'transfer_remove_rider_from_shortlist_v2',
          {
            p_club_id: clubId,
            p_rider_id: riderId,
          },
        )

        if (rpcError) throw rpcError

        onChanged?.(false)
      } else {
        const { data, error: rpcError } = await supabase.rpc(
          'transfer_add_rider_to_shortlist_v2',
          {
            p_club_id: clubId,
            p_rider_id: riderId,
            p_rider_name: riderName,
            p_source_type: sourceType,
            p_source_id: sourceId ?? null,
          },
        )

        if (rpcError) throw rpcError

        const result = normalizeOne<{
          coin_charged?: number
          is_shortlisted?: boolean
        }>(data)

        if (Number(result?.coin_charged ?? 0) > 0) {
          window.dispatchEvent(new CustomEvent('coin-balance-changed'))
        }

        onChanged?.(true)
      }

      window.dispatchEvent(new CustomEvent('transfer-shortlist-changed'))
    } catch (caught) {
      setActionError(
        caught instanceof Error
          ? caught.message
          : t('shortlist.updateFailed'),
      )
    } finally {
      actionLock.current = false
      setActionLoading(false)
    }
  }

  const nextCost = status?.is_premium
    ? 0
    : Number(status?.free_additions_left_today ?? 0) > 0
      ? 0
      : Number(status?.next_addition_coin_cost ?? 1)

  const label = status?.is_shortlisted
    ? t('shortlist.shortlistedLabel')
    : nextCost > 0
      ? t('shortlist.shortlistCoin', { coins: nextCost })
      : t('shortlist.shortlistLabel')

  return (
    <div className={compact ? 'relative inline-flex' : 'relative flex'}>
      <button
        type="button"
        onClick={event => {
          event.stopPropagation()
          void toggleShortlist()
        }}
        disabled={loading || actionLoading || !status}
        title={
          status?.is_shortlisted
            ? t('shortlist.remove')
            : status?.is_premium
              ? t('shortlist.premiumDescription', {
                  defaultValue: 'Premium includes unlimited shortlist additions without coin charges.',
                })
              : nextCost > 0
                ? t('shortlist.coinCostHelp', { coins: nextCost })
                : t('shortlist.freeHelp', {
                    count: status?.free_additions_left_today ?? 0,
                  })
        }
        className={[
          compact
            ? 'rounded-md px-3 py-2 text-xs'
            : 'w-full rounded-lg px-4 py-2.5 text-sm',
          'border font-semibold transition disabled:cursor-not-allowed disabled:opacity-50',
          status?.is_shortlisted
            ? 'border-yellow-300 bg-yellow-50 text-yellow-900 hover:bg-yellow-100'
            : 'border-slate-300 bg-white text-slate-700 hover:bg-slate-50',
        ].join(' ')}
      >
        {actionLoading ? t('common.updating') : label}
      </button>

      {error ? (
        <span className="absolute right-0 top-full z-20 mt-1 w-64 rounded-lg border border-rose-200 bg-white px-3 py-2 text-xs text-rose-700 shadow-lg">
          {error}
        </span>
      ) : null}
    </div>
  )
}
