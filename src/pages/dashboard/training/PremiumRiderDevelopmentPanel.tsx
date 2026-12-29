import React, { useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router'
import { useTranslation } from 'react-i18next'
import {
  Bar,
  BarChart,
  CartesianGrid,
  Legend,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts'
import appI18n from '../../../i18n'
import { supabase } from '../../../lib/supabase'

type RiderDevelopment = {
  rider_id: string
  display_name: string
  country_code: string | null
  role: string | null
  overall: number | null
  potential: number | null
  fatigue: number | null
  morale: number | null
  availability_status: string | null
  latest_net_change: number | null
  latest_overall_delta: number | null
  development_8w: number
  overall_delta_8w: number
  weeks_recorded: number
  /** Real progress stored in the bank, not yet converted into attributes. */
  closest_skill?: { attribute_code: string; progress_points: number; skill_value: number }
  skill_progress?: Array<{ attribute_code: string; progress_points: number; skill_value: number }>
  pending_progress?: number
  ready_attribute_points?: number
  ui_state?: string | null
  ui_label?: string | null
}

type WeeklyReport = { full_name: string; rider_id: string; rider_age: number | null; period_start: string | null; period_end: string | null; net_change: number | null }

type WorkspacePayload = {
  rider_development?: RiderDevelopment[]
}

function humanize(value: string | null | undefined): string {
  if (!value) return '—'
  const key = `premiumCenter:values.${value}`
  if (appI18n.exists(key)) return appI18n.t(key)
  return value.replaceAll('_', ' ').replace(/\b\w/g, letter => letter.toUpperCase())
}

function formatNumber(value: number | null | undefined, digits = 1): string {
  const safe = Number(value ?? 0)
  return new Intl.NumberFormat(appI18n.resolvedLanguage || appI18n.language || undefined, {
    maximumFractionDigits: digits,
  }).format(Number.isFinite(safe) ? safe : 0)
}

function formatDelta(value: number | null | undefined): string {
  const safe = Number(value ?? 0)
  const formatted = formatNumber(safe)
  return safe > 0 ? `+${formatted}` : formatted
}

function average(values: number[]): number {
  if (values.length === 0) return 0
  return values.reduce((sum, value) => sum + value, 0) / values.length
}

function getFlagUrl(code: string | null): string | null {
  const normalized = code?.trim().toLowerCase()
  return normalized && /^[a-z]{2}$/.test(normalized)
    ? `https://flagcdn.com/w40/${normalized}.png`
    : null
}

function StatCard({
  label,
  value,
  helper,
}: {
  label: string
  value: React.ReactNode
  helper?: string
}): JSX.Element {
  return (
    <div className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm">
      <div className="min-h-8 text-[11px] leading-4 font-medium uppercase tracking-[0.12em] text-slate-500">
        {label}
      </div>
      <div className="mt-2 text-2xl font-semibold text-slate-950">{value}</div>
      {helper ? <div className="mt-1 text-xs text-slate-500 line-clamp-2">{helper}</div> : null}
    </div>
  )
}

export default function PremiumRiderDevelopmentPanel({
  clubId,
}: {
  clubId: string
}): JSX.Element {
  const { t } = useTranslation(['premiumCenter', 'riderProfile'])
  const [rows, setRows] = useState<RiderDevelopment[]>([])
  const [weekly, setWeekly] = useState<WeeklyReport[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [expanded, setExpanded] = useState<string[] | null>(null)
  useEffect(() => { setExpanded(null) }, [clubId])
  const [search, setSearch] = useState('')
  const [roleFilter, setRoleFilter] = useState('all')
  const [statusFilter, setStatusFilter] = useState('all')
  const [potentialRiderIds, setPotentialRiderIds] = useState<string[]>([])
  const [showPotentialRiderEditor, setShowPotentialRiderEditor] = useState(false)

  useEffect(() => {
    let active = true

    async function load(): Promise<void> {
      setLoading(true)
      setError(null)
      setWeekly([])

      const { data, error: loadError } = await supabase.rpc('premium_get_command_center_v1', {
        p_club_id: clubId,
      })

      if (!active) return

      if (loadError) {
        setError(loadError.message)
        setRows([])
      } else {
        const payload = (data ?? {}) as WorkspacePayload
        // The legacy summary table is empty in production. Request genuine recorded
        // weekly skill differences using the premium-gated snapshots RPC instead.
        const sourceRows = Array.isArray(payload.rider_development) ? payload.rider_development : []
        const [
          { data: history, error: historyError },
          { data: pending, error: pendingError },
          { data: bank, error: bankError },
          { data: weeklyReport, error: weeklyError },
        ] = await Promise.all([
          supabase.rpc('premium_get_rider_skill_history_v1', { p_club_id: clubId }),
          supabase.rpc('premium_get_rider_pending_progress_v1', { p_club_id: clubId }),
          supabase.rpc('premium_get_rider_attribute_progress_v1', { p_club_id: clubId }),
          supabase.rpc('premium_get_rider_v29_weekly_report_v1', { p_club_id: clubId }),
        ])
        if (!active) return
        if (!weeklyError) setWeekly((weeklyReport ?? []) as WeeklyReport[])
        else console.warn('Weekly development report unavailable:', weeklyError.message)
        if (historyError) {
          setError(historyError.message)
          setRows(sourceRows)
        } else {
          const byRider = new Map(
            ((history ?? []) as Array<{
              rider_id: string
              development_8w: number
              weeks_recorded: number
            }>).map(row => [row.rider_id, row]),
          )
          const pendingByRider = new Map(
            ((pending ?? []) as Array<{
              rider_id: string
              pending_progress: number
              ready_attribute_points: number
            }>).map(row => [row.rider_id, row]),
          )
          if (pendingError) {
            console.warn('Earned rider progress bank is unavailable:', pendingError.message)
          }
          const allProgress = new Map<string, Array<{ attribute_code: string; progress_points: number; skill_value: number }>>()
          const closest = new Map<string, { attribute_code: string; progress_points: number; skill_value: number }>()
          if (!bankError) for (const entry of (bank ?? []) as Array<{ rider_id: string; attribute_code: string; progress_points: number; skill_value: number }>) {
            const entries = allProgress.get(entry.rider_id) ?? []
            entries.push(entry)
            allProgress.set(entry.rider_id, entries)
            const previous = closest.get(entry.rider_id)
            if (Number(entry.skill_value) < 100 && (!previous || Number(entry.progress_points) > Number(previous.progress_points))) closest.set(entry.rider_id, entry)
          }
          setRows(sourceRows.map(row => {
            const recorded = byRider.get(row.rider_id)
            const pendingValues = pendingByRider.get(row.rider_id)
            return {
              ...row,
              pending_progress: pendingError || pendingValues?.pending_progress == null ? undefined : Number(pendingValues.pending_progress),
              ready_attribute_points: pendingError ? undefined : Number(pendingValues?.ready_attribute_points ?? 0),
              closest_skill: closest.get(row.rider_id),
              skill_progress: allProgress.get(row.rider_id),
              development_8w: Number(recorded?.development_8w ?? 0),
              weeks_recorded: Number(recorded?.weeks_recorded ?? 0),
              // The source snapshots contain skill values, not historical
              // overall rating: do not display an invented overall delta.
              overall_delta_8w: 0,
            }
          }))
        }
      }

      setLoading(false)
    }

    void load()

    return () => {
      active = false
    }
  }, [clubId])

  const weeklyByRider = useMemo(() => new Map(weekly.map(row => [row.rider_id, row])), [weekly])
  const period = weekly.find(row => row.period_start && row.period_end)
  const periodLabel = period ? [period.period_start, period.period_end].map(date => new Intl.DateTimeFormat(appI18n.language, { day: 'numeric', month: 'short', timeZone: 'UTC' }).format(new Date(date + 'T00:00:00Z'))).join(' – ') : '—'
  const weeklyDelta = (id: string) => weeklyByRider.get(id)?.net_change ?? null
  const roles = useMemo(
    () => Array.from(new Set(rows.map(row => row.role).filter((value): value is string => Boolean(value)))).sort(),
    [rows],
  )

  const statuses = useMemo(
    () =>
      Array.from(
        new Set(
          rows
            .map(row => row.availability_status)
            .filter((value): value is string => Boolean(value)),
        ),
      ).sort(),
    [rows],
  )

  const filteredRows = useMemo(() => {
    const normalizedSearch = search.trim().toLowerCase()

    return rows.filter(row => {
      if (normalizedSearch && !row.display_name.toLowerCase().includes(normalizedSearch)) return false
      if (roleFilter !== 'all' && row.role !== roleFilter) return false
      if (statusFilter !== 'all' && row.availability_status !== statusFilter) return false
      return true
    })
  }, [roleFilter, rows, search, statusFilter])

  const sortedRows = useMemo(() => [...filteredRows].sort((a,b) => Number(b.development_8w)-Number(a.development_8w)), [filteredRows])
  const openIds = expanded ?? (sortedRows[0] ? [sortedRows[0].rider_id] : [])

  useEffect(() => {
    if (rows.length === 0) {
      setPotentialRiderIds([])
      return
    }

    const defaultIds = rows
      .slice()
      .sort(
        (a, b) =>
          Number(b.potential ?? 0) -
          Number(b.overall ?? 0) -
          (Number(a.potential ?? 0) - Number(a.overall ?? 0)),
      )
      .slice(0, Math.min(8, rows.length))
      .map(row => row.rider_id)

    setPotentialRiderIds(current => {
      const validCurrent = current.filter(id => rows.some(row => row.rider_id === id))
      const next = [...validCurrent]

      defaultIds.forEach(id => {
        if (next.length < Math.min(8, rows.length) && !next.includes(id)) {
          next.push(id)
        }
      })

      return next.slice(0, Math.min(8, rows.length))
    })
  }, [rows])

  const metrics = useMemo(() => {
    const overall = rows.map(row => Number(row.overall ?? 0)).filter(value => value > 0)
    const potential = rows.map(row => Number(row.potential ?? 0)).filter(value => value > 0)
    const readyPoints = rows.every(row => row.ready_attribute_points != null) ? rows.reduce((sum, row) => sum + Number(row.ready_attribute_points), 0) : null
    const totalDevelopment = rows.reduce((sum, row) => sum + Number(row.development_8w || 0), 0)
    const pendingProgress = rows.every(row => row.pending_progress != null) ? rows.reduce((sum, row) => sum + Number(row.pending_progress), 0) : null
    const improving = rows.filter(row => Number(row.development_8w || 0) > 0).length
    const coverage = rows.length
      ? Math.round((rows.filter(row => Number(row.weeks_recorded || 0) > 0).length / rows.length) * 100)
      : 0

    return {
      averageOverall: average(overall),
      averagePotential: average(potential),
      readyPoints,
      totalDevelopment,
      pendingProgress,
      improving,
      coverage,
    }
  }, [rows])

  const developmentLeaders = useMemo(
    () =>
      rows
        .slice()
        .sort((a, b) => Number(b.development_8w) - Number(a.development_8w) || Number(b.closest_skill?.progress_points ?? -Infinity) - Number(a.closest_skill?.progress_points ?? -Infinity))
        .slice(0, 8)
        .map(row => ({
          name: row.display_name,
          development: Number(row.development_8w || 0),
          overallChange: Number(row.overall_delta_8w || 0),
        })),
    [rows],
  )

  const potentialComparison = useMemo(
    () =>
      potentialRiderIds
        .map(id => rows.find(row => row.rider_id === id))
        .filter((row): row is RiderDevelopment => Boolean(row))
        .map(row => ({
          riderId: row.rider_id,
          name: row.display_name,
          overall: Number(row.overall ?? 0),
          potential: Number(row.potential ?? 0),
        })),
    [potentialRiderIds, rows],
  )

  function replacePotentialChartRider(slotIndex: number, riderId: string): void {
    setPotentialRiderIds(current => {
      if (current.some((id, index) => id === riderId && index !== slotIndex)) {
        return current
      }

      return current.map((id, index) => (index === slotIndex ? riderId : id))
    })
  }

  const prospects = useMemo(
    () =>
      rows
        .filter(row => Number(row.potential ?? 0) - Number(row.overall ?? 0) >= 5)
        .sort(
          (a, b) =>
            Number(b.potential ?? 0) -
            Number(b.overall ?? 0) -
            (Number(a.potential ?? 0) - Number(a.overall ?? 0)),
        )
        .slice(0, 5),
    [rows],
  )

  const fatigueWatch = useMemo(
    () =>
      rows
        .filter(row => Number(row.fatigue ?? 0) >= 60)
        .sort((a, b) => Number(b.fatigue ?? 0) - Number(a.fatigue ?? 0))
        .slice(0, 5),
    [rows],
  )

  return (
    <div className="space-y-5">
      <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
        <div className="flex flex-wrap items-start justify-between gap-4">
          <div>
            <div className="flex items-center gap-2">
              <h3 className="text-xl font-semibold text-slate-950">{t('development.title')}</h3>
              <span className="rounded-full border border-yellow-300 bg-yellow-50 px-2 py-0.5 text-[10px] font-semibold uppercase tracking-wide text-yellow-800">
                Premium
              </span>
            </div>
            <p className="mt-1 max-w-4xl text-sm leading-6 text-slate-600 line-clamp-2">
              {t('development.description')}
            </p>
          </div>
          <div className="rounded-lg bg-slate-50 px-3 py-2 text-xs text-slate-600">
            {t('development.coverage')}: {metrics.coverage}%
          </div>
        </div>
      </section>

      {loading ? (
        <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
          {[1, 2, 3, 4].map(key => (
            <div key={key} className="h-28 animate-pulse rounded-xl bg-slate-100" />
          ))}
        </div>
      ) : error ? (
        <div className="rounded-xl border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-700">
          {error}
        </div>
      ) : (
        <>
          <div className="grid gap-3 grid-cols-2 md:grid-cols-4 xl:grid-cols-7">
            <StatCard label={t('development.avgOverall')} value={formatNumber(metrics.averageOverall)} />
            <StatCard label={t('development.avgPotential')} value={formatNumber(metrics.averagePotential)} />
            <StatCard label={t('development.totalEightWeek')} value={formatDelta(metrics.totalDevelopment)} />
            <StatCard label={t('development.improvingRiders')} value={period ? rows.filter(row => (weeklyDelta(row.rider_id) ?? 0) > 0).length : '—'} helper={t('development.ofRiders', { count: rows.length })} />
            <StatCard label={t('development.coverage')} value={`${metrics.coverage}%`} />
            <StatCard label={t('development.weeklySkillProgress', { defaultValue: 'Weekly Skill Progress' })} value={metrics.pendingProgress === null ? '—' : formatNumber(metrics.pendingProgress, 2)} helper={t('development.weeklySkillProgressHint', { defaultValue: 'Earned this week.' })} />
            <StatCard label={t('development.readyForConversion', { defaultValue: 'Skill Points Ready for Conversion' })} value={metrics.readyPoints === null ? '—' : formatNumber(metrics.readyPoints, 0)} helper={t('development.conversionSchedule', { defaultValue: 'Wed · 01:00 game time' })} />
          </div>

          <div className="grid gap-3 md:grid-cols-2">
            {[1, -1].map(direction => {
              const matching = rows.filter(rider => (weeklyDelta(rider.rider_id) ?? 0) * direction > 0)
                .sort((a, b) => direction * (Number(weeklyDelta(b.rider_id)) - Number(weeklyDelta(a.rider_id))))
              return <section key={direction} className="rounded-xl border border-slate-200 bg-white p-4">
                <div className={direction > 0 ? 'font-semibold text-emerald-700' : 'font-semibold text-rose-700'}>{direction > 0 ? '↑' : '↓'} {t(direction > 0 ? 'development.improvingRiders' : 'riderProfile:trainingProgress.decliningRiders')} · {period ? matching.length : '—'}</div>
                {matching.length === 0 ? <div className="mt-2 text-sm text-slate-500">—</div> : matching.map(rider => <div key={rider.rider_id} className="flex items-center justify-between gap-3 border-b border-slate-100 py-2.5 text-sm last:border-0"><div className="min-w-0"><Link to={`/dashboard/my-riders/${rider.rider_id}`} className="flex items-center gap-2 font-semibold hover:underline">{getFlagUrl(rider.country_code) && <img src={getFlagUrl(rider.country_code)!} alt={rider.country_code ?? ''} className="h-3.5 w-5 rounded-sm object-cover" />}{weeklyByRider.get(rider.rider_id)?.full_name ?? rider.display_name}</Link><div className="mt-1 text-xs text-slate-500">{humanize(rider.role)} · {weeklyByRider.get(rider.rider_id)?.rider_age ?? '—'}</div></div><span className={direction > 0 ? 'font-semibold tabular-nums text-emerald-700' : 'font-semibold tabular-nums text-rose-700'}>{formatDelta(weeklyDelta(rider.rider_id))}</span></div>)}
                <div className="mt-2 text-xs text-slate-500">{t('development.latestWeek')}: {periodLabel}</div>
              </section>
            })}
          </div>
          <div className="grid gap-5 xl:grid-cols-2">
            <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
              <div className="text-base font-semibold text-slate-900">{t('development.leaders')}</div>
              <div className="mt-1 text-sm text-slate-500">{t('development.leadersHint')}</div>
{!developmentLeaders.some(row => Math.abs(row.development) > 0) ? (
                <div className="mt-4 space-y-3">
                  <div className="rounded-lg border border-slate-200 bg-slate-50 p-3">
                    <p className="text-sm font-semibold text-slate-700">
                      {metrics.coverage > 0 ? t('development.noProgressTitle') : t('development.noHistoryTitle')}
                    </p>
                    <p className="mt-1 text-xs leading-5 text-slate-500">
                      {metrics.coverage > 0 ? t('development.noProgressDescription') : t('development.noHistoryDescription')}
                    </p>
                  </div>
                  {/* Even with zero genuine skill changes, show every active rider
                      and their actual recorded coverage, never a fake bar. */}
                  <div className="max-h-[330px] overflow-auto rounded-lg border border-slate-200">
                    <table className="min-w-full text-left text-xs">
                      <thead className="sticky top-0 bg-slate-50 text-slate-600">
                        <tr>
                          <th className="px-3 py-2">{t('development.rider')}</th>
                          <th className="px-3 py-2 text-right">{t('development.eightWeekDevelopment')}</th>
                          <th className="px-3 py-2 text-right" title={t('development.pendingProgressHint')}>{t('development.pendingProgress')}</th>
                          <th className="px-3 py-2 text-right">{t('development.coverage')}</th>
                        </tr>
                      </thead>
                      <tbody>
                        {rows.map(rider => (
                          <tr key={rider.rider_id} className="border-t border-slate-100">
                            <td className="px-3 py-2 font-medium text-slate-800">
                              <Link to={`/dashboard/my-riders/${rider.rider_id}`} className="hover:underline">
                                {rider.display_name}
                              </Link>
                            </td>
                            <td className="px-3 py-2 text-right tabular-nums">{formatDelta(Number(rider.development_8w || 0))}</td>
                            <td className="px-3 py-2 text-right tabular-nums">{rider.pending_progress === undefined ? '—' : Number(rider.pending_progress).toLocaleString(undefined, { maximumFractionDigits: 2 })}</td>
                            <td className="px-3 py-2 text-right tabular-nums">{Number(rider.weeks_recorded || 0)}</td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                </div>
              ) : (
                            <div className="mt-4 h-[300px]">
                <ResponsiveContainer width="100%" height="100%">
                  <BarChart data={developmentLeaders} layout="vertical" margin={{ left: 18, right: 16 }}>
                    <CartesianGrid strokeDasharray="3 3" horizontal={false} />
                    <XAxis type="number" />
                    <YAxis dataKey="name" type="category" width={105} tick={{ fontSize: 11 }} />
                    <Tooltip />
                    <Legend />
                    <Bar dataKey="development" name={t('development.eightWeekDevelopment')} fill="#eab308" radius={[0, 4, 4, 0]} />
                  </BarChart>
                </ResponsiveContainer>
              </div>
              )}            </section>

            <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div>
                  <div className="text-base font-semibold text-slate-900">{t('development.potentialVsOverall')}</div>
                  <div className="mt-1 text-sm text-slate-500">{t('development.potentialVsOverallHint')}</div>
                </div>
                <button
                  type="button"
                  onClick={() => setShowPotentialRiderEditor(current => !current)}
                  className="rounded-md border border-slate-300 bg-white px-2.5 py-1.5 text-xs font-medium text-slate-700 hover:bg-slate-50"
                >
                  {showPotentialRiderEditor
                    ? t('development.doneEditingRiders')
                    : t('development.editChartRiders')}
                </button>
              </div>

              {showPotentialRiderEditor ? (
                <div className="mt-3 rounded-lg border border-slate-200 bg-slate-50 p-3">
                  <div className="mb-2 text-xs text-slate-500">
                    {t('development.editChartRidersHint')}
                  </div>
                  <div className="grid gap-2 sm:grid-cols-2">
                    {potentialRiderIds.map((riderId, slotIndex) => (
                      <label key={`${slotIndex}:${riderId}`} className="flex items-center gap-2">
                        <span className="w-5 shrink-0 text-[11px] text-slate-400">
                          {slotIndex + 1}
                        </span>
                        <select
                          value={riderId}
                          onChange={event =>
                            replacePotentialChartRider(slotIndex, event.target.value)
                          }
                          className="min-w-0 flex-1 rounded-md border border-slate-300 bg-white px-2 py-1.5 text-xs text-slate-700"
                        >
                          {rows
                            .slice()
                            .sort((a, b) => a.display_name.localeCompare(b.display_name))
                            .filter(
                              rider =>
                                rider.rider_id === riderId ||
                                !potentialRiderIds.includes(rider.rider_id),
                            )
                            .map(rider => (
                              <option key={rider.rider_id} value={rider.rider_id}>
                                {rider.display_name}
                              </option>
                            ))}
                        </select>
                      </label>
                    ))}
                  </div>
                </div>
              ) : null}

              <div className="mt-4 h-[300px]">
                <ResponsiveContainer width="100%" height="100%">
                  <BarChart data={potentialComparison} margin={{ left: 4, right: 10 }}>
                    <CartesianGrid strokeDasharray="3 3" vertical={false} />
                    <XAxis dataKey="name" tick={{ fontSize: 10 }} interval={0} angle={-20} textAnchor="end" height={72} />
                    <YAxis domain={[0, 100]} />
                    <Tooltip />
                    <Legend />
                    <Bar dataKey="overall" name={t('development.overall')} fill="#334155" radius={[4, 4, 0, 0]} />
                    <Bar dataKey="potential" name={t('development.potential')} fill="#eab308" radius={[4, 4, 0, 0]} />
                  </BarChart>
                </ResponsiveContainer>
              </div>
            </section>
          </div>

          <div className="grid gap-5 xl:grid-cols-2">
            <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
              <div className="text-base font-semibold text-slate-900">{t('development.prospectWatch')}</div>
              <div className="mt-3 space-y-2">
                {prospects.length ? prospects.map(rider => (
                  <Link
                    key={rider.rider_id}
                    to={`/dashboard/my-riders/${rider.rider_id}`}
                    className="flex items-center justify-between gap-3 rounded-lg border border-slate-100 bg-slate-50 px-3 py-2 hover:bg-white"
                  >
                    <div>
                      <div className="text-sm font-medium text-slate-900">{rider.display_name}</div>
                      <div className="text-xs text-slate-500">{humanize(rider.role)}</div>
                    </div>
                    <div className="text-right">
                      <div className="text-sm font-semibold text-slate-900">{rider.overall ?? '—'} → {rider.potential ?? '—'}</div>
                      <div className="text-xs text-slate-500">{formatDelta(Number(rider.potential ?? 0) - Number(rider.overall ?? 0))}</div>
                    </div>
                  </Link>
                )) : <div className="text-sm text-slate-500">{t('development.noWatchItems')}</div>}
              </div>
            </section>

            <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
              <div className="text-base font-semibold text-slate-900">{t('development.fatigueWatch')}</div>
              <div className="mt-3 space-y-2">
                {fatigueWatch.length ? fatigueWatch.map(rider => (
                  <Link
                    key={rider.rider_id}
                    to={`/dashboard/my-riders/${rider.rider_id}`}
                    className="flex items-center justify-between gap-3 rounded-lg border border-slate-100 bg-slate-50 px-3 py-2 hover:bg-white"
                  >
                    <div>
                      <div className="text-sm font-medium text-slate-900">{rider.display_name}</div>
                      <div className="text-xs text-slate-500">{humanize(rider.availability_status)}</div>
                    </div>
                    <div className="text-sm font-semibold text-amber-700">{rider.fatigue ?? 0}/100</div>
                  </Link>
                )) : <div className="text-sm text-slate-500">{t('development.noFatigueRisk')}</div>}
              </div>
            </section>
          </div>

          <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
            <div className="flex flex-col gap-3 lg:flex-row lg:items-end lg:justify-between">
              <div>
                <div className="text-base font-semibold text-slate-900">{t('development.riderDetail')}</div>
                <div className="mt-1 text-sm text-slate-500">{t('development.riderDetailHint')}</div>
              </div>
              <div className="grid gap-2 sm:grid-cols-3">
                <input
                  value={search}
                  onChange={event => setSearch(event.target.value)}
                  placeholder={t('development.searchRiders')}
                  className="rounded-lg border border-slate-300 px-3 py-2 text-sm"
                />
                <select
                  value={roleFilter}
                  onChange={event => setRoleFilter(event.target.value)}
                  className="rounded-lg border border-slate-300 px-3 py-2 text-sm"
                >
                  <option value="all">{t('development.allRoles')}</option>
                  {roles.map(role => <option key={role} value={role}>{humanize(role)}</option>)}
                </select>
                <select
                  value={statusFilter}
                  onChange={event => setStatusFilter(event.target.value)}
                  className="rounded-lg border border-slate-300 px-3 py-2 text-sm"
                >
                  <option value="all">{t('development.allStatuses')}</option>
                  {statuses.map(status => <option key={status} value={status}>{humanize(status)}</option>)}
                </select>
              </div>
            </div>

            <div className="mt-4 overflow-x-auto rounded-lg border border-slate-200">
              <table className="w-full min-w-[980px] text-sm">
                <thead>
                  <tr className="bg-slate-50 text-left text-xs font-medium text-slate-500">
                    <th className="px-4 py-3">{t('development.rider')}</th>
                    <th className="px-4 py-3">{t('development.role')}</th>
                    <th className="px-4 py-3">{t('development.overall')}</th>
                    <th className="px-4 py-3">{t('development.potential')}</th>
                    <th className="px-4 py-3">{t('development.eightWeekDevelopment')}</th>
                    <th className="px-4 py-3">{t('development.overallChange')}</th>
                    <th className="px-4 py-3">{t('development.latestWeek')}</th>
                    <th className="px-4 py-3">{t('development.fatigue')}</th>
                    <th className="px-4 py-3">{t('development.availability')}</th>
                    <th className="px-4 py-3"><span className="sr-only">{t('riderProfile:trainingProgress.title')}</span></th>
                  </tr>
                </thead>
                <tbody>
                  {sortedRows.map(rider => {
                      const flagUrl = getFlagUrl(rider.country_code)
                      const isOpen = openIds.includes(rider.rider_id)
                      return (
                        <React.Fragment key={rider.rider_id}>
                        <tr className={isOpen ? "border-t-2 border-yellow-400 bg-yellow-50/50" : "border-t border-slate-200"}>
                          <td className="px-4 py-3">
                            <Link
                              to={`/dashboard/my-riders/${rider.rider_id}`}
                              className="inline-flex items-center gap-2 font-medium text-slate-900 hover:text-yellow-700"
                            >
                              {flagUrl ? <img src={flagUrl} alt="" className="h-3.5 w-5 rounded-sm object-cover" /> : null}
                              {rider.display_name}
                            </Link>
                          </td>
                          <td className="px-4 py-3 text-slate-600">{humanize(rider.role)}</td>
                          <td className="px-4 py-3 text-slate-900">{rider.overall ?? '—'}</td>
                          <td className="px-4 py-3 text-slate-700">{rider.potential ?? '—'}</td>
                          
                          <td className="px-4 py-3 font-medium text-slate-900">{formatDelta(rider.development_8w)}</td>
                          <td className="px-4 py-3 text-slate-700">{formatDelta(rider.overall_delta_8w)}</td>
                          <td className="px-4 py-3 text-slate-700"><span className={(weeklyDelta(rider.rider_id) ?? 0) > 0 ? 'font-semibold text-emerald-700' : (weeklyDelta(rider.rider_id) ?? 0) < 0 ? 'font-semibold text-rose-700' : ''}>{weeklyDelta(rider.rider_id) === null ? '—' : formatDelta(weeklyDelta(rider.rider_id))}</span></td>
                          <td className="px-4 py-3 text-slate-700">{rider.fatigue ?? 0}</td>
                          <td className="px-4 py-3 text-slate-600">{humanize(rider.availability_status)}</td>
                          <td className="px-4 py-3 text-right"><button type="button" aria-expanded={isOpen} aria-label={t('riderProfile:trainingProgress.title')} title={t('riderProfile:trainingProgress.title')} onClick={() => setExpanded(isOpen ? openIds.filter(id => id !== rider.rider_id) : [...openIds, rider.rider_id])} className="inline-flex h-8 w-8 items-center justify-center rounded-md border border-slate-300 bg-white text-slate-700 hover:bg-yellow-50"><span aria-hidden="true">{isOpen ? '▴' : '▾'}</span></button></td>
                        </tr>
                        {isOpen && <tr className="border-b-2 border-yellow-400 bg-yellow-50/50"><td colSpan={10} className="px-4 pb-4 pt-2">
                            {rider.skill_progress?.length ? <div className="grid grid-cols-3 gap-2 lg:grid-cols-9">
                              {[...rider.skill_progress].sort((a,b) => a.attribute_code.localeCompare(b.attribute_code)).map(skill => {
                                const percent = Number(skill.progress_points) * 100
                                const capped = Number(skill.skill_value) === 100 && percent >= 0
                                const skillKey = skill.attribute_code === "time_trial" ? "timeTrial" : skill.attribute_code === "race_iq" ? "raceIq" : skill.attribute_code
                                return <div key={skill.attribute_code} className="min-w-0 rounded-lg border border-slate-200 bg-white p-2 text-center">
                                  <div className="text-xs break-words"><div>{t(`riderProfile:skills.${skillKey}`)}</div><div className="my-1 text-lg font-semibold">{skill.skill_value ?? "—"}</div><span className={percent < 0 ? "tabular-nums text-rose-700" : "tabular-nums"}>{capped ? t('riderProfile:trainingProgress.maximum') : Number.isFinite(percent) ? (percent > 0 ? '+' : '') + formatNumber(percent) + '%' : '—'}</span></div>
                                  <div className="mt-1 h-1.5 overflow-hidden rounded-full bg-slate-100"><div className={percent < 0 ? 'h-full bg-rose-500' : 'h-full bg-yellow-400'} style={{width: (capped ? 100 : Number.isFinite(percent) ? Math.min(100, Math.abs(percent)) : 0) + '%'}} /></div>
                                </div>
                              })}
                            </div> : '—'}
                          </td></tr>}
                        </React.Fragment>
                      )
                    })}
                </tbody>
              </table>
            </div>
          </section>
        </>
      )}
    </div>
  )
}
