import React from 'react'
import { useTranslation } from 'react-i18next'
import { LAUNCH_ENTRY, HISTORICAL_VERSION } from '../lib/releaseLedger'

export default function BlogPage(): JSX.Element {
  const { i18n } = useTranslation()
  const date = new Intl.DateTimeFormat(i18n.language, { dateStyle: 'long', timeZone: 'UTC' })
  return (
    <section className="space-y-4">
      <header className="flex items-center justify-between gap-3">
        <h1 className="text-xl font-semibold text-slate-900">Blog</h1>
        <span className="text-sm text-slate-600">Version {HISTORICAL_VERSION}</span>
      </header>
      <article className="rounded-lg border border-slate-200 bg-white p-4">
        <div className="flex flex-wrap items-center gap-3 text-xs text-slate-500">
          <span className="font-semibold">Version {LAUNCH_ENTRY.version}</span>
          <time dateTime={LAUNCH_ENTRY.date}>{date.format(new Date(LAUNCH_ENTRY.date + 'T00:00:00Z'))}</time>
        </div>
        <h2 className="mt-2 text-base font-semibold text-slate-900">{LAUNCH_ENTRY.title}</h2>
        <p className="mt-1 text-sm text-slate-700">{LAUNCH_ENTRY.body}</p>
      </article>
    </section>
  )
}
