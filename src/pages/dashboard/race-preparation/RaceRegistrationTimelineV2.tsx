import React from 'react'
import { useTranslation } from 'react-i18next'
import { formatRegistrationGameTime, registrationLabels } from '../../../lib/raceRegistrationPresentationV2'

/** Only render server-persisted v2 timeline. Do not infer deadlines from browser time. */
export function readRegistrationTimelineV2(metadata: unknown): Record<string, unknown> | null {
  if (!metadata || typeof metadata !== 'object' || Array.isArray(metadata)) return null
  const value = (metadata as Record<string, unknown>).registration_v2
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null
  const record = value as Record<string, unknown>
  return record.version === 2 ? record : null
}

export default function RaceRegistrationTimelineV2({ timeline }: { timeline: Record<string, unknown> }) {
  const { i18n } = useTranslation()
  const language = i18n.resolvedLanguage ?? i18n.language
  const labels = registrationLabels(language)
  const time = (value: unknown) => formatRegistrationGameTime(value, language)
  const rows = [
    { label: labels.opens, value: time(timeline.application_open_game_at) },
    { label: labels.preliminary, value: timeline.preliminary_game_at ? time(timeline.preliminary_game_at) : labels.noPreliminary },
    { label: labels.closes, value: time(timeline.application_close_game_at) },
    { label: labels.final, value: time(timeline.final_team_list_game_at) },
    { label: labels.preparation, value: labels.uponAcceptance },
    { label: labels.lock, value: time(timeline.rider_lock_game_at) },
    { label: labels.start, value: time(timeline.stage1_start_game_at) },
  ]
  return (
    <section className="rounded-xl border border-slate-200 bg-white p-3" aria-label={labels.timeline}>
      <div className="mb-2 flex flex-wrap items-center justify-between gap-2">
        <h3 className="text-sm font-semibold text-slate-950">{labels.timeline}</h3>
        <span className="text-xs text-slate-500">{labels.gameTime}</span>
      </div>
      <ol className="grid gap-2 sm:grid-cols-2 lg:grid-cols-4">
        {rows.map((row, i) => (
          <li key={row.label} className={'rounded-lg border p-2 text-xs ' + (i === 5 ? 'border-amber-300 bg-amber-50' : 'border-slate-200 bg-slate-50')}>
            <span className="block font-medium text-slate-600">{row.label}</span>
            <span className="mt-1 block font-semibold text-slate-950">{row.value}</span>
          </li>
        ))}
      </ol>
    </section>
  )
}
